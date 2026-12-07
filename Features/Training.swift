import SwiftUI
import SwiftData

struct SubjectScreen: View {
    let subject: Subject
    @Query private var bank: [BankRow]
    @Query private var attempts: [AttemptRow]
    @State private var year = 2027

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

    private var sections: [TopicRow] {
        let groups = Dictionary(grouping: bank.filter { $0.year == year }, by: \.number)
        var topics = groups.mapValues { $0.first?.topic ?? "" }
        if year == 2027 {
            for (index, topic) in Specifications.topics(subject).enumerated() { topics[index + 1] = topic }
        }
        return topics.keys.sorted().map { TopicRow(id: $0, title: topics[$0, default: ""], items: groups[$0, default: []]) }
    }

    var body: some View {
        List {
            Section {
                Picker("Год", selection: $year) {
                    Text("Авторский банк").tag(0)
                    ForEach(Array(Set(bank.map(\.year) + [2027])).filter { $0 > 0 }.sorted(by: >), id: \.self) {
                        Text("ЕГЭ \(String($0))").tag($0)
                    }
                }.groupedRow()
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
                    let solved = Set(attempts.filter { ids.contains($0.questionID) && $0.outcome == Verdict.correct.rawValue }.map(\.questionID)).count
                    NavigationLink {
                        ModePicker(subject: subject, year: year, number: section.id, topic: topic)
                    } label: {
                        Row(title: "\(section.id) · \(topic)", subtitle: ids.isEmpty ? "Заданий пока нет" : "Решено \(solved) из \(ids.count)")
                    }.disabled(ids.isEmpty).groupedRow()
                }
            } header: { if !sections.isEmpty { Text("Номера заданий") } }
        }
        .grouped()
        .navigationTitle(subject.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ModePicker: View {
    let subject: Subject
    let year: Int
    let number: Int
    let topic: String
    @Environment(\.modelContext) private var context
    @State private var bank: [Question] = []
    @State private var count = 5
    @State private var shuffle = true
    @State private var issue: String?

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

    var body: some View {
        List {
            Section {
                Picker("Количество", selection: $count) {
                    Text("5").tag(5)
                    Text("10").tag(10)
                    Text("20").tag(20)
                    Text("Все доступные").tag(0)
                }.groupedRow()
                Toggle("Случайный порядок", isOn: $shuffle).groupedRow()
            }
            Section {
                mode(.direct, "Самостоятельный ввод", "pencil", bank)
                if !quiz.isEmpty {
                    mode(.choice, "Выберите один вариант", "checklist", quiz)
                    mode(.trueFalse, "Оцените предложенный ответ", "checkmark.circle", quiz)
                }
                NavigationLink { TheoryScreen(subject: subject, number: theoryNumber, cards: true) } label: {
                    Row(title: "Карточки", subtitle: "Правила и формулы", icon: "rectangle.on.rectangle")
                }.groupedRow()
                NavigationLink { MistakesScreen(subject: subject, number: number, year: year) } label: {
                    Row(title: "Работа над ошибками", icon: "arrow.counterclockwise")
                }.groupedRow()
            } header: { Text("Свободная тренировка") }
        }
        .grouped()
        .navigationTitle("№ \(number) · \(topic)")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { bank = try Repository(context: context).trainingBank(subject: subject, year: year, number: number) }
            catch { issue = error.localizedDescription }
        }
        .modifier(ErrorNotice(issue: $issue))
    }

    private func mode(_ mode: SessionMode, _ subtitle: String, _ icon: String, _ questions: [Question]) -> some View {
        NavigationLink {
            let ordered = shuffle ? questions.shuffled() : questions
            SessionScreen(session: Session(title: topic, mode: mode,
                                           questions: Array(ordered.prefix(count == 0 ? ordered.count : count))))
        } label: {
            Row(title: mode.rawValue, subtitle: subtitle, icon: icon, detail: "\(questions.count)")
        }
        .disabled(questions.isEmpty)
        .groupedRow()
    }
}

struct GeneratorScreen: View {
    @State private var subject = Subject.mathematics
    @State private var number = 1
    @State private var count = 5
    var body: some View {
        List {
            Section {
                Picker("Предмет", selection: $subject) {
                    ForEach([Subject.mathematics, .computerScience]) { Text($0.title).tag($0) }
                }.groupedRow()
                .onChange(of: subject) { _, _ in number = 1 }
                Picker("Тема", selection: $number) {
                    ForEach(subject == .mathematics ? [1, 4, 6, 8, 9, 15] : [1, 4, 6, 8, 9], id: \.self) {
                        Text(Seed.generate(subject, $0, 1).topic).tag($0)
                    }
                }.groupedRow()
                Stepper("Заданий: \(count)", value: $count, in: 1...20).groupedRow()
            }
            Section {
                NavigationLink {
                    let parameters = Array((9...150).shuffled().prefix(count))
                    SessionScreen(session: Session(title: "Авторская тренировка", mode: .direct,
                                                   questions: parameters.map { Seed.generate(subject, number, $0) }))
                } label: { Row(title: "Начать", icon: "play.fill") }
                .groupedRow()
            }
        }
        .grouped()
        .navigationTitle("Генератор")
    }
}
