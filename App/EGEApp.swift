import SwiftUI
import SwiftData

@main
struct EGEApp: App {
    @StateObject private var theme = ThemeManager()
    private let storage: Result<ModelContainer, Error>

    init() {
        storage = Result {
            try ModelContainer(for: Schema(versionedSchema: AppSchema.self), migrationPlan: AppMigrations.self)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch storage {
                case .success(let container):
                    RootView().modelContainer(container)
                case .failure(let error):
                    ContentUnavailableView("Хранилище недоступно", systemImage: "externaldrive.badge.exclamationmark",
                                           description: Text(error.localizedDescription))
                }
            }
            .environmentObject(theme)
            .preferredColorScheme(theme.dark ? .dark : nil)
            .tint(theme.accent)
        }
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @State private var issue: String?
    var body: some View {
        TabView {
            NavigationStack { HomeView() }
                .tabItem { Label("Главная", systemImage: "house.fill") }
            NavigationStack { TrainingHub() }
                .tabItem { Label("Тренировка", systemImage: "square.stack.fill") }
            NavigationStack { ProgressScreen() }
                .tabItem { Label("Прогресс", systemImage: "chart.bar.xaxis") }
            NavigationStack { SettingsScreen() }
                .tabItem { Label("Настройки", systemImage: "gearshape.fill") }
        }
        .task {
            do { try Repository(context: context).seed() }
            catch { issue = error.localizedDescription }
        }
        .modifier(ErrorNotice(issue: $issue))
    }
}
