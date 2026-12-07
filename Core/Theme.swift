import SwiftUI
import UIKit

@MainActor
final class ThemeManager: ObservableObject {
    @Published var pink: Bool { didSet { defaults.set(pink, forKey: "pink") } }
    @Published var dark: Bool { didSet { defaults.set(dark, forKey: "dark") } }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        pink = defaults.object(forKey: "pink") as? Bool ?? true
        dark = defaults.object(forKey: "dark") as? Bool ?? true
    }

    var accent: Color { pink ? Self.pinkColor : Self.greenColor }
    static let pinkColor = Color(hex: 0xFF2D78)
    static let greenColor = Color(hex: 0x32D583)
    static let error = Color(uiColor: .systemRed)
    static let success = Color(uiColor: .systemGreen)
    static let background = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : .systemGroupedBackground })
    static let surface = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x1C1C1E) : .white })
    static let elevated = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x242426) : .secondarySystemGroupedBackground })
    static let separator = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x38383A) : .separator })
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(rgb: hex)) }
}

extension Subject {
    var color: Color {
        switch self {
        case .russian: Color(hex: 0xE85580)
        case .mathematics: Color(hex: 0x8069ED)
        case .computerScience: Color(hex: 0x24AC83)
        }
    }
}

extension View {
    func grouped() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(ThemeManager.background)
            .listSectionSpacing(15)
    }

    func groupedRow() -> some View {
        listRowBackground(ThemeManager.surface)
            .listRowSeparatorTint(ThemeManager.separator)
    }
}

struct Row: View {
    var title: String
    var subtitle: String? = nil
    var icon: String? = nil
    var color: Color? = nil
    var detail: String? = nil
    var animatesDetail = false
    private var motion = AppMotion()
    @EnvironmentObject private var theme: ThemeManager

    init(title: String, subtitle: String? = nil, icon: String? = nil,
         color: Color? = nil, detail: String? = nil, animatesDetail: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.color = color
        self.detail = detail
        self.animatesDetail = animatesDetail
    }

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color ?? theme.accent)
                    .frame(width: 33, height: 33)
                    .background((color ?? theme.accent).opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(.primary)
                if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            if let detail {
                Text(detail)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(animatesDetail && motion.enabled ? .numericText() : .identity)
                    .animation(animatesDetail ? motion.change : nil, value: detail)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct ErrorNotice: ViewModifier {
    @Binding var issue: String?
    func body(content: Content) -> some View {
        content.alert("Не удалось выполнить действие", isPresented: Binding(
            get: { issue != nil }, set: { if !$0 { issue = nil } }
        )) {
            Button("Закрыть", role: .cancel) { issue = nil }
        } message: { Text(issue ?? "") }
    }
}
