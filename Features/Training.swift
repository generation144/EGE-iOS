import SwiftUI
import SwiftData

struct SubjectScreen: View {
    let subject: Subject
    @Query private var bank: [BankRow]
    @Query private var attempts: [AttemptRow]
    @AppStorage("haptics") private var haptics = true
    @State private var year = 2027
    private var motion = AppMotion()

    init(subject: Subject) {
        self.subject = subject
        let key = subject.rawValue
        _bank = Query(filter: #Predicate { $0.subject == key }, sort: \BankRow.number)
        _attempts = Query(filter: #Predicate { $0.subject == key })
    }

    private struct TopicRow: Identifiable {
        let id: Int
        let title: String
        let items: [BankRow]
    }

    private var years: [Int] {
        Array(Set(bank.map(\.year) + [2027])).filter { $0 > 0 }.sorted(by: >)
    }

    private var sections: [TopicRow] {
        let groups = Dictionary(grouping: bank.filter { $0.year == year }, by: \.number)
        var topics = groups.mapValues { $0.first?.topic ?? "" }
        if year == 2027 {
            for (index, topic) in Specifications.topics(subject).enumerated() { topics[index + 1] = topic }
        }
        return topics.keys.sorted().map { TopicRow(id: $0, title: topics[$0, default: ""], items: groups[$0, default: []]) }
    }

    private var yearSelection: Binding<Int> {
        Binding(get: { year }, set: { next in
            withAnimation(motion.change) { year = next }
        })
    }

    var body: some View {
        let allYearIDs = Set(sections.flatMap(\.items).map(\.id))
        let totalSolved = Set(
            attempts.filter { allYearIDs.contains($0.questionID) && $0.outcome == Verdict.correct.rawValue }.map(\.questionID)
        ).count
        let totalCount = allYearIDs.count
        let pct = totalCount == 0 ? 0 : min(100, totalSolved * 100 / totalCount)

        List {
            Section {
                TelegramHeroHeader(
                    monogram: subject.monogram,
                    avatarColor: subject.color,
                    value: "\(totalSolved) / \(totalCount)",
                    statusText: totalCount > 0 && totalSolved == totalCount ? "Все задания решены" : "Освоено \(pct)%",
                    statusIcon: totalCount > 0 && totalSolved == totalCount ? "checkmark.circle.fill" : "chart.pie.fill",
                    statusColor: totalSolved > 0 ? ThemeManager.success : subject.color,
                    caption: year == 0 ? "Авторский банк заданий" : "Структура ЕГЭ \(String(year))",
                    captionIcon: "book.closed",
                    progress: totalCount == 0 ? 0 : Double(totalSolved) / Double(totalCount)
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            Section {
                Picker("Банк заданий", selection: yearSelection) {
                    Text("Авторский банк").tag(0)
                    ForEach(years, id: \.self) {
                        Text("ЕГЭ \(String($0))").tag($0)
                    }
                }
                .groupedRow()
            }

            if sections.isEmpty {
                ContentUnavailableView("Банк этого года пуст", systemImage: "tray",
                                       description: Text("Выберите авторский банк или добавьте материалы через настройки."))
                    .groupedRow()
            }

            Section {
                ForEach(sections) { section in
                    let topic = section.title
                    let ids = Set(section.items.map(\.id))
                    let solved = Set(
                        attempts.filter { ids.contains($0.questionID) && $0.outcome == Verdict.correct.rawValue }.map(\.questionID)
                    ).count
                    let completed = !ids.isEmpty && solved == ids.count

                    NavigationLink {
                        ModePicker(subject: subject, year: year, number: section.id, topic: topic)
                    } label: {
                        Row(
                            title: topic,
                            subtitle: ids.isEmpty ? "Заданий пока нет" : "Решено \(solved) из \(ids.count)",
                            badgeText: "\(section.id)",
                            color: ids.isEmpty ? ThemeManager.mutedBadge.opacity(0.45) : (completed ? ThemeManager.success : subject.color),
                            detail: ids.isEmpty ? nil : "\(solved)/\(ids.count)",
                            detailColor: completed ? ThemeManager.success : nil,
                            animatesDetail: true,
                            boldTitle: !ids.isEmpty
                        )
                    }
                    .disabled(ids.isEmpty)
                    .groupedRow()
                }
            } header: {
                if !sections.isEmpty { Text("Номера заданий") }
            }
        }
        .grouped()
        .navigationTitle(subject.shortTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: year) { _, _ in haptics }
    }
}

struct ModePicker: View {
    let subject: Subject
    let year: Int
    let number: Int
    let topic: String
    @Environment(\.modelContext) private var context
    @AppStorage("haptics") private var haptics = true
    @State private var bank: [Question] = []
    @State private var selectedSession: Session?
    @State private var count = 5
    @State private var shuffle = true
    @State private var issue: String?
    private var motion = AppMotion()

    private var theoryNumber: Int {
        guard year == 0 else { return number }
        switch (subject, number) {
        case (.mathematics, 9): return 13
        case (.computerScience, 1): return 2
        case (.computerScience, 9): return 14
        default: return number
        }
    }

    private var quiz: [Question] {
        bank.filter { question in
            question.canGrade && question.choices.count >= 2 &&
            question.choices.contains { AnswerChecker.check($0, question: question) == .correct } &&
            question.choices.contains { AnswerChecker.check($0, question: question) == .incorrect }
        }
    }

    init(subject: Subject, year: Int, number: Int, topic: String) {
        self.subject = subject
        self.year = year
        self.number = number
        self.topic = topic
    }

    var body: some View {
        List {
            Section {
                Picker("Количество", selection: $count) {
                    Text("5").tag(5)
                    Text("10").tag(10)
                    Text("20").tag(20)
                    Text("Все доступные").tag(0)
                }
                .groupedRow()
                Toggle("Случайный порядок", isOn: $shuffle)
                    .groupedRow()
            } header: { Text("Параметры сессии") }

            Section {
                mode(.direct, "Самостоятельный ввод ответа", "pencil", subject.color, bank)
                if !quiz.isEmpty {
                    mode(.choice, "Выберите один верный вариант", "checklist", ThemeManager.telegramBlue, quiz)
                    mode(.trueFalse, "Оцените предложенный ответ", "checkmark", ThemeManager.success, quiz)
                }
            } header: { Text("Свободная тренировка") }

            Section {
                NavigationLink {
                    TheoryScreen(subject: subject, number: theoryNumber, cards: true)
                } label: {
                    Row(title: "Флеш-карточки", subtitle: "Правила, формулы и примеры", icon: "rectangle.on.rectangle", color: ThemeManager.warning)
                }
                .groupedRow()

                NavigationLink {
                    MistakesScreen(subject: subject, number: number, year: year)
                } label: {
                    Row(title: "Работа над ошибками", subtitle: "Повторение сложных заданий", icon: "arrow.counterclockwise", color: ThemeManager.coralColor)
                }
                .groupedRow()
            } header: { Text("Повторение и теория") }
        }
        .grouped()
        .navigationDestination(item: $selectedSession) { SessionScreen(session: $0) }
        .animation(motion.change, value: bank.count)
        .navigationTitle("№ \(number) · \(topic)")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: count) { _, _ in haptics }
        .task {
            do { bank = try Repository(context: context).trainingBank(subject: subject, year: year, number: number) }
            catch { issue = error.localizedDescription }
        }
        .modifier(ErrorNotice(issue: $issue))
    }

    private func mode(_ mode: SessionMode, _ subtitle: String, _ icon: String, _ badgeColor: Color, _ questions: [Question]) -> some View {
        Button {
            let ordered = shuffle ? questions.shuffled() : questions
            selectedSession = Session(title: topic, mode: mode,
                                      questions: Array(ordered.prefix(count == 0 ? ordered.count : count)))
        } label: {
            Row(
                title: mode.rawValue,
                subtitle: subtitle,
                icon: icon,
                color: badgeColor,
                detail: "\(questions.count)",
                animatesDetail: true,
                boldTitle: true
            )
        }
        .disabled(questions.isEmpty)
        .groupedRow()
    }
}

struct GeneratorScreen: View {
    @AppStorage("haptics") private var haptics = true
    @State private var subject = Subject.mathematics
    @State private var number = 1
    @State private var selectedSession: Session?
    @State private var count = 5
    private var motion = AppMotion()

    private var availableNumbers: [Int] {
        subject == .mathematics ? [1, 4, 6, 8, 9, 15] : [1, 4, 6, 8, 9]
    }

    var body: some View {
        List {
            Section {
                TelegramHeroHeader(
                    icon: "wand.and.stars",
                    avatarColor: subject.color,
                    value: "\(count) задач",
                    statusText: Seed.generate(subject, number, 1).topic,
                    statusIcon: "sparkles",
                    statusColor: subject.color,
                    caption: "\(subject.title) · задание № \(number)",
                    captionIcon: "number"
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            Section {
                Picker("Предмет", selection: Binding(get: { subject }, set: { next in
                    withAnimation(motion.change) {
                        subject = next
                        number = 1
                    }
                })) {
                    ForEach([Subject.mathematics, .computerScience]) { Text($0.title).tag($0) }
                }
                .groupedRow()

                Picker("Тема", selection: Binding(get: { number }, set: { next in
                    withAnimation(motion.change) { number = next }
                })) {
                    ForEach(availableNumbers, id: \.self) {
                        Text("№ \($0) · \(Seed.generate(subject, $0, 1).topic)").tag($0)
                    }
                }
                .groupedRow()

                Stepper("Количество заданий: \(count)", value: $count, in: 1...20)
                    .groupedRow()
            } header: { Text("Настройки генератора") }

            Section {
                NavigationLink {
                    let parameters = Array((9...150).shuffled().prefix(count))
                    SessionScreen(session: Session(title: "Авторская тренировка", mode: .direct,
                                                   questions: parameters.map { Seed.generate(subject, number, $0) }))
                } label: {
                    Row(title: "Начать тренировку", icon: "play.circle.fill", isAction: true)
                }
                .groupedRow()
            }
        }
        .grouped()
        .navigationTitle("Генератор")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: subject) { _, _ in haptics }
        .sensoryFeedback(.selection, trigger: number) { _, _ in haptics }
    }
}
