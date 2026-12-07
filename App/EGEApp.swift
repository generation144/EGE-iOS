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
    @State private var selected = Tab.home
    private var motion = AppMotion()

    private enum Tab: Hashable { case home, training, progress, settings }

    private var selection: Binding<Tab> {
        Binding(get: { selected }, set: { tab in
            withAnimation(motion.change) { selected = tab }
        })
    }

    var body: some View {
        TabView(selection: selection) {
            NavigationStack { HomeView() }
                .tabItem { Label("Главная", systemImage: "house.fill") }
                .tag(Tab.home)
            NavigationStack { TrainingHub() }
                .tabItem { Label("Тренировка", systemImage: "square.stack.fill") }
                .tag(Tab.training)
            NavigationStack { ProgressScreen() }
                .tabItem { Label("Прогресс", systemImage: "chart.bar.xaxis") }
                .tag(Tab.progress)
            NavigationStack { SettingsScreen() }
                .tabItem { Label("Настройки", systemImage: "gearshape.fill") }
                .tag(Tab.settings)
        }
        .task {
            do { try Repository(context: context).seed() }
            catch { issue = error.localizedDescription }
        }
        .modifier(ErrorNotice(issue: $issue))
    }
}
