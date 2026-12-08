import SwiftUI
import UIKit

@MainActor
final class ThemeManager: ObservableObject {
    enum AccentPreset: String, CaseIterable, Identifiable {
        case telegram
        case sky
        case green
        case coral
        case pink

        var id: String { rawValue }

        var title: String {
            switch self {
            case .telegram: "Telegram Синий"
            case .sky: "Небесный"
            case .green: "Изумрудный"
            case .coral: "Коралловый"
            case .pink: "Розовый"
            }
        }

        var color: Color {
            switch self {
            case .telegram: ThemeManager.telegramBlue
            case .sky: ThemeManager.skyColor
            case .green: ThemeManager.greenColor
            case .coral: ThemeManager.coralColor
            case .pink: ThemeManager.pinkColor
            }
        }
    }

    @Published var preset: AccentPreset {
        didSet { defaults.set(preset.rawValue, forKey: "accentPreset") }
    }
    @Published var dark: Bool {
        didSet { defaults.set(dark, forKey: "dark") }
    }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let saved = defaults.string(forKey: "accentPreset"),
           let resolved = AccentPreset(rawValue: saved) {
            preset = resolved
        } else {
            preset = .telegram
        }
        dark = defaults.object(forKey: "dark") as? Bool ?? true
    }

    var accent: Color { preset.color }

    static let telegramBlue = Color(hex: 0x0A84FF)
    static let skyColor = Color(hex: 0x2AABEE)
    static let greenColor = Color(hex: 0x30D158)
    static let coralColor = Color(hex: 0xFF5454)
    static let pinkColor = Color(hex: 0xFF2D78)
    static let warning = Color(hex: 0xFF9F0A)
    static let error = Color(hex: 0xFF453A)
    static let success = Color(hex: 0x30D158)
    static let mutedBadge = Color(hex: 0x8E8E93)

    static let background = Color(uiColor: UIColor {
        $0.userInterfaceStyle == .dark ? .black : UIColor(rgb: 0xEFEFF4)
    })
    static let surface = Color(uiColor: UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x1C1C1E) : .white
    })
    static let elevated = Color(uiColor: UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x2C2C2E) : UIColor(rgb: 0xE5E5EA)
    })
    static let separator = Color(uiColor: UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x2C2C2E) : UIColor(rgb: 0xC6C6C8)
    })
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
        case .russian: ThemeManager.coralColor
        case .mathematics: ThemeManager.telegramBlue
        case .computerScience: ThemeManager.greenColor
        }
    }

    var monogram: String {
        switch self {
        case .russian: "Р"
        case .mathematics: "М"
        case .computerScience: "И"
        }
    }

    var shortTitle: String {
        switch self {
        case .russian: "Русский"
        case .mathematics: "Математика"
        case .computerScience: "Информатика"
        }
    }
}

extension View {
    func grouped() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(ThemeManager.background)
            .listSectionSpacing(16)
    }

    func groupedRow() -> some View {
        listRowBackground(ThemeManager.surface)
            .listRowSeparatorTint(ThemeManager.separator)
    }
}

struct TelegramProgressBar: View {
    var value: Double
    var tint: Color? = nil
    var height: CGFloat = 6
    @EnvironmentObject private var theme: ThemeManager
    private var motion = AppMotion()

    init(value: Double, tint: Color? = nil, height: CGFloat = 6) {
        self.value = value
        self.tint = tint
        self.height = height
    }

    private var clamped: Double { min(1, max(0, value)) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(ThemeManager.elevated)
                Capsule(style: .continuous)
                    .fill(tint ?? theme.accent)
                    .frame(width: max(clamped > 0 ? height : 0, proxy.size.width * clamped))
                    .animation(motion.change, value: clamped)
            }
        }
        .frame(height: height)
    }
}

struct TelegramHeroHeader: View {
    var monogram: String? = nil
    var icon: String? = nil
    var avatarColor: Color = ThemeManager.coralColor
    var value: String
    var statusText: String
    var statusIcon: String = "checkmark.circle.fill"
    var statusColor: Color = ThemeManager.success
    var caption: String? = nil
    var captionIcon: String = "calendar"
    var progress: Double? = nil

    private var motion = AppMotion()

    init(monogram: String? = nil, icon: String? = nil, avatarColor: Color = ThemeManager.coralColor,
         value: String, statusText: String, statusIcon: String = "checkmark.circle.fill",
         statusColor: Color = ThemeManager.success, caption: String? = nil,
         captionIcon: String = "calendar", progress: Double? = nil) {
        self.monogram = monogram
        self.icon = icon
        self.avatarColor = avatarColor
        self.value = value
        self.statusText = statusText
        self.statusIcon = statusIcon
        self.statusColor = statusColor
        self.caption = caption
        self.captionIcon = captionIcon
        self.progress = progress
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [avatarColor.opacity(0.84), avatarColor],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 68, height: 68)
                    .shadow(color: avatarColor.opacity(0.26), radius: 12, y: 4)

                if let progress {
                    Circle()
                        .stroke(avatarColor.opacity(0.20), lineWidth: 3)
                        .overlay {
                            Circle()
                                .trim(from: 0, to: min(1, max(0, progress)))
                                .stroke(statusColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(motion.change, value: progress)
                        }
                        .frame(width: 78, height: 78)
                        .accessibilityHidden(true)
                }

                if let monogram {
                    Text(monogram)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .padding(.bottom, 2)

            Text(value)
                .font(.system(size: value.count > 12 ? 28 : 42, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .foregroundStyle(.primary)
                .contentTransition(motion.enabled ? .numericText() : .identity)
                .animation(motion.change, value: value)

            HStack(spacing: 6) {
                Image(systemName: statusIcon)
                    .font(.callout.weight(.semibold))
                Text(statusText)
                    .font(.callout.weight(.semibold))
            }
            .foregroundStyle(statusColor)
            .animation(motion.change, value: statusText)

            if let caption {
                HStack(spacing: 5) {
                    Image(systemName: captionIcon)
                        .font(.caption)
                    Text(caption)
                        .font(.footnote)
                }
                .foregroundStyle(.secondary)
            }


        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

struct TelegramActionTile: View {
    var title: String
    var icon: String
    var tint: Color? = nil
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        let activeTint = tint ?? theme.accent
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(activeTint)
                .frame(width: 42, height: 34)
                .background(activeTint.opacity(0.14), in: Capsule())
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 78)
        .padding(.horizontal, 6)
        .background(
            ThemeManager.surface,
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }
}

struct TelegramSectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title.uppercased())
            .font(.footnote)
            .tracking(0.3)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
    }
}

struct TelegramCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            ThemeManager.surface,
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }
}

struct TelegramDivider: View {
    var inset: CGFloat = 54

    var body: some View {
        Rectangle()
            .fill(ThemeManager.separator)
            .frame(height: 0.5)
            .padding(.leading, inset)
    }
}

struct Row: View {
    var title: String
    var subtitle: String? = nil
    var icon: String? = nil
    var badgeText: String? = nil
    var color: Color? = nil
    var detail: String? = nil
    var detailColor: Color? = nil
    var animatesDetail = false
    var isAction = false
    var boldTitle = false
    var showsChevron = false

    private var motion = AppMotion()
    @EnvironmentObject private var theme: ThemeManager

    init(
        title: String,
        subtitle: String? = nil,
        icon: String? = nil,
        badgeText: String? = nil,
        color: Color? = nil,
        detail: String? = nil,
        detailColor: Color? = nil,
        animatesDetail: Bool = false,
        isAction: Bool = false,
        boldTitle: Bool = false,
        showsChevron: Bool = false
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.badgeText = badgeText
        self.color = color
        self.detail = detail
        self.detailColor = detailColor
        self.animatesDetail = animatesDetail
        self.isAction = isAction
        self.boldTitle = boldTitle
        self.showsChevron = showsChevron
    }

    var body: some View {
        let tint = color ?? theme.accent
        HStack(spacing: 12) {
            if let badgeText {
                Text(badgeText)
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(tint, in: Circle())
                    .accessibilityHidden(true)
            } else if let icon {
                if isAction {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 30, height: 30)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(tint, in: Circle())
                        .accessibilityHidden(true)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(boldTitle ? .body.weight(.bold) : (isAction ? .body.weight(.medium) : .body))
                    .foregroundStyle(isAction ? tint : .primary)
                    .multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
            }

            Spacer(minLength: 6)

            if let detail {
                Text(detail)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(detailColor ?? .secondary)
                    .contentTransition(animatesDetail && motion.enabled ? .numericText() : .identity)
                    .animation(animatesDetail ? motion.change : nil, value: detail)
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 3)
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
