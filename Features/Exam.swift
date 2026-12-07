import SwiftUI
import SwiftData

struct ExamPicker: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \StoredValue.key) private var values: [StoredValue]
    @Query private var bank: [BankRow]
    @AppStorage("haptics") private var haptics = true
    @State private var subject = Subject.russian
    @State private var year = 2027
    @State private var importExam = false
    @State private var selectedSession: Session?
    @State private var pendingReplacement: Session?
    @State private var issue: String?
    private var motion = AppMotion()

    private var sets: [QuestionSet] {
        values.filter { $0.key.hasPrefix("set-") }.compactMap { $0.decode(QuestionSet.self) }
            .filter { $0.questions.allSatisfy { $0.subject == subject && $0.year == year } }
    }

    private var session: Session? {
        values.first(where: { $0.key == "exam" })?.decode(Session.self)
    }

    private var subjectBinding: Binding<Subject> {
        Binding(get: { subject }, set: { next in
            withAnimation(motion.change) { subject = next }
        })
    }

    private var yearBinding: Binding<Int> {
        Binding(get: { year }, set: { next in
            withAnimation(motion.change) { year = next }
        })
    }

    var body: some View {
        List {
            if let session, session.mode == .exam {
                Section {
                    NavigationLink {
                        SessionScreen(session: session)
                    } label: {
                        Row(
                            title: session.finished == nil ? "Продолжить вариант" : "Последний результат",
                            subtitle: session.title,
                            icon: session.finished == nil ? "play.fill" : "clock.arrow.circlepath",
                            color: session.finished == nil ? ThemeManager.success : ThemeManager.telegramBlue,
                            boldTitle: true
                        )
                    }
                    .groupedRow()
                } header: { Text("Активная сессия") }
            }

            Section {
                Picker("Предмет", selection: subjectBinding) {
                    ForEach(Subject.allCases) { Text($0.title).tag($0) }
                }
                .groupedRow()

                Picker("Год", selection: yearBinding) {
                    Text("Авторский банк").tag(0)
                    ForEach(Array(Set(bank.map(\.year) + [2027])).filter { $0 > 0 }.sorted(by: >), id: \.self) {
                        Text("ЕГЭ \(String($0))").tag($0)
                    }
                }
                .groupedRow()
            } header: { Text("Параметры экзамена") }

            Section {
                ForEach(sets) { set in
                    Button {
                        launch(Session(title: set.title, mode: .exam, questions: set.questions,
                                       rules: set.rules.flatMap { $0.valid(for: set.questions) ? $0 : nil }))
                    } label: {
                        Row(
                            title: set.title,
                            subtitle: "\(set.questions.count) заданий · с таймером",
                            icon: "doc.text.fill",
                            color: subject.color,
                            boldTitle: true,
                            showsChevron: true
                        )
                    }
                    .buttonStyle(PressButtonStyle())
                    .groupedRow()
                }

                Button {
                    makeRandom()
                } label: {
                    Row(
                        title: year == 0 ? "Случайный тренировочный набор" : "Собрать случайный вариант",
                        subtitle: year == 0 ? "По одному заданию из каждой темы" : "По подтверждённой спецификации ФИПИ",
                        icon: "shuffle",
                        color: ThemeManager.warning,
                        boldTitle: true,
                        showsChevron: true
                    )
                }
                .buttonStyle(PressButtonStyle())
                .groupedRow()
                .disabled(year > 0 && !sets.contains { $0.rules?.valid(for: $0.questions) == true })

                Button {
                    importExam = true
                } label: {
                    Row(title: "Импортировать вариант из файла", icon: "square.and.arrow.down", isAction: true)
                }
                .buttonStyle(PressButtonStyle())
                .groupedRow()
            } header: { Text("Доступные варианты") }
        }
        .grouped()
        .navigationTitle("Варианты ЕГЭ")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: subject) { _, _ in haptics }
        .sensoryFeedback(.selection, trigger: year) { _, _ in haptics }
        .navigationDestination(item: $selectedSession) { SessionScreen(session: $0) }
        .confirmationDialog("Начать новый вариант и заменить текущий черновик?", isPresented: Binding(
            get: { pendingReplacement != nil }, set: { if !$0 { pendingReplacement = nil } }
        )) {
            Button("Начать новый вариант", role: .destructive) {
                selectedSession = pendingReplacement
                pendingReplacement = nil
            }
            Button("Отмена", role: .cancel) { pendingReplacement = nil }
        }
        .sheet(isPresented: $importExam) { ImportScreen(asExam: true) }
        .modifier(ErrorNotice(issue: $issue))
    }

    private func launch(_ next: Session) {
        if let session, session.finished == nil { pendingReplacement = next }
        else { selectedSession = next }
    }

    private func makeRandom() {
        do {
            let questions = try Repository(context: context).trainingBank(subject: subject, year: year)
            let groups = Dictionary(grouping: questions, by: \.number)
            let compatible = sets.filter { $0.rules?.valid(for: $0.questions) == true }
            let reference = subject == .russian ? compatible.randomElement() : compatible.first
            let rules = reference?.rules
            let numbers = (rules?.requiredNumbers ?? groups.keys.sorted()).sorted()
            let linked: Set<Int>
            if subject == .russian { linked = Set(23...27) }
            else if subject == .computerScience { linked = Set(19...21) }
            else { linked = [] }
            let chosen = numbers.compactMap { number -> Question? in
                let referenceQuestion = reference?.questions.first { $0.number == number }
                if linked.contains(number), let referenceQuestion { return referenceQuestion }
                return groups[number]?.filter { referenceQuestion == nil || $0.kind == referenceQuestion?.kind }.randomElement()
            }
            guard !chosen.isEmpty, chosen.count == numbers.count else {
                issue = "В банке недостаточно совместимых заданий."
                return
            }
            launch(Session(title: year == 0 ? "Тренировочный набор" : "Случайный вариант",
                           mode: .exam, questions: chosen, rules: rules))
        } catch { issue = error.localizedDescription }
    }
}

struct ExamResults: View {
    let session: Session
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        let completed = session.questions.filter {
            !session.inputs[$0.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
        let total = max(1, session.questions.count)
        let heroValue: String = {
            if let score = session.score { return "\(score) б." }
            if let points = session.primary { return "\(points) балл." }
            return "\(session.correct) / \(session.questions.count)"
        }()

        List {
            Section {
                TelegramHeroHeader(
                    icon: session.errors == 0 ? "checkmark" : "rosette",
                    avatarColor: session.errors == 0 ? ThemeManager.success : theme.accent,
                    value: heroValue,
                    statusText: "Верно \(session.correct) из \(session.questions.count)",
                    statusIcon: "checkmark.circle.fill",
                    statusColor: ThemeManager.success,
                    caption: "Время: \(Duration.seconds(session.elapsed).formatted(.time(pattern: .hourMinuteSecond)))",
                    captionIcon: "clock",
                    progress: Double(session.correct) / Double(total)
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            Section {
                Row(title: "Заполнено ответов", icon: "square.and.pencil", color: ThemeManager.telegramBlue, detail: "\(completed) / \(session.questions.count)").groupedRow()
                Row(title: "Верно", icon: "checkmark", color: ThemeManager.success, detail: "\(session.correct)").groupedRow()
                Row(title: "Ошибки", icon: "xmark", color: ThemeManager.error, detail: "\(session.errors)").groupedRow()
                Row(title: "Выполнение", icon: "percent", color: ThemeManager.skyColor, detail: "\(100 * completed / total)%").groupedRow()
                if let points = session.primary {
                    Row(title: "Первичные баллы", icon: "star.fill", color: ThemeManager.warning, detail: "\(points)", boldTitle: true).groupedRow()
                }
                if let score = session.score {
                    Row(title: "Тестовые баллы", icon: "crown.fill", color: ThemeManager.warning, detail: "\(score)", boldTitle: true).groupedRow()
                }
            } header: { Text("Сводка варианта") }

            Section {
                ForEach(session.questions) { question in
                    NavigationLink { SolutionScreen(question: question) } label: {
                        let outcome = session.results[question.id]
                        let input = session.inputs[question.id, default: ""]
                        let style = badgeStyle(outcome, input: input)
                        Row(
                            title: "№ \(question.number) · \(question.topic)",
                            subtitle: input.isEmpty ? "Ответ не введён" : "Ответ: \(input)",
                            icon: style.icon,
                            color: style.color,
                            detail: style.label,
                            detailColor: outcome == .correct ? ThemeManager.success : nil,
                            boldTitle: true
                        )
                    }
                    .groupedRow()
                }
            } header: { Text("Подробный разбор") }
        }
        .grouped()
    }

    private func badgeStyle(_ verdict: Verdict?, input: String) -> (icon: String, color: Color, label: String) {
        switch verdict {
        case .correct:
            return ("checkmark", ThemeManager.success, "Верно")
        case .incorrect:
            return ("xmark", ThemeManager.error, "Неверно")
        case .selfCheck:
            return ("questionmark", ThemeManager.warning, "Самопроверка")
        case .invalid:
            return ("exclamationmark", ThemeManager.warning, "Формат")
        case nil:
            let skipped = input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return (skipped ? "minus" : "exclamationmark", ThemeManager.mutedBadge, skipped ? "Пропуск" : "Формат")
        }
    }
}
