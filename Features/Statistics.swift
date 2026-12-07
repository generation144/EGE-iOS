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
        let uniqueSolved = Set(rows.filter { $0.outcome == Verdict.correct.rawValue }.map(\.questionID)).count

        List {
            Section {
                TelegramHeroHeader(
                    icon: "chart.bar.fill",
                    avatarColor: theme.accent,
                    value: "\(uniqueSolved)",
                    statusText: stats.correct + stats.errors == 0 ? "Начните первую тренировку" : "Успешность \(stats.accuracyText)",
                    statusIcon: "checkmark.circle.fill",
                    statusColor: ThemeManager.success,
                    caption: "Серия \(stats.streak) дн. · \(stats.minutes) мин в фокусе",
                    captionIcon: "flame.fill"
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            Section {
                Row(title: "Уникальных заданий", icon: "checklist", color: ThemeManager.telegramBlue, detail: "\(Set(rows.map(\.questionID)).count)", animatesDetail: true).groupedRow()
                Row(title: "Верные ответы", icon: "checkmark", color: ThemeManager.success, detail: "\(stats.correct)", animatesDetail: true).groupedRow()
                Row(title: "Ошибки", icon: "xmark", color: ThemeManager.error, detail: "\(stats.errors)", animatesDetail: true).groupedRow()
                Row(title: "Время подготовки", icon: "clock.fill", color: ThemeManager.warning, detail: "\(stats.minutes) мин", animatesDetail: true).groupedRow()
                Row(title: "Активных дней", icon: "calendar", color: ThemeManager.skyColor, detail: "\(stats.days.count)", animatesDetail: true).groupedRow()
            } header: { Text("Общая статистика") }

            Section {
                Chart(lastDays.suffix(14), id: \.self) { day in
                    let dayCorrect = stats.days[day, default: []].filter { $0.outcome == Verdict.correct.rawValue }.count
                    BarMark(
                        x: .value("День", day, unit: .day),
                        y: .value("Верно", chartRevealed || !motion.enabled ? dayCorrect : 0)
                    )
                    .foregroundStyle(theme.accent.gradient)
                    .cornerRadius(4)
                }
                .frame(height: 140)
                .padding(.vertical, 6)
                .onAppear {
                    guard !chartRevealed else { return }
                    withAnimation(motion.reveal) { chartRevealed = true }
                }
                .groupedRow()
            } header: { Text("Динамика за 14 дней") }

            Section {
                ScrollView(.horizontal) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(20), spacing: 5), count: 7), spacing: 5) {
                        ForEach(lastDays, id: \.self) { day in
                            let count = stats.days[day]?.count ?? 0
                            let isSelected = selected == day
                            Button {
                                withAnimation(motion.change) { selected = day }
                            } label: {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(count == 0 ? ThemeManager.elevated : theme.accent.opacity(min(1, Double(count) / 8 + 0.28)))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .strokeBorder(Color.primary, lineWidth: 1.6)
                                            .opacity(isSelected ? 1 : 0)
                                    }
                                    .scaleEffect(isSelected && motion.enabled ? 1.06 : 1)
                                    .animation(motion.change, value: isSelected)
                                    .frame(width: 20, height: 20)
                            }
                            .buttonStyle(PressButtonStyle())
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
                            .accessibilityValue("\(count) попыток")
                        }
                    }
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.hidden)
                .groupedRow()

                if let items = stats.days[selected], !items.isEmpty {
                    ForEach(items) { row in
                        if let attempt = row.attempt {
                            NavigationLink { SolutionScreen(question: attempt.question) } label: {
                                let ok = attempt.verdict == .correct
                                Row(
                                    title: "№ \(attempt.question.number) · \(attempt.question.topic)",
                                    subtitle: "\(attempt.question.subject.shortTitle) · ответ: \(attempt.input)",
                                    icon: ok ? "checkmark" : (attempt.verdict == .incorrect ? "xmark" : "questionmark"),
                                    color: ok ? ThemeManager.success : (attempt.verdict == .incorrect ? ThemeManager.error : ThemeManager.warning),
                                    detail: attempt.date.formatted(date: .omitted, time: .shortened),
                                    boldTitle: true
                                )
                            }
                            .groupedRow()
                        }
                    }
                } else {
                    Row(title: "Попыток за выбранный день нет", icon: "moon.zzz.fill", color: ThemeManager.mutedBadge)
                        .groupedRow()
                }
            } header: { Text("Активность · \(selected.formatted(date: .abbreviated, time: .omitted))") }

            Section {
                ForEach(Subject.allCases) { subject in
                    let subjectStats = StudyStats(rows.filter { $0.subject == subject.rawValue })
                    Row(
                        title: subject.title,
                        badgeText: subject.monogram,
                        color: subject.color,
                        detail: subjectStats.accuracyText,
                        animatesDetail: true,
                        boldTitle: true
                    )
                    .groupedRow()
                }
            } header: { Text("Точность по предметам") }

            Section {
                let topics = Dictionary(grouping: rows.filter { $0.outcome == Verdict.incorrect.rawValue }.compactMap(\.attempt),
                                        by: { $0.question.topic })
                let ranked = topics.keys.sorted { topics[$0, default: []].count > topics[$1, default: []].count }.prefix(5)
                ForEach(Array(ranked), id: \.self) { topic in
                    Row(
                        title: topic,
                        icon: "exclamationmark",
                        color: ThemeManager.coralColor,
                        detail: "\(topics[topic, default: []].count)"
                    )
                    .groupedRow()
                }
                NavigationLink { MistakesScreen() } label: {
                    Row(title: "Открыть работу над ошибками", icon: "arrow.counterclockwise", isAction: true)
                }
                .groupedRow()
            } header: { Text("Сложные темы") }
        }
        .grouped()
        .navigationTitle("Прогресс")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selected) { _, _ in haptics }
    }
}

struct MistakesScreen: View {
    let subject: Subject?
    let number: Int?
    let year: Int?
    @Environment(\.modelContext) private var context
    @AppStorage("haptics") private var haptics = true
    @Query(filter: #Predicate<AttemptRow> { $0.outcome == "incorrect" }, sort: \AttemptRow.date, order: .reverse)
    private var rows: [AttemptRow]
    @Query(filter: #Predicate<StoredValue> { $0.key == "reviews" }) private var values: [StoredValue]
    @State private var filter: Subject?
    @State private var filterNumber = 0
    @State private var replayQuestion: Question?
    @State private var issue: String?
    private var motion = AppMotion()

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
                        Picker("Предмет", selection: Binding(get: { filter }, set: { next in
                            withAnimation(motion.change) {
                                filter = next
                                filterNumber = 0
                            }
                        })) {
                            Text("Все предметы").tag(nil as Subject?)
                            ForEach(Subject.allCases) { Text($0.title).tag(Optional($0)) }
                        }
                        .groupedRow()
                    }
                    if number == nil {
                        Picker("Номер", selection: Binding(get: { filterNumber }, set: { next in
                            withAnimation(motion.change) { filterNumber = next }
                        })) {
                            Text("Все номера").tag(0)
                            ForEach(Array(Set(attempts.map { $0.question.number })).sorted(), id: \.self) {
                                Text("№ \($0)").tag($0)
                            }
                        }
                        .groupedRow()
                    }
                } header: { Text("Фильтр") }
            }

            if !due.isEmpty || !unique.isEmpty {
                Section {
                    if !due.isEmpty {
                        NavigationLink {
                            SessionScreen(session: Session(title: "Повторение ошибок", mode: .direct, questions: due.map(\.question)))
                        } label: {
                            Row(
                                title: "Повторить по расписанию",
                                subtitle: "Интервальное повторение на сегодня",
                                icon: "clock.fill",
                                color: ThemeManager.success,
                                detail: "\(due.count)",
                                animatesDetail: true,
                                boldTitle: true
                            )
                        }
                        .groupedRow()
                    }
                    if !unique.isEmpty {
                        NavigationLink {
                            SessionScreen(session: Session(title: "Работа над ошибками", mode: .direct, questions: unique.map(\.question)))
                        } label: {
                            Row(title: "Прорешать все ошибки (\(unique.count))", icon: "play.circle.fill", isAction: true)
                        }
                        .groupedRow()
                    }
                }
            }

            Section {
                if filtered.isEmpty {
                    Row(
                        title: "Ошибок пока нет",
                        subtitle: "Все решённые задания в этой категории выполнены верно",
                        icon: "checkmark",
                        color: ThemeManager.success
                    )
                    .groupedRow()
                }
                ForEach(filtered) { attempt in
                    let mastered = reviews[attempt.question.id]?.mastered == true
                    NavigationLink {
                        SolutionScreen(question: attempt.question)
                    } label: {
                        Row(
                            title: "№ \(attempt.question.number) · \(attempt.question.topic)",
                            subtitle: "Ответ: \(attempt.input) · \(mastered ? "Усвоено" : "К повторению")",
                            icon: mastered ? "checkmark" : "xmark",
                            color: mastered ? ThemeManager.success : ThemeManager.error,
                            detail: attempt.date.formatted(date: .abbreviated, time: .omitted),
                            boldTitle: true
                        )
                    }
                    .swipeActions(edge: .trailing) {
                        Button(mastered ? "Вернуть" : "Усвоено", systemImage: mastered ? "arrow.uturn.backward" : "checkmark.circle.fill") {
                            toggleMastered(attempt.question.id)
                        }
                        .tint(mastered ? ThemeManager.warning : ThemeManager.success)
                    }
                    .swipeActions(edge: .leading) {
                        Button("Решить", systemImage: "play.fill") {
                            replayQuestion = attempt.question
                        }
                        .tint(ThemeManager.telegramBlue)
                    }
                    .contextMenu {
                        Button {
                            replayQuestion = attempt.question
                        } label: {
                            Label("Решить повторно", systemImage: "arrow.counterclockwise")
                        }
                        Button {
                            toggleMastered(attempt.question.id)
                        } label: {
                            Label(mastered ? "Вернуть в повторение" : "Отметить «Усвоено»",
                                  systemImage: mastered ? "arrow.uturn.backward" : "checkmark.circle")
                        }
                    }
                    .groupedRow()
                }
            } header: { Text("История ошибок") } footer: {
                if !filtered.isEmpty {
                    Text("Смахните строку влево, чтобы отметить задание усвоенным, или вправо — чтобы решить повторно.")
                }
            }
        }
        .grouped()
        .navigationTitle("Работа над ошибками")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: filter) { _, _ in haptics }
        .sensoryFeedback(.selection, trigger: filterNumber) { _, _ in haptics }
        .navigationDestination(item: $replayQuestion) { question in
            SessionScreen(session: Session(title: question.topic, mode: .direct, questions: [question]))
        }
        .modifier(ErrorNotice(issue: $issue))
    }

    private func toggleMastered(_ id: String) {
        var next = reviews
        next[id, default: ReviewState()].mastered.toggle()
        let store = Repository(context: context)
        do {
            try withAnimation(motion.change) {
                try store.transact { try store.set("reviews", next) }
            }
        } catch { issue = error.localizedDescription }
    }
}
