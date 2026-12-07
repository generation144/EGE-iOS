import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UserNotifications

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsScreen: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.modelContext) private var context
    @AppStorage("goal") private var goal = 10
    @AppStorage("haptics") private var haptics = true
    @AppStorage("animations") private var animations = true
    @AppStorage("reminders") private var reminders = false
    @AppStorage("reminderHour") private var reminderHour = 19
    @AppStorage("reminderMinute") private var reminderMinute = 0
    @State private var importKind: ImportKind?
    @State private var issue: String?
    @State private var reset = false
    @State private var export = false
    @State private var restore = false
    @State private var document: BackupDocument?
    @State private var backedUp = false
    private var motion = AppMotion()

    enum ImportKind: String, Identifiable {
        case bank, exam
        var id: String { rawValue }
    }

    var body: some View {
        List {
            Section {
                Button { changeAccent(pink: true) } label: {
                    Row(title: "Розовый", icon: theme.pink ? "checkmark.circle.fill" : "circle.fill", color: ThemeManager.pinkColor)
                }.groupedRow().accessibilityAddTraits(theme.pink ? .isSelected : [])
                Button { changeAccent(pink: false) } label: {
                    Row(title: "Зелёный", icon: !theme.pink ? "checkmark.circle.fill" : "circle.fill", color: ThemeManager.greenColor)
                }.groupedRow().accessibilityAddTraits(!theme.pink ? .isSelected : [])
                Picker("Режим", selection: $theme.dark) {
                    Text("Тёмный").tag(true)
                    Text("Системный").tag(false)
                }.groupedRow()
            } header: { Text("Оформление") }
            Section {
                Stepper("Ежедневная цель: \(goal)", value: $goal, in: 1...100).groupedRow()
                Toggle("Напоминания", isOn: Binding(get: { reminders }, set: { value in
                    reminders = value
                    updateNotifications()
                })).groupedRow()
                if reminders {
                    DatePicker("Время", selection: reminderTime, displayedComponents: .hourAndMinute).groupedRow()
                }
                Toggle("Тактильная отдача", isOn: $haptics).groupedRow()
                Toggle("Анимации интерфейса", isOn: $animations).groupedRow()
            } header: { Text("Тренировки") }
            Section {
                Button { importKind = .bank } label: { Row(title: "Импорт заданий", icon: "square.and.arrow.down") }.groupedRow()
                Button { importKind = .exam } label: { Row(title: "Импорт вариантов", icon: "doc.badge.plus") }.groupedRow()
                Button { backup() } label: { Row(title: "Экспорт прогресса", icon: "square.and.arrow.up") }.groupedRow()
                Button { restore = true } label: { Row(title: "Восстановить прогресс", icon: "clock.arrow.circlepath") }.groupedRow()
                Button(role: .destructive) { reset = true } label: {
                    Label("Сброс статистики", systemImage: "trash").foregroundStyle(ThemeManager.error)
                }.groupedRow()
            } header: { Text("Данные") } footer: {
                Text("Файл экспорта служит резервной копией попыток, повторений и текущего занятия.")
            }
            Section {
                Row(title: "Версия приложения", detail: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).groupedRow()
                Row(title: "Версия авторского банка", detail: Seed.version).groupedRow()
                NavigationLink { SourcesScreen() } label: { Row(title: "Источники материалов", icon: "link") }.groupedRow()
            } header: { Text("О приложении") }
        }
        .grouped()
        .navigationTitle("Настройки")
        .sensoryFeedback(.selection, trigger: theme.pink) { _, _ in haptics }
        .sheet(item: $importKind) { ImportScreen(asExam: $0 == .exam) }
        .fileExporter(isPresented: $export, document: document, contentType: .json, defaultFilename: "ege-progress") {
            if case .failure(let error) = $0 { issue = error.localizedDescription }
        }
        .fileImporter(isPresented: $restore, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let backup = try JSONDecoder().decode(ProgressBackup.self, from: data)
                try Repository(context: context).restore(backup)
                backedUp = true
            } catch { issue = error.localizedDescription }
        }
        .alert("Прогресс восстановлен", isPresented: $backedUp) { Button("Готово", role: .cancel) {} }
        .confirmationDialog("Удалить все попытки и текущую тренировку?", isPresented: $reset, titleVisibility: .visible) {
            Button("Сбросить", role: .destructive) {
                do { try Repository(context: context).resetProgress() }
                catch { issue = error.localizedDescription }
            }
            Button("Отмена", role: .cancel) {}
        }
        .modifier(ErrorNotice(issue: $issue))
    }

    private func changeAccent(pink: Bool) {
        guard theme.pink != pink else { return }
        withAnimation(motion.change) { theme.pink = pink }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: reminderHour, minute: reminderMinute, second: 0, of: .now) ?? .now
        } set: { date in
            let time = Calendar.current.dateComponents([.hour, .minute], from: date)
            reminderHour = time.hour ?? 19
            reminderMinute = time.minute ?? 0
            updateNotifications()
        }
    }

    private func updateNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily-training"])
        guard reminders else { return }
        let time = DateComponents(hour: reminderHour, minute: reminderMinute)
        Task {
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    reminders = false
                    issue = "Уведомления отключены в настройках iOS."
                    return
                }
                guard reminders, reminderHour == time.hour, reminderMinute == time.minute else { return }
                let message = UNMutableNotificationContent()
                message.title = "Подготовка к ЕГЭ"
                message.body = "Пора вернуться к ежедневной тренировке."
                message.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
                try await center.add(UNNotificationRequest(identifier: "daily-training", content: message, trigger: trigger))
            } catch {
                reminders = false
                issue = error.localizedDescription
            }
        }
    }

    private func backup() {
        do {
            let backup = try Repository(context: context).backup()
            document = BackupDocument(data: try JSONEncoder().encode(backup))
            export = true
        } catch { issue = error.localizedDescription }
    }
}

struct SourcesScreen: View {
    var body: some View {
        List {
            Section {
                Text("Встроенные задания составлены для авторской тренировки. Импортированные материалы сохраняют источник и статус проверки ключа.").groupedRow()
            }
            Section {
                source("Открытый банк ФИПИ", "https://ege.fipi.ru/bank/")
                source("Страница открытого банка", "https://fipi.ru/ege/otkrytyy-bank-zadaniy-ege")
                source("Демоверсии и спецификации", "https://fipi.ru/ege/demoversii-specifikacii-kodifikatory")
            } header: { Text("ФИПИ") }
        }
        .grouped()
        .navigationTitle("Источники")
    }

    @ViewBuilder private func source(_ title: String, _ address: String) -> some View {
        if let url = URL(string: address) { Link(title, destination: url).groupedRow() }
    }
}
