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
    @FocusState private var keyboard: Bool
    @AppStorage("haptics") private var haptics = true
    @State private var issue: String?
    @State private var invalid = false
    @State private var showHint = false
    @State private var confirmFinish = false
    @State private var draft = ""
    @State private var solutionExpanded = false
    @State private var lastFeedback: GradingFeedback?
    private var motion = AppMotion()

    private struct GradingFeedback: Equatable {
        let id: UUID
        let verdict: Verdict
    }

    private enum ScrollAnchor: Hashable { case solution }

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
        .sensoryFeedback(.selection, trigger: solutionExpanded) { _, expanded in haptics && expanded }
        .modifier(ErrorNotice(issue: $issue))
    }

    private var exercise: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    HStack {
                        Text("№ \(question.number) · \(question.subject.title)")
                        Spacer()
                        Text("\(session.index + 1) / \(session.questions.count)")
                            .monospacedDigit()
                            .contentTransition(motion.enabled ? .numericText() : .identity)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .animation(motion.change, value: session.index)
                    ProgressView(value: Double(session.index + 1), total: Double(session.questions.count))
                        .accessibilityLabel("Прогресс по заданиям")
                        .animation(motion.change, value: session.index)
                    if isExam { examNavigation }
                    questionCard

                    if let verdict, !isExam {
                        result(verdict)
                            .transition(resultTransition(for: verdict))
                        if solutionExpanded {
                            inlineSolution
                                .transition(motion.enabled ? .opacity : .identity)
                                .id(ScrollAnchor.solution)
                                .onAppear {
                                    withAnimation(motion.reveal) {
                                        reader.scrollTo(ScrollAnchor.solution, anchor: .top)
                                    }
                                }
                        }
                    } else { inputControls }

                    if !isExam && showHint && !question.hint.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Подсказка", systemImage: "lightbulb").font(.headline)
                            RichText(question.hint)
                        }
                        .padding(12)
                        .transition(motion.enabled ? .opacity : .identity)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var questionCard: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 13) {
                Text(question.topic).font(.title3.bold())
                RichText(question.prompt)
                if let diagram = question.diagram { DiagramView(diagram: diagram) }
                AttachmentList(names: question.attachments)
            }
            .id(question.id)
            .transition(motion.enabled ? .opacity : .identity)
        }
        .animation(motion.change, value: question.id)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func resultTransition(for verdict: Verdict) -> AnyTransition {
        guard motion.enabled else { return .identity }
        if verdict == .correct {
            return .asymmetric(insertion: .scale(scale: 0.96, anchor: .top).combined(with: .opacity),
                               removal: .opacity)
        }
        return .opacity
    }

    private var examNavigation: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let deadline = session.deadline {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    let remaining = max(0, Int(ceil(deadline.timeIntervalSince(timeline.date))))
                    Label(Duration.seconds(remaining).formatted(.time(pattern: .hourMinuteSecond)), systemImage: "timer")
                        .monospacedDigit()
                        .task(id: remaining == 0) { if remaining == 0 { finish() } }
                }
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    let seconds = max(0, Int(timeline.date.timeIntervalSince(session.started)))
                    Label(Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond)), systemImage: "stopwatch")
                        .monospacedDigit()
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(session.questions.indices, id: \.self) { index in
                        let item = session.questions[index]
                        Button {
                            move(to: index)
                        } label: {
                            Text("\(item.number)").monospacedDigit()
                                .fontWeight(index == session.index ? .bold : .regular)
                                .frame(minWidth: 40, minHeight: 40)
                                .background(ThemeManager.elevated, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .accessibilityLabel("Задание \(item.number)")
                        .accessibilityValue(session.inputs[item.id, default: ""].isEmpty ? "Без ответа" : "Ответ сохранён")
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private var inputControls: some View {
        if session.mode == .choice {
            ForEach(Array(Set(question.choices)).sorted(), id: \.self) { choice in
                Button(choice) { grade(choice) }.buttonStyle(PressButtonStyle(appearance: .bordered))
            }
        } else if session.mode == .trueFalse, let proposed = session.choices[question.id] {
            Text("Предложенный ответ: \(proposed)").font(.headline)
            HStack {
                Button("Верно") { gradeJudgement(true, proposed: proposed) }
                Button("Ошибка") { gradeJudgement(false, proposed: proposed) }
            }.buttonStyle(PressButtonStyle(appearance: .bordered))
        } else {
            if question.kind == .written {
                TextField("Ваше решение", text: $draft, axis: .vertical)
                    .lineLimit(4...12).focused($keyboard)
                    .textFieldStyle(.roundedBorder)
            } else {
                TextField("Ваш ответ", text: $draft)
                    .keyboardType(keyboardType)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($keyboard)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(isExam ? .done : .go)
                    .onSubmit { isExam ? saveDraft() : grade(draft) }
            }
            if invalid {
                Label("Ожидается: \(question.kind.title.lowercased())", systemImage: "exclamationmark.circle")
                    .foregroundStyle(ThemeManager.error).font(.footnote)
            }
            if !isExam {
                Button(question.canGrade ? "Проверить" : "Сохранить для самопроверки") { grade(draft) }
                    .buttonStyle(PressButtonStyle(appearance: .primary))
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        if isExam {
            HStack {
                Button("Назад") { move(to: session.index - 1) }.disabled(session.index == 0)
                Spacer()
                Button("Дальше") { move(to: session.index + 1) }.disabled(session.index + 1 >= session.questions.count)
            }.buttonStyle(PressButtonStyle(appearance: .bordered))
            Button("Завершить вариант") { confirmFinish = true }.buttonStyle(PressButtonStyle(appearance: .primary))
        } else {
            HStack {
                if !question.hint.isEmpty {
                    Button("Подсказка") { withAnimation(motion.change) { showHint.toggle() } }
                }
                Spacer()
                Button("Пропустить") { advance() }
            }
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
        VStack(alignment: .leading, spacing: 12) {
            if verdict == .correct {
                Label("Верно!", systemImage: "checkmark.circle.fill").foregroundStyle(ThemeManager.success)
            } else if verdict == .incorrect {
                Label("Неверно", systemImage: "xmark.circle.fill").foregroundStyle(ThemeManager.error)
            } else {
                Label("Самопроверка", systemImage: "person.crop.circle.badge.questionmark")
            }
            Text("Ваш ответ: \(session.inputs[question.id, default: "—"])")
            if question.canGrade { Text("Правильный ответ: \(question.answers.joined(separator: " / "))") }
            Button {
                withAnimation(motion.reveal) { solutionExpanded.toggle() }
            } label: {
                Label(solutionExpanded ? "Скрыть решение" : "Посмотреть решение",
                      systemImage: solutionExpanded ? "chevron.up" : "chevron.down")
                    .contentTransition(motion.enabled ? .opacity : .identity)
            }
            .buttonStyle(PressButtonStyle())
            HStack {
                Button("Повторить задание") { retry() }.buttonStyle(PressButtonStyle(appearance: .bordered))
                Spacer()
                Button("Дальше") { advance() }.buttonStyle(PressButtonStyle(appearance: .primary))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private var inlineSolution: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(SolutionSteps.title(for: question))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            SolutionSteps(question: question)
            Divider()
            Text(question.source).font(.footnote).foregroundStyle(.secondary)
            if let url = question.sourceURL { Link("Открыть источник", destination: url) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ThemeManager.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private var summary: some View {
        List {
            Section {
                Row(title: "Верно", icon: "checkmark.circle", color: ThemeManager.success, detail: "\(session.correct)").groupedRow()
                Row(title: "Ошибки", icon: "xmark.circle", color: ThemeManager.error, detail: "\(session.errors)").groupedRow()
                Row(title: "Самопроверка", detail: "\(session.results.values.filter { $0 == .selfCheck }.count)").groupedRow()
            }
            Button("Готово") { dismiss() }.groupedRow()
        }.grouped()
    }

    private func prepareQuestion() {
        var next = session
        if next.mode == .trueFalse, next.choices[question.id] == nil {
            next.choices[question.id] = question.choices.randomElement()
        }
        commit(next)
    }

    private func grade(_ input: String) {
        var next = session
        guard let attempt = next.record(input, for: question, seconds: model.timeOnItem()) else {
            invalid = true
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
        guard session.questions.indices.contains(index) else { return }
        var next = session
        if isExam { snapshotExamDraft(in: &next) }
        next.index = index
        if commit(next) {
            draft = session.inputs[question.id] ?? ""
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
        if commit(next, attempts: attempts) { keyboard = false }
    }

    @discardableResult
    private func commit(_ updated: Session, attempts: [Attempt] = [], animation: Animation? = nil) -> Bool {
        do {
            try Repository(context: context).save(session: updated, attempts: attempts)
            withAnimation(animation) { model.session = updated }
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
                VStack(alignment: .leading, spacing: 7) {
                    Text("Шаг \(index + 1)").font(.footnote.bold()).foregroundStyle(.secondary)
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
                RichText(question.prompt).groupedRow()
                if let diagram = question.diagram { DiagramView(diagram: diagram).groupedRow() }
                AttachmentList(names: question.attachments).groupedRow()
                if question.canGrade {
                    Row(title: "Правильный ответ", subtitle: question.answers.joined(separator: " / "),
                        icon: "checkmark.circle", color: ThemeManager.success).groupedRow()
                }
            } header: { Text("Задание \(question.number)") }
            Section {
                SolutionSteps(question: question).groupedRow()
            } header: { Text(SolutionSteps.title(for: question)) }
            Section {
                Text(question.source).groupedRow()
                if let url = question.sourceURL { Link("Открыть источник", destination: url).groupedRow() }
            } header: { Text("Источник") }
        }
        .grouped()
        .navigationTitle("Разбор задания")
        .navigationBarTitleDisplayMode(.inline)
    }
}
