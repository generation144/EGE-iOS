import SwiftUI
import SwiftData
import UIKit

@MainActor
@Observable
final class SessionModel {
    var session: Session
    var itemStarted = Date()
    init(_ session: Session) { self.session = session }
    func timeOnItem() -> Int { max(0, Int(Date().timeIntervalSince(itemStarted))) }
}

struct SessionScreen: View {
    @State private var model: SessionModel
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var theme: ThemeManager
    @FocusState private var keyboard: Bool
    @Namespace private var examPillNamespace
    @AppStorage("haptics") private var haptics = true
    @State private var issue: String?
    @State private var invalid = false
    @State private var showHint = false
    @State private var confirmFinish = false
    @State private var draft = ""
    @State private var solutionExpanded = false
    @State private var movingForward = true
    @State private var lastFeedback: GradingFeedback?
    private var motion = AppMotion()

    private struct GradingFeedback: Equatable {
        let id: UUID
        let verdict: Verdict
    }

    private enum ScrollAnchor: Hashable { case top, solution }

    init(session: Session) {
        _model = State(initialValue: SessionModel(session))
        let initialDraft = session.questions.indices.contains(session.index) ? session.inputs[session.question.id] ?? "" : ""
        _draft = State(initialValue: initialDraft)
    }

    private var session: Session { model.session }
    private var question: Question { session.question }
    private var verdict: Verdict? { session.results[question.id] }
    private var isExam: Bool { session.mode == .exam }

    var body: some View {
        Group {
            if session.finished != nil {
                if isExam { ExamResults(session: session) }
                else { summary }
            } else if !session.questions.isEmpty {
                exercise
            } else {
                ContentUnavailableView("Заданий нет", systemImage: "tray")
            }
        }
        .background(ThemeManager.background)
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { keyboard = false }
                    .accessibilityIdentifier("practice.dismissKeyboard")
            }
            if session.finished == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Выйти") { dismiss() }
                }
            }
        }
        .task {
            guard session.finished == nil, !session.questions.isEmpty else { return }
            draft = session.inputs[question.id] ?? ""
            prepareQuestion()
            if let deadline = session.deadline, deadline <= Date() { finish() }
        }
        .confirmationDialog("Завершить вариант?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Завершить") { finish() }
            Button("Продолжить решение", role: .cancel) {}
        }
        .sensoryFeedback(trigger: lastFeedback) { _, feedback in
            guard haptics, let feedback else { return nil }
            switch feedback.verdict {
            case .correct: return .success
            case .incorrect: return .error
            default: return nil
            }
        }
        .sensoryFeedback(.selection, trigger: session.index) { _, _ in haptics }
        .sensoryFeedback(.selection, trigger: solutionExpanded) { _, expanded in haptics && expanded }
        .modifier(ErrorNotice(issue: $issue))
    }

    private var exercise: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 10) {
                        HStack {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(question.subject.color)
                                    .frame(width: 8, height: 8)
                                Text("№ \(question.number) · \(question.subject.shortTitle)")
                            }
                            Spacer()
                            Text("\(session.index + 1) / \(session.questions.count)")
                                .monospacedDigit()
                                .contentTransition(motion.enabled ? .numericText() : .identity)
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .animation(motion.change, value: session.index)

                        if !isExam && session.questions.count == 5 {
                            fiveQuestionProgress
                        } else {
                            TelegramProgressBar(
                                value: Double(session.index + 1) / Double(max(1, session.questions.count)),
                                tint: theme.accent,
                                height: 6
                            )
                            .accessibilityLabel("Прогресс по заданиям")
                        }
                    }
                    .id(ScrollAnchor.top)

                    if isExam { examNavigation }

                    questionCard

                    if let verdict, !isExam {
                        result(verdict)
                            .transition(resultTransition)
                        if solutionExpanded {
                            inlineSolution
                                .transition(revealTransition)
                                .id(ScrollAnchor.solution)
                                .onAppear {
                                    withAnimation(motion.reveal) {
                                        reader.scrollTo(ScrollAnchor.solution, anchor: .top)
                                    }
                                }
                        }
                    } else {
                        inputControls
                            .transition(motion.enabled ? .opacity : .identity)
                    }

                    if !isExam && showHint && !question.hint.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "lightbulb.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(ThemeManager.warning, in: Circle())
                                Text("Подсказка")
                                    .font(.subheadline.weight(.semibold))
                            }
                            RichText(question.hint)
                                .font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .transition(revealTransition)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .onChange(of: session.index) { _, _ in
                withAnimation(motion.change) { reader.scrollTo(ScrollAnchor.top, anchor: .top) }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var fiveQuestionProgress: some View {
        HStack(spacing: 5) {
            ForEach(session.questions.indices, id: \.self) { index in
                let item = session.questions[index]
                let outcome = session.results[item.id]
                let current = index == session.index
                let color = outcome == .correct ? ThemeManager.success :
                    outcome == .incorrect ? ThemeManager.error :
                    current ? theme.accent : ThemeManager.separator
                Capsule()
                    .fill(color)
                    .frame(height: current ? 7 : 4)
            }
        }
        .frame(height: 8)
        .animation(motion.change, value: session.index)
        .animation(motion.result, value: session.results)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ход тренировки")
        .accessibilityValue("Задание \(session.index + 1) из 5, верно \(session.correct), ошибок \(session.errors)")
    }

    private var questionTransition: AnyTransition {
        guard motion.enabled else { return .identity }
        return .asymmetric(
            insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private var revealTransition: AnyTransition {
        guard motion.enabled else { return .identity }
        return .opacity.combined(with: .move(edge: .top))
    }

    private var resultTransition: AnyTransition {
        guard motion.enabled else { return .identity }
        return .asymmetric(
            insertion: .scale(scale: 0.96, anchor: .top).combined(with: .opacity),
            removal: .opacity
        )
    }

    private var questionCard: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 14) {
                Text(question.topic)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                RichText(question.prompt)
                if let diagram = question.diagram { DiagramView(diagram: diagram) }
                AttachmentList(names: question.attachments)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .leading) {
                Capsule().fill(question.subject.color).frame(width: 3)
                    .padding(.vertical, 16).allowsHitTesting(false)
            }
            .id(question.id)
            .transition(questionTransition)
        }
        .clipped()
    }

    private var examNavigation: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let deadline = session.deadline {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        let remaining = max(0, Int(ceil(deadline.timeIntervalSince(timeline.date))))
                        HStack(spacing: 6) {
                            Image(systemName: "timer")
                                .foregroundStyle(remaining < 300 ? ThemeManager.error : theme.accent)
                            Text(Duration.seconds(remaining).formatted(.time(pattern: .hourMinuteSecond)))
                                .monospacedDigit()
                                .fontWeight(.semibold)
                        }
                        .font(.footnote)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(ThemeManager.surface, in: Capsule())
                        .task(id: remaining == 0) { if remaining == 0 { finish() } }
                    }
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        let seconds = max(0, Int(timeline.date.timeIntervalSince(session.started)))
                        HStack(spacing: 6) {
                            Image(systemName: "stopwatch")
                                .foregroundStyle(theme.accent)
                            Text(Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond)))
                                .monospacedDigit()
                                .fontWeight(.semibold)
                        }
                        .font(.footnote)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(ThemeManager.surface, in: Capsule())
                    }
                }

                Spacer()

                let answered = session.questions.filter {
                    !session.inputs[$0.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }.count
                Text("Ответов: \(answered)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(motion.enabled ? .numericText() : .identity)
                    .animation(motion.change, value: answered)
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(session.questions.indices, id: \.self) { index in
                            let item = session.questions[index]
                            let isCurrent = index == session.index
                            let hasAnswer = !session.inputs[item.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

                            Button {
                                move(to: index)
                            } label: {
                                Text("\(item.number)")
                                    .font(.subheadline.monospacedDigit().weight(isCurrent ? .bold : .medium))
                                    .foregroundStyle(isCurrent ? .white : (hasAnswer ? theme.accent : .primary))
                                    .frame(minWidth: 38, minHeight: 38)
                                    .background {
                                        if isCurrent {
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .fill(theme.accent)
                                                .matchedGeometryEffect(id: "activeExamPill", in: examPillNamespace)
                                        } else {
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .fill(hasAnswer ? theme.accent.opacity(0.14) : ThemeManager.surface)
                                        }
                                    }
                            }
                            .buttonStyle(PressButtonStyle())
                            .id(index)
                            .accessibilityLabel("Задание \(item.number)")
                            .accessibilityValue(hasAnswer ? "Ответ сохранён" : "Без ответа")
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
                .onChange(of: session.index) { _, newIndex in
                    withAnimation(motion.change) {
                        proxy.scrollTo(newIndex, anchor: .center)
                    }
                }
            }
        }
    }

    @ViewBuilder private var inputControls: some View {
        let letters = ["А", "Б", "В", "Г", "Д", "Е"]
        if session.mode == .choice {
            let sortedChoices = Array(Set(question.choices)).sorted()
            VStack(spacing: 10) {
                ForEach(Array(sortedChoices.enumerated()), id: \.element) { index, choice in
                    Button {
                        grade(choice)
                    } label: {
                        Row(
                            title: choice,
                            badgeText: index < letters.count ? letters[index] : "\(index + 1)",
                            color: theme.accent,
                            boldTitle: true,
                            showsChevron: true
                        )
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressButtonStyle())
                }
            }
        } else if session.mode == .trueFalse, let proposed = session.choices[question.id] {
            VStack(alignment: .leading, spacing: 12) {
                TelegramCard {
                    Row(
                        title: proposed,
                        subtitle: "Предложенный ответ — верно или ошибка?",
                        icon: "sparkles",
                        color: theme.accent,
                        boldTitle: true
                    )
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                HStack(spacing: 10) {
                    Button {
                        gradeJudgement(true, proposed: proposed)
                    } label: {
                        TelegramActionTile(title: "Верно", icon: "checkmark.circle.fill", tint: ThemeManager.success)
                    }
                    .buttonStyle(PressButtonStyle(appearance: .tile))

                    Button {
                        gradeJudgement(false, proposed: proposed)
                    } label: {
                        TelegramActionTile(title: "Ошибка", icon: "xmark.circle.fill", tint: ThemeManager.error)
                    }
                    .buttonStyle(PressButtonStyle(appearance: .tile))
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Group {
                    if question.kind == .written {
                        TextField("Ваше развёрнутое решение…", text: $draft, axis: .vertical)
                            .lineLimit(4...12)
                            .focused($keyboard)
                    } else {
                        TextField("Введите ответ (\(question.kind.title.lowercased()))", text: $draft)
                            .accessibilityIdentifier("practice.input")
                            .keyboardType(keyboardType)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($keyboard)
                            .submitLabel(isExam ? .done : .go)
                            .onSubmit { isExam ? saveDraft() : grade(draft) }
                    }
                }
                .font(.body)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(invalid ? ThemeManager.error : (keyboard ? theme.accent.opacity(0.65) : .clear), lineWidth: 1.5)
                        .animation(motion.change, value: keyboard)
                        .animation(motion.change, value: invalid)
                        .allowsHitTesting(false)
                }

                if invalid {
                    Label("Ожидается формат: \(question.kind.title.lowercased())", systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(ThemeManager.error)
                        .font(.footnote.weight(.medium))
                        .transition(revealTransition)
                }

                if !isExam {
                    Button(question.canGrade ? "Проверить ответ" : "Сохранить для самопроверки") {
                        grade(draft)
                    }
                    .buttonStyle(PressButtonStyle(appearance: .primary))
                    .accessibilityIdentifier("practice.check")
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }

        if isExam {
            HStack(spacing: 10) {
                Button {
                    move(to: session.index - 1)
                } label: {
                    Label("Назад", systemImage: "chevron.left")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PressButtonStyle(appearance: .bordered))
                .disabled(session.index == 0)

                Button {
                    move(to: session.index + 1)
                } label: {
                    Label("Дальше", systemImage: "chevron.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PressButtonStyle(appearance: .bordered))
                .disabled(session.index + 1 >= session.questions.count)
            }
            Button("Завершить вариант") { confirmFinish = true }
                .buttonStyle(PressButtonStyle(appearance: .primary))
        } else {
            HStack {
                if !question.hint.isEmpty {
                    Button {
                        withAnimation(motion.reveal) { showHint.toggle() }
                    } label: {
                        Label(showHint ? "Скрыть подсказку" : "Подсказка", systemImage: "lightbulb")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(PressButtonStyle())
                }
                Spacer()
                Button {
                    advance()
                } label: {
                    HStack(spacing: 4) {
                        Text("Пропустить")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityIdentifier("practice.skip")
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
        }

        if isExam {
            Color.clear.frame(height: 0).onChange(of: draft) { _, _ in saveDraft() }
        }
    }

    private var keyboardType: UIKeyboardType {
        switch question.kind {
        case .integer: .numbersAndPunctuation
        case .decimal, .integerPair: .numbersAndPunctuation
        case .digits, .unordered: .numberPad
        default: .default
        }
    }

    private func result(_ verdict: Verdict) -> some View {
        let badgeColor: Color
        let badgeIcon: String
        let heading: String
        switch verdict {
        case .correct:
            badgeColor = ThemeManager.success
            badgeIcon = "checkmark"
            heading = "Верно!"
        case .incorrect:
            badgeColor = ThemeManager.error
            badgeIcon = "xmark"
            heading = "Неверно"
        case .selfCheck, .invalid:
            badgeColor = ThemeManager.warning
            badgeIcon = "questionmark"
            heading = "Самопроверка"
        }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: badgeIcon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(badgeColor, in: Circle())
                    .symbolEffect(.bounce, value: motion.enabled ? lastFeedback?.id : nil)

                VStack(alignment: .leading, spacing: 2) {
                    Text(heading)
                        .font(.headline)
                        .foregroundStyle(badgeColor)
                    Text("Ваш ответ: \(session.inputs[question.id, default: "—"])")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if question.canGrade {
                HStack {
                    Text("Правильный ответ")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(question.answers.joined(separator: " / "))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(ThemeManager.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                withAnimation(motion.reveal) { solutionExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                    Text(solutionExpanded ? "Скрыть разбор решения" : "Посмотреть решение")
                        .fontWeight(.medium)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .rotationEffect(.degrees(solutionExpanded ? 180 : 0))
                }
                .font(.subheadline)
                .foregroundStyle(theme.accent)
                .padding(.vertical, 4)
            }
            .buttonStyle(PressButtonStyle())

            .accessibilityIdentifier("practice.solution")

            HStack(spacing: 10) {
                Button {
                    retry()
                } label: {
                    Text("Повторить")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PressButtonStyle(appearance: .bordered))

                .accessibilityIdentifier("practice.retry")

                Button {
                    advance()
                } label: {
                    Text(session.index + 1 < session.questions.count ? "Дальше" : "Итоги")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PressButtonStyle(appearance: .primary))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var inlineSolution: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(SolutionSteps.title(for: question))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            SolutionSteps(question: question)
            Divider()
            Text(question.source).font(.footnote).foregroundStyle(.secondary)
            if let url = question.sourceURL {
                Link("Открыть источник", destination: url)
                    .font(.footnote.weight(.medium))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var summary: some View {
        let total = max(1, session.questions.count)
        let accuracy = 100 * session.correct / total
        let selfChecked = session.results.values.filter { $0 == .selfCheck }.count

        return ScrollView {
            VStack(spacing: 20) {
                TelegramHeroHeader(
                    icon: session.errors == 0 ? "checkmark" : "flag.checkered",
                    avatarColor: session.errors == 0 ? ThemeManager.success : theme.accent,
                    value: "\(session.correct) / \(session.questions.count)",
                    statusText: session.correct == session.questions.count ? "Без единой ошибки!" : "Успешность \(accuracy)%",
                    statusIcon: session.errors == 0 ? "checkmark.circle.fill" : "chart.bar.fill",
                    statusColor: session.errors == 0 ? ThemeManager.success : theme.accent,
                    caption: "Тренировка завершена",
                    captionIcon: "clock",
                    progress: Double(session.correct) / Double(total)
                )
                .smoothAppear(delay: 0.02)

                TelegramCard {
                    Row(title: "Верные ответы", icon: "checkmark", color: ThemeManager.success, detail: "\(session.correct)", boldTitle: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    TelegramDivider()
                    Row(title: "Ошибки", icon: "xmark", color: ThemeManager.error, detail: "\(session.errors)", boldTitle: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    if selfChecked > 0 {
                        TelegramDivider()
                        Row(title: "Самопроверка", icon: "questionmark", color: ThemeManager.warning, detail: "\(selfChecked)", boldTitle: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                }
                .smoothAppear(delay: 0.08)

                Button("Готово") { dismiss() }
                    .accessibilityIdentifier("practice.done")
                    .buttonStyle(PressButtonStyle(appearance: .primary))
                    .smoothAppear(delay: 0.12)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
    }

    private func prepareQuestion() {
        var next = session
        if next.mode == .trueFalse, next.choices[question.id] == nil {
            next.choices[question.id] = question.choices.randomElement()
            commit(next)
        } else if next.index == 0 && next.results.isEmpty {
            commit(next)
        }
    }

    private func grade(_ input: String) {
        var next = session
        guard let attempt = next.record(input, for: question, seconds: model.timeOnItem()) else {
            withAnimation(motion.change) { invalid = true }
            return
        }
        post(attempt, session: next)
    }

    private func gradeJudgement(_ agrees: Bool, proposed: String) {
        guard verdict == nil else { return }
        let expected = AnswerChecker.check(proposed, question: question) == .correct
        let result: Verdict = expected == agrees ? .correct : .incorrect
        let input = agrees ? "Верно" : "Ошибка"
        var next = session
        next.inputs[question.id] = "\(proposed) — \(input)"
        next.results[question.id] = result
        post(Attempt(question: question, input: next.inputs[question.id] ?? input,
                     verdict: result, seconds: model.timeOnItem()), session: next)
    }

    private func post(_ attempt: Attempt, session: Session) {
        guard commit(session, attempts: [attempt], animation: motion.result) else { return }
        keyboard = false
        invalid = false
        showHint = false
        lastFeedback = GradingFeedback(id: attempt.id, verdict: attempt.verdict)
    }

    private func retry() {
        var next = session
        next.retry()
        if commit(next, animation: motion.change) {
            draft = ""
            showHint = false
            solutionExpanded = false
            model.itemStarted = Date()
        }
    }

    private func saveDraft() {
        guard isExam, session.finished == nil, session.inputs[question.id, default: ""] != draft else { return }
        var next = session
        next.inputs[question.id] = draft
        commit(next)
    }

    private func move(to index: Int) {
        guard session.questions.indices.contains(index), index != session.index else { return }
        movingForward = index > session.index
        var next = session
        if isExam { snapshotExamDraft(in: &next) }
        next.index = index
        let nextDraft = next.inputs[next.question.id] ?? ""
        if commit(next, animation: motion.slide) {
            draft = nextDraft
            invalid = false
            showHint = false
            solutionExpanded = false
            keyboard = false
            model.itemStarted = Date()
            prepareQuestion()
        }
    }

    private func snapshotExamDraft(in next: inout Session) {
        next.inputs[question.id] = draft
        var seconds = next.secondsByQuestion ?? [:]
        let end = min(Date(), next.deadline ?? .distantFuture)
        seconds[question.id, default: 0] += max(0, Int(end.timeIntervalSince(model.itemStarted)))
        next.secondsByQuestion = seconds
    }

    private func advance() {
        if session.index + 1 < session.questions.count { move(to: session.index + 1) }
        else { finish() }
    }

    private func finish() {
        guard session.finished == nil else { return }
        var next = session
        if isExam { snapshotExamDraft(in: &next) }
        let attempts = isExam ? next.submit() : []
        if !isExam { next.finished = Date() }
        if commit(next, attempts: attempts, animation: motion.reveal) { keyboard = false }
    }

    @discardableResult
    private func commit(_ updated: Session, attempts: [Attempt] = [], animation: Animation? = nil) -> Bool {
        do {
            try Repository(context: context).save(session: updated, attempts: attempts)
            if let animation {
                withAnimation(animation) { model.session = updated }
            } else {
                model.session = updated
            }
            return true
        } catch {
            issue = error.localizedDescription
            return false
        }
    }
}

private struct SolutionSteps: View {
    let question: Question

    static func title(for question: Question) -> String {
        question.kind == .written ? "Критерии и самопроверка" : "Решение"
    }

    var body: some View {
        if question.solution.isEmpty {
            Text("Подробное решение отсутствует.").foregroundStyle(.secondary)
        } else {
            ForEach(question.solution.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 6) {
                    Text("ШАГ \(index + 1)")
                        .font(.caption.weight(.bold))
                        .tracking(0.3)
                        .foregroundStyle(.secondary)
                    RichText(question.solution[index])
                }
            }
        }
    }
}

struct SolutionScreen: View {
    let question: Question

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(question.topic)
                        .font(.headline)
                    RichText(question.prompt)
                }
                .padding(.vertical, 4)
                .groupedRow()

                if let diagram = question.diagram { DiagramView(diagram: diagram).groupedRow() }
                AttachmentList(names: question.attachments).groupedRow()
                if question.canGrade {
                    Row(
                        title: question.answers.joined(separator: " / "),
                        subtitle: "Правильный ответ",
                        icon: "checkmark",
                        color: ThemeManager.success,
                        boldTitle: true
                    )
                    .groupedRow()
                }
            } header: { Text("Задание № \(question.number)") }

            Section {
                SolutionSteps(question: question)
                    .padding(.vertical, 4)
                    .groupedRow()
            } header: { Text(SolutionSteps.title(for: question)) }

            Section {
                Row(title: question.source, icon: "doc.text", color: ThemeManager.mutedBadge).groupedRow()
                if let url = question.sourceURL {
                    Link(destination: url) {
                        Row(title: "Открыть источник", icon: "safari", isAction: true)
                    }
                    .groupedRow()
                }
            } header: { Text("Источник") }
        }
        .grouped()
        .navigationTitle("Разбор задания")
        .navigationBarTitleDisplayMode(.inline)
    }
}
