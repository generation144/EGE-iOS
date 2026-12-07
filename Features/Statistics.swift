import SwiftUI
import SwiftData
import Charts

struct StudyStats {
    let rows: [AttemptRow]
    let days: [Date: [AttemptRow]]
    private let calendar = Calendar.current

    init(_ rows: [AttemptRow]) {
        self.rows = rows
        days = Dictionary(grouping: rows, by: { Calendar.current.startOfDay(for: $0.date) })
    }

    var correct: Int { rows.filter { $0.outcome == Verdict.correct.rawValue }.count }
    var errors: Int { rows.filter { $0.outcome == Verdict.incorrect.rawValue }.count }
    var minutes: Int { rows.reduce(0) { $0 + $1.seconds } / 60 }
    var today: Int { days[calendar.startOfDay(for: .now)]?.count ?? 0 }
    var accuracyText: String { correct + errors == 0 ? "—" : "\(100 * correct / (correct + errors))%" }

    var streak: Int {
        let start = calendar.startOfDay(for: .now)
        var day = today == 0 ? calendar.date(byAdding: .day, value: -1, to: start) : start
        var count = 0
        while let current = day, days[current] != nil {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: current)
        }
        return count
    }
}

struct ProgressScreen: View {
    @EnvironmentObject private var theme: ThemeManager
    @Query(sort: \AttemptRow.date, order: .reverse) private var rows: [AttemptRow]
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var chartRevealed = false
    @AppStorage("haptics") private var haptics = true
    private var motion = AppMotion()
    let calendar = Calendar.current

    private var stats: StudyStats { StudyStats(rows) }
    private var lastDays: [Date] {
        let today = calendar.startOfDay(for: .now)
        return (-55...0).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        List {
            Section {
                Row(title: "Решено заданий", icon: "checklist", detail: "\(Set(rows.map(\.questionID)).count)", animatesDetail: true).groupedRow()
                Row(title: "Правильные ответы", icon: "checkmark", detail: "\(stats.correct)", animatesDetail: true).groupedRow()
                Row(title: "Ошибки", icon: "xmark", detail: "\(stats.errors)", animatesDetail: true).groupedRow()
                Row(title: "Успешность", icon: "percent", detail: stats.accuracyText, animatesDetail: true).groupedRow()
                Row(title: "Время подготовки", icon: "clock", detail: "\(stats.minutes) мин", animatesDetail: true).groupedRow()
                Row(title: "Дней занятий", icon: "calendar", detail: "\(stats.days.count)", animatesDetail: true).groupedRow()
            } header: { Text("Результаты") }
            Section {
                Chart(lastDays.suffix(14), id: \.self) { day in
                    BarMark(x: .value("День", day, unit: .day),
                            y: .value("Верно", stats.days[day, default: []].filter { $0.outcome == Verdict.correct.rawValue }.count))
                    .foregroundStyle(theme.accent)
                }
                .frame(height: 130)
                .opacity(chartRevealed || !motion.enabled ? 1 : 0)
                .onAppear {
                    guard !chartRevealed else { return }
                    withAnimation(motion.change) { chartRevealed = true }
                }
                .groupedRow()
            } header: { Text("Правильные ответы за 14 дней") }

            Section {
                ScrollView(.horizontal) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(19), spacing: 5), count: 7), spacing: 5) {
                        ForEach(lastDays, id: \.self) { day in
                            let count = stats.days[day]?.count ?? 0
                            Button { selected = day } label: {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(count == 0 ? ThemeManager.elevated : theme.accent.opacity(min(1, Double(count) / 8 + 0.25)))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 4)
                                            .strokeBorder(Color.primary, lineWidth: 1.5)
                                            .opacity(selected == day ? 1 : 0)
                                    }
                                    .animation(motion.change, value: selected == day)
                                    .frame(width: 19, height: 19)
                            }
                            .buttonStyle(PressButtonStyle())
                            .accessibilityAddTraits(selected == day ? .isSelected : [])
                            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
                            .accessibilityValue("\(count) попыток")
                        }
                    }.padding(.vertical, 6)
                }.groupedRow()
                if let items = stats.days[selected] {
                    ForEach(items) { row in
                        if let attempt = row.attempt {
                            NavigationLink { SolutionScreen(question: attempt.question) } label: {
                                Row(title: attempt.question.topic, subtitle: attempt.question.subject.title,
                                    detail: attempt.input)
                            }.groupedRow()
                        }
                    }
                } else {
                    Text("Попыток за день нет").foregroundStyle(.secondary).groupedRow()
                }
            } header: { Text(selected.formatted(date: .abbreviated, time: .omitted)) }
            Section {
                ForEach(Subject.allCases) { subject in
                    let subjectStats = StudyStats(rows.filter { $0.subject == subject.rawValue })
                    Row(title: subject.title, icon: subject.icon, color: subject.color,
                        detail: subjectStats.accuracyText, animatesDetail: true).groupedRow()
                }
            } header: { Text("По предметам") }
            Section {
                let topics = Dictionary(grouping: rows.filter { $0.outcome == Verdict.incorrect.rawValue }.compactMap(\.attempt),
                                        by: { $0.question.topic })
                ForEach(topics.keys.sorted { topics[$0, default: []].count > topics[$1, default: []].count }.prefix(5), id: \.self) { topic in
                    Row(title: topic, detail: "\(topics[topic, default: []].count)").groupedRow()
                }
                NavigationLink { MistakesScreen() } label: {
                    Row(title: "История ошибок", icon: "arrow.counterclockwise")
                }.groupedRow()
            } header: { Text("Сложные темы") }
        }
        .grouped()
        .navigationTitle("Прогресс")
        .sensoryFeedback(.selection, trigger: selected) { _, _ in haptics }
    }
}

struct MistakesScreen: View {
    let subject: Subject?
    let number: Int?
    let year: Int?
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<AttemptRow> { $0.outcome == "incorrect" }, sort: \AttemptRow.date, order: .reverse)
    private var rows: [AttemptRow]
    @Query(filter: #Predicate<StoredValue> { $0.key == "reviews" }) private var values: [StoredValue]
    @State private var filter: Subject?
    @State private var filterNumber = 0
    @State private var issue: String?

    init(subject: Subject? = nil, number: Int? = nil, year: Int? = nil) {
        self.subject = subject
        self.number = number
        self.year = year
    }

    private var attempts: [Attempt] {
        rows.compactMap(\.attempt).filter {
            (subject ?? filter) == nil || $0.question.subject == (subject ?? filter)
        }.filter { year == nil || year == $0.question.year }
    }

    private var reviews: [String: ReviewState] {
        values.first?.decode([String: ReviewState].self) ?? [:]
    }

    var body: some View {
        let filtered = attempts.filter { (number ?? filterNumber) == 0 || $0.question.number == (number ?? filterNumber) }
        let unique = Dictionary(grouping: filtered, by: { $0.question.id }).values.compactMap(\.first)
        let due = unique.filter {
            let state = reviews[$0.question.id]
            return state?.mastered != true && (state?.due ?? .distantPast) <= Date()
        }.sorted { $0.date < $1.date }
        List {
            if subject == nil || number == nil {
                Section {
                    if subject == nil {
                        Picker("Предмет", selection: $filter) {
                            Text("Все").tag(nil as Subject?)
                            ForEach(Subject.allCases) { Text($0.title).tag(Optional($0)) }
                        }.groupedRow()
                        .onChange(of: filter) { _, _ in filterNumber = 0 }
                    }
                    if number == nil {
                        Picker("Номер", selection: $filterNumber) {
                            Text("Все").tag(0)
                            ForEach(Array(Set(attempts.map { $0.question.number })).sorted(), id: \.self) {
                                Text("\($0)").tag($0)
                            }
                        }.groupedRow()
                    }
                }
            }
            if !due.isEmpty {
                Section {
                    NavigationLink {
                        SessionScreen(session: Session(title: "Повторение ошибок", mode: .direct, questions: due.map(\.question)))
                    } label: {
                        Row(title: "Повторить сегодня", icon: "clock", detail: "\(due.count)")
                    }.groupedRow()
                }
            }
            Section {
                if filtered.isEmpty { Text("Ошибок пока нет").foregroundStyle(.secondary).groupedRow() }
                ForEach(filtered) { attempt in
                    let review = reviews[attempt.question.id]
                    Menu {
                        Button(review?.mastered == true ? "Вернуть в повторение" : "Отметить «Усвоено»") {
                            toggleMastered(attempt.question.id)
                        }
                    } label: {
                        Label(review?.mastered == true ? "Усвоено" : "Статус повторения", systemImage: "ellipsis.circle")
                    }.groupedRow()
                    NavigationLink {
                        SolutionScreen(question: attempt.question)
                    } label: {
                        Row(title: "№ \(attempt.question.number) · \(attempt.question.topic)",
                            subtitle: "Ответ: \(attempt.input) · \(attempt.date.formatted(date: .abbreviated, time: .omitted))")
                    }.groupedRow()
                    NavigationLink {
                        SessionScreen(session: Session(title: attempt.question.topic, mode: .direct, questions: [attempt.question]))
                    } label: {
                        Label("Решить повторно", systemImage: "arrow.counterclockwise")
                    }.groupedRow()
                }
            } header: { Text("История") }
        }
        .grouped()
        .navigationTitle("Работа над ошибками")
        .modifier(ErrorNotice(issue: $issue))
    }

    private func toggleMastered(_ id: String) {
        var next = reviews
        next[id, default: ReviewState()].mastered.toggle()
        let store = Repository(context: context)
        do { try store.transact { try store.set("reviews", next) } }
        catch { issue = error.localizedDescription }
    }
}
