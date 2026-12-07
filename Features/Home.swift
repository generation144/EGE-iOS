import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var theme: ThemeManager
    @AppStorage("goal") private var goal = 10
    @AppStorage("animations") private var animations = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \AttemptRow.date, order: .reverse) private var attempts: [AttemptRow]
    @Query(filter: #Predicate<StoredValue> { $0.key == "session" || $0.key == "exam" }) private var sessions: [StoredValue]
    @Query private var bank: [BankRow]

    private var stats: StudyStats { StudyStats(attempts) }

    var body: some View {
        List {
            Section {
                ForEach(Subject.allCases) { subject in
                    NavigationLink { SubjectScreen(subject: subject) } label: {
                        let total = bank.filter { $0.subject == subject.rawValue }.count
                        let bankIDs = Set(bank.filter { $0.subject == subject.rawValue }.map(\.id))
                        let correct = Set(attempts.filter { bankIDs.contains($0.questionID) && $0.outcome == Verdict.correct.rawValue }.map(\.questionID)).count
                        Row(title: subject.title, subtitle: "\(correct) из \(total) решено",
                            icon: subject.icon, color: subject.color,
                            detail: total == 0 ? nil : "\(min(100, correct * 100 / total))%")
                    }
                    .groupedRow()
                }
            } header: { Text("Предметы") }

            Section {
                VStack(alignment: .leading, spacing: 9) {
                    Row(title: "Решено сегодня", icon: "scope", detail: "\(stats.today) / \(goal)")
                    ProgressView(value: Double(min(stats.today, goal)), total: Double(max(1, goal)))
                        .accessibilityLabel("Ежедневная цель")
                        .animation(animations && !reduceMotion ? .easeInOut(duration: 0.22) : nil, value: stats.today)
                }
                .padding(.vertical, 4)
                .groupedRow()
                Row(title: "Правильные ответы", icon: "checkmark", detail: stats.accuracyText).groupedRow()
                Row(title: "Серия занятий", icon: "flame", detail: "\(stats.streak) дн.").groupedRow()
                Row(title: "Последняя тренировка", icon: "clock",
                    detail: attempts.first?.date.formatted(date: .abbreviated, time: .omitted) ?? "—").groupedRow()
            } header: { Text("Моя подготовка") }

            Section {
                ForEach(sessions.compactMap { $0.decode(Session.self) }.filter { $0.finished == nil }) { session in
                    NavigationLink { SessionScreen(session: session) } label: {
                        Row(title: session.mode == .exam ? "Продолжить вариант" : "Продолжить тренировку", subtitle: session.title, icon: "play.fill")
                    }
                    .groupedRow()
                }
                if let question = recommended {
                    NavigationLink {
                        SessionScreen(session: Session(title: question.topic, mode: .direct, questions: [question]))
                    } label: {
                        Row(title: question.topic, subtitle: "\(question.subject.title) · № \(question.number)",
                            icon: "sparkle")
                    }
                    .groupedRow()
                }
                NavigationLink { MistakesScreen() } label: {
                    Row(title: "Работа над ошибками", icon: "arrow.counterclockwise")
                }
                .groupedRow()
            } header: { Text("Рекомендации") }
        }
        .grouped()
        .navigationTitle("Подготовка к ЕГЭ")
    }

    private var recommended: Question? {
        let correct = Set(attempts.filter { $0.outcome == Verdict.correct.rawValue }.map(\.questionID))
        return Seed.bank.first(where: { !correct.contains($0.id) }) ?? Seed.bank.first
    }
}

struct TrainingHub: View {
    var body: some View {
        List {
            Section {
                NavigationLink { ExamPicker() } label: {
                    Row(title: "Решить вариант ЕГЭ", subtitle: "Таймер и разбор результатов", icon: "list.number")
                }
                .groupedRow()
                NavigationLink { GeneratorScreen() } label: {
                    Row(title: "Авторская тренировка", subtitle: "Генератор задач", icon: "shuffle")
                }
                .groupedRow()
            }
            Section {
                ForEach(Subject.allCases) { subject in
                    NavigationLink { SubjectScreen(subject: subject) } label: {
                        Row(title: subject.title, icon: subject.icon, color: subject.color)
                    }.groupedRow()
                }
            } header: { Text("Задания по номерам") }
            Section {
                NavigationLink { TheoryScreen() } label: {
                    Row(title: "Теория и формулы", icon: "book.closed")
                }.groupedRow()
                NavigationLink { MistakesScreen() } label: {
                    Row(title: "Работа над ошибками", icon: "arrow.counterclockwise")
                }.groupedRow()
            }
        }
        .grouped()
        .navigationTitle("Тренировка")
    }
}
