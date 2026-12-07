import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var theme: ThemeManager
    @AppStorage("goal") private var goal = 10
    @AppStorage("haptics") private var haptics = true
    private var motion = AppMotion()

    @Query(sort: \AttemptRow.date, order: .reverse) private var attempts: [AttemptRow]
    @Query(filter: #Predicate<StoredValue> { $0.key == "session" || $0.key == "exam" }) private var sessions: [StoredValue]
    @Query private var bank: [BankRow]

    @State private var quickSession: Session?
    @State private var showImport = false

    private var stats: StudyStats { StudyStats(attempts) }

    private var activeSessions: [Session] {
        sessions.compactMap { $0.decode(Session.self) }.filter { $0.finished == nil }
    }

    private var goalReached: Bool { stats.today >= goal }

    private var heroStatusText: String {
        if goalReached {
            return "Дневная цель выполнена"
        } else if stats.today > 0 {
            return "Осталось \(max(0, goal - stats.today)) до цели"
        } else if stats.streak > 0 {
            return "Серия \(stats.streak) дн. · пора заниматься"
        } else {
            return "Готов к тренировке"
        }
    }

    private var heroStatusColor: Color {
        if goalReached || stats.streak > 0 {
            return ThemeManager.success
        }
        return theme.accent
    }

    private var heroStatusIcon: String {
        if goalReached { return "checkmark.circle.fill" }
        if stats.today > 0 { return "bolt.circle.fill" }
        return stats.streak > 0 ? "flame.circle.fill" : "checkmark.circle.fill"
    }

    private var heroCaption: String {
        if let latest = attempts.first?.date {
            return "Последнее решение: \(latest.formatted(date: .abbreviated, time: .omitted)) · точность \(stats.accuracyText)"
        }
        return "Банк: \(max(bank.count, Seed.bank.count)) заданий · офлайн-режим"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                TelegramHeroHeader(
                    monogram: "Е",
                    avatarColor: ThemeManager.coralColor,
                    value: "\(stats.today) / \(goal)",
                    statusText: heroStatusText,
                    statusIcon: heroStatusIcon,
                    statusColor: heroStatusColor,
                    caption: heroCaption,
                    captionIcon: "calendar",
                    progress: Double(min(stats.today, goal)) / Double(max(1, goal))
                )
                .smoothAppear(delay: 0.02)

                VStack(spacing: 8) {
                    TelegramSectionHeader("Быстрый старт")
                    HStack(spacing: 10) {
                        Button {
                            startQuickPractice(count: 5)
                        } label: {
                            TelegramActionTile(title: "+ 5 задач", icon: "plus.circle.fill")
                        }
                        .buttonStyle(PressButtonStyle(appearance: .tile))

                        NavigationLink {
                            ExamPicker()
                        } label: {
                            TelegramActionTile(title: "Вариант", icon: "play.circle.fill")
                        }
                        .buttonStyle(PressButtonStyle(appearance: .tile))

                        NavigationLink {
                            GeneratorScreen()
                        } label: {
                            TelegramActionTile(title: "Генератор", icon: "square.and.pencil")
                        }
                        .buttonStyle(PressButtonStyle(appearance: .tile))
                    }
                }
                .smoothAppear(delay: 0.06)

                TelegramCard {
                    ForEach(activeSessions) { session in
                        NavigationLink {
                            SessionScreen(session: session)
                        } label: {
                            Row(
                                title: session.mode == .exam ? "Продолжить вариант" : "Продолжить тренировку",
                                subtitle: session.title,
                                icon: "play.fill",
                                color: ThemeManager.success,
                                showsChevron: true
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(PressButtonStyle())
                        TelegramDivider()
                    }

                    NavigationLink {
                        MistakesScreen()
                    } label: {
                        Row(
                            title: "Работа над ошибками",
                            icon: "arrow.counterclockwise",
                            color: ThemeManager.mutedBadge,
                            detail: stats.errors > 0 ? "\(stats.errors)" : nil,
                            animatesDetail: true,
                            showsChevron: true
                        )
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(PressButtonStyle())

                    if let question = recommended {
                        TelegramDivider()
                        NavigationLink {
                            SessionScreen(session: Session(title: question.topic, mode: .direct, questions: [question]))
                        } label: {
                            Row(
                                title: "Решить: \(question.topic)",
                                subtitle: "\(question.subject.shortTitle) · задание № \(question.number)",
                                icon: "sparkles",
                                isAction: true,
                                showsChevron: false
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(PressButtonStyle())
                    }
                }
                .smoothAppear(delay: 0.10)

                VStack(spacing: 8) {
                    TelegramSectionHeader("Предметы")
                    TelegramCard {
                        ForEach(Array(Subject.allCases.enumerated()), id: \.element.id) { index, subject in
                            let subjectBank = bank.filter { $0.subject == subject.rawValue }
                            let total = subjectBank.count
                            let bankIDs = Set(subjectBank.map(\.id))
                            let correct = Set(
                                attempts
                                    .filter { bankIDs.contains($0.questionID) && $0.outcome == Verdict.correct.rawValue }
                                    .map(\.questionID)
                            ).count

                            NavigationLink {
                                SubjectScreen(subject: subject)
                            } label: {
                                Row(
                                    title: subject.title,
                                    subtitle: "\(correct) из \(total) решено",
                                    badgeText: subject.monogram,
                                    color: subject.color,
                                    detail: total == 0 ? nil : "\(min(100, correct * 100 / total))%",
                                    animatesDetail: true,
                                    boldTitle: true,
                                    showsChevron: true
                                )
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(PressButtonStyle())

                            if index + 1 < Subject.allCases.count {
                                TelegramDivider()
                            }
                        }
                    }
                }
                .smoothAppear(delay: 0.14)

                VStack(spacing: 8) {
                    TelegramSectionHeader("История решений")
                    TelegramCard {
                        let recent = Array(attempts.prefix(6))
                        if recent.isEmpty {
                            Row(
                                title: "Пока нет решённых заданий",
                                subtitle: "Нажмите «+ 5 задач» выше, чтобы начать тренировку",
                                icon: "clock",
                                color: ThemeManager.mutedBadge
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        } else {
                            ForEach(Array(recent.enumerated()), id: \.element.id) { index, row in
                                if let attempt = row.attempt {
                                    NavigationLink {
                                        SolutionScreen(question: attempt.question)
                                    } label: {
                                        historyRow(for: attempt)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                    }
                                    .buttonStyle(PressButtonStyle())
                                } else {
                                    Row(
                                        title: "Задание № \(row.number)",
                                        subtitle: row.outcome == Verdict.correct.rawValue ? "Верный ответ" : "Попытка сохранена",
                                        icon: row.outcome == Verdict.correct.rawValue ? "checkmark" : "minus",
                                        color: row.outcome == Verdict.correct.rawValue ? ThemeManager.success : ThemeManager.warning,
                                        detail: row.date.formatted(.dateTime.day().month(.abbreviated).hour().minute()),
                                        boldTitle: true
                                    )
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                }

                                if index + 1 < recent.count {
                                    TelegramDivider()
                                }
                            }
                        }
                    }
                }
                .smoothAppear(delay: 0.18)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(ThemeManager.background)
        .navigationTitle("Подготовка к ЕГЭ")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        startQuickPractice(count: 10)
                    } label: {
                        Label("Быстрая тренировка (10 задач)", systemImage: "bolt.fill")
                    }
                    Button {
                        withAnimation(motion.change) { goal = min(100, goal + 5) }
                    } label: {
                        Label("Увеличить цель (+5)", systemImage: "plus.circle")
                    }
                    if goal > 5 {
                        Button {
                            withAnimation(motion.change) { goal = max(5, goal - 5) }
                        } label: {
                            Label("Уменьшить цель (−5)", systemImage: "minus.circle")
                        }
                    }
                    Divider()
                    Button {
                        showImport = true
                    } label: {
                        Label("Импорт заданий", systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                }
                .accessibilityLabel("Дополнительные действия")
            }
        }
        .navigationDestination(item: $quickSession) { SessionScreen(session: $0) }
        .sheet(isPresented: $showImport) { ImportScreen(asExam: false) }
        .sensoryFeedback(.selection, trigger: quickSession?.id) { _, next in haptics && next != nil }
    }

    private func historyRow(for attempt: Attempt) -> some View {
        let icon: String
        let badgeColor: Color
        let statusLabel: String
        switch attempt.verdict {
        case .correct:
            icon = "checkmark"
            badgeColor = ThemeManager.success
            statusLabel = "Верно · \(attempt.input)"
        case .incorrect:
            icon = "xmark"
            badgeColor = ThemeManager.error
            statusLabel = "Ошибка · \(attempt.input)"
        case .selfCheck:
            icon = "plus"
            badgeColor = ThemeManager.warning
            statusLabel = "Самопроверка"
        case .invalid:
            icon = "exclamationmark"
            badgeColor = ThemeManager.warning
            statusLabel = "Формат ответа"
        }

        return Row(
            title: "№ \(attempt.question.number) · \(attempt.question.topic)",
            subtitle: "\(attempt.question.subject.shortTitle) · \(statusLabel)",
            icon: icon,
            color: badgeColor,
            detail: attempt.date.formatted(.dateTime.day().month(.abbreviated).hour().minute()),
            boldTitle: true
        )
    }

    private func startQuickPractice(count: Int) {
        let solvedIDs = Set(attempts.filter { $0.outcome == Verdict.correct.rawValue }.map(\.questionID))
        let allQuestions = bank.compactMap(\.question).filter(\.canGrade)
        let pool = allQuestions.isEmpty ? Seed.bank.filter(\.canGrade) : allQuestions
        let unsolved = pool.filter { !solvedIDs.contains($0.id) }.shuffled()
        let fallback = pool.shuffled()
        let chosen = Array((unsolved + fallback).prefix(count))
        guard !chosen.isEmpty else { return }
        quickSession = Session(title: "Быстрая тренировка", mode: .direct, questions: chosen)
    }

    private var recommended: Question? {
        let correct = Set(attempts.filter { $0.outcome == Verdict.correct.rawValue }.map(\.questionID))
        return Seed.bank.first(where: { !correct.contains($0.id) }) ?? Seed.bank.first
    }
}

struct TrainingHub: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    TelegramSectionHeader("Режимы подготовки")
                    HStack(spacing: 10) {
                        NavigationLink {
                            ExamPicker()
                        } label: {
                            TelegramActionTile(title: "Вариант", icon: "doc.text.fill")
                        }
                        .buttonStyle(PressButtonStyle(appearance: .tile))

                        NavigationLink {
                            GeneratorScreen()
                        } label: {
                            TelegramActionTile(title: "Генератор", icon: "shuffle")
                        }
                        .buttonStyle(PressButtonStyle(appearance: .tile))

                        NavigationLink {
                            TheoryScreen()
                        } label: {
                            TelegramActionTile(title: "Теория", icon: "book.closed.fill")
                        }
                        .buttonStyle(PressButtonStyle(appearance: .tile))
                    }
                }
                .smoothAppear(delay: 0.02)

                VStack(spacing: 8) {
                    TelegramSectionHeader("Задания по предметам")
                    TelegramCard {
                        ForEach(Array(Subject.allCases.enumerated()), id: \.element.id) { index, subject in
                            NavigationLink {
                                SubjectScreen(subject: subject)
                            } label: {
                                Row(
                                    title: subject.title,
                                    subtitle: "Темы, номера и карточки",
                                    badgeText: subject.monogram,
                                    color: subject.color,
                                    boldTitle: true,
                                    showsChevron: true
                                )
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                            }
                            .buttonStyle(PressButtonStyle())

                            if index + 1 < Subject.allCases.count {
                                TelegramDivider()
                            }
                        }
                    }
                }
                .smoothAppear(delay: 0.07)

                VStack(spacing: 8) {
                    TelegramSectionHeader("Практика и справочник")
                    TelegramCard {
                        NavigationLink {
                            ExamPicker()
                        } label: {
                            Row(
                                title: "Решить вариант ЕГЭ",
                                subtitle: "Таймер, черновик и разбор баллов",
                                icon: "list.number",
                                color: ThemeManager.telegramBlue,
                                showsChevron: true
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(PressButtonStyle())

                        TelegramDivider()

                        NavigationLink {
                            GeneratorScreen()
                        } label: {
                            Row(
                                title: "Авторская тренировка",
                                subtitle: "Параметрический генератор задач",
                                icon: "wand.and.stars",
                                color: ThemeManager.warning,
                                showsChevron: true
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(PressButtonStyle())

                        TelegramDivider()

                        NavigationLink {
                            TheoryScreen()
                        } label: {
                            Row(
                                title: "Теория и формулы",
                                subtitle: "Шпаргалки и флеш-карточки",
                                icon: "book.closed.fill",
                                color: ThemeManager.skyColor,
                                showsChevron: true
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(PressButtonStyle())

                        TelegramDivider()

                        NavigationLink {
                            MistakesScreen()
                        } label: {
                            Row(
                                title: "Работа над ошибками",
                                subtitle: "Интервальное повторение сложных тем",
                                icon: "arrow.counterclockwise",
                                color: ThemeManager.coralColor,
                                showsChevron: true
                            )
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(PressButtonStyle())
                    }
                }
                .smoothAppear(delay: 0.12)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(ThemeManager.background)
        .navigationTitle("Тренировка")
        .navigationBarTitleDisplayMode(.inline)
    }
}
