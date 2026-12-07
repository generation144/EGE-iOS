import SwiftUI
import SwiftData

struct ExamPicker: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \StoredValue.key) private var values: [StoredValue]
    @Query private var bank: [BankRow]
    @State private var subject = Subject.russian
    @State private var year = 2027
    @State private var importExam = false
    @State private var selectedSession: Session?
    @State private var pendingReplacement: Session?
    @State private var issue: String?

    private var sets: [QuestionSet] {
        values.filter { $0.key.hasPrefix("set-") }.compactMap { $0.decode(QuestionSet.self) }
            .filter { $0.questions.allSatisfy { $0.subject == subject && $0.year == year } }
    }
    private var session: Session? {
        values.first(where: { $0.key == "exam" })?.decode(Session.self)
    }

    var body: some View {
        List {
            if let session, session.mode == .exam {
                Section {
                    NavigationLink {
                        SessionScreen(session: session)
                    } label: {
                        Row(title: session.finished == nil ? "Продолжить вариант" : "Последний результат",
                            subtitle: session.title, icon: "clock.arrow.circlepath")
                    }.groupedRow()
                }
            }
            Section {
                Picker("Предмет", selection: $subject) {
                    ForEach(Subject.allCases) { Text($0.title).tag($0) }
                }.groupedRow()
                Picker("Год", selection: $year) {
                    Text("Авторский банк").tag(0)
                    ForEach(Array(Set(bank.map(\.year) + [2027])).filter { $0 > 0 }.sorted(by: >), id: \.self) {
                        Text("ЕГЭ \(String($0))").tag($0)
                    }
                }.groupedRow()
            }
            Section {
                ForEach(sets) { set in
                    Button {
                        launch(Session(title: set.title, mode: .exam, questions: set.questions,
                                       rules: set.rules.flatMap { $0.valid(for: set.questions) ? $0 : nil }))
                    } label: {
                        Row(title: set.title, subtitle: "\(set.questions.count) заданий", icon: "doc.text")
                    }.groupedRow()
                }
                Button {
                    makeRandom()
                } label: {
                    Row(title: year == 0 ? "Случайный тренировочный набор" : "Случайный вариант",
                        subtitle: year == 0 ? "По одному заданию из каждой темы" : "По подтверждённой схеме варианта",
                        icon: "shuffle")
                }.groupedRow()
                .disabled(year > 0 && !sets.contains { $0.rules?.valid(for: $0.questions) == true })
                Button { importExam = true } label: {
                    Row(title: "Импортировать вариант", icon: "square.and.arrow.down")
                }.groupedRow()
            } header: { Text("Варианты") }
        }
        .grouped()
        .navigationTitle("Варианты ЕГЭ")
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

    var body: some View {
        List {
            Section {
                let completed = session.questions.filter { !session.inputs[$0.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
                Row(title: "Выполнено", detail: "\(completed) / \(session.questions.count)").groupedRow()
                Row(title: "Верно", icon: "checkmark.circle", color: ThemeManager.success, detail: "\(session.correct)").groupedRow()
                Row(title: "Ошибки", icon: "xmark.circle", color: ThemeManager.error, detail: "\(session.errors)").groupedRow()
                Row(title: "Выполнение", detail: "\(100 * completed / max(1, session.questions.count))%").groupedRow()
                Row(title: "Время", detail: Duration.seconds(session.elapsed).formatted(.time(pattern: .hourMinuteSecond))).groupedRow()
                if let points = session.primary {
                    Row(title: "Подтверждённые первичные баллы", detail: "\(points)").groupedRow()
                }
                if let score = session.score {
                    Row(title: "Тестовые баллы", detail: "\(score)").groupedRow()
                }
            } header: { Text("Результат") }
            Section {
                ForEach(session.questions) { question in
                    NavigationLink { SolutionScreen(question: question) } label: {
                        let outcome = session.results[question.id]
                        let input = session.inputs[question.id, default: ""]
                        Row(title: "\(question.number) · \(question.topic)",
                            subtitle: input.isEmpty ? nil : "Ваш ответ: \(input)",
                            detail: label(outcome, input: input))
                    }.groupedRow()
                }
            } header: { Text("Подробный разбор") }
        }.grouped()
    }

    private func label(_ verdict: Verdict?, input: String) -> String {
        switch verdict {
        case .correct: "Верно"
        case .incorrect: "Неверно"
        case .selfCheck: "Самопроверка"
        case .invalid: "Формат"
        case nil: input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Пропуск" : "Формат"
        }
    }
}
