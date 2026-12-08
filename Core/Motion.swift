import SwiftUI

struct AppMotion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("animations") private var animations = true

    var enabled: Bool { animations && !reduceMotion }
    var press: Animation? { enabled ? .spring(response: 0.22, dampingFraction: 0.78) : nil }
    var tilePress: Animation? { enabled ? .spring(response: 0.25, dampingFraction: 0.72) : nil }
    var change: Animation? { enabled ? .spring(response: 0.34, dampingFraction: 0.86) : nil }
    var slide: Animation? { enabled ? .spring(response: 0.38, dampingFraction: 0.85) : nil }
    var reveal: Animation? { enabled ? .spring(response: 0.40, dampingFraction: 0.84) : nil }
    var result: Animation? { enabled ? .spring(response: 0.36, dampingFraction: 0.76) : nil }
    var hero: Animation? { enabled ? .spring(response: 0.46, dampingFraction: 0.82) : nil }
}

struct PressButtonStyle: ButtonStyle {
    enum Appearance { case plain, tile, bordered, primary }
    let appearance: Appearance

    @Environment(\.isEnabled) private var isEnabled
    @EnvironmentObject private var theme: ThemeManager
    private var motion = AppMotion()

    init(appearance: Appearance = .plain) { self.appearance = appearance }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        switch appearance {
        case .plain:
            configuration.label
                .contentShape(Rectangle())
                .scaleEffect(pressed && motion.enabled ? 0.975 : 1)
                .opacity(pressed && motion.enabled ? 0.80 : 1)
                .animation(motion.press, value: pressed)
        case .tile:
            configuration.label
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .scaleEffect(pressed && motion.enabled ? 0.975 : 1)
                .opacity(pressed && motion.enabled ? 0.86 : 1)
                .animation(motion.tilePress, value: pressed)
        case .bordered:
            configuration.label
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 46)
                .foregroundStyle(theme.accent)
                .background(
                    theme.accent.opacity(0.15),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .contentShape(Rectangle())
                .opacity(isEnabled ? (pressed && motion.enabled ? 0.84 : 1) : 0.42)
                .scaleEffect(pressed && motion.enabled ? 0.965 : 1)
                .animation(motion.press, value: pressed)
        case .primary:
            configuration.label
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(Color.white)
                .background(
                    theme.accent,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .contentShape(Rectangle())
                .shadow(color: isEnabled ? theme.accent.opacity(0.24) : .clear, radius: 10, y: 4)
                .opacity(isEnabled ? (pressed && motion.enabled ? 0.88 : 1) : 0.42)
                .scaleEffect(pressed && motion.enabled ? 0.97 : 1)
                .animation(motion.press, value: pressed)
        }
    }
}

private struct SmoothAppearModifier: ViewModifier {
    let delay: Double
    private var motion = AppMotion()
    @State private var visible = false

    init(delay: Double) { self.delay = delay }

    func body(content: Content) -> some View {
        content
            .opacity(visible || !motion.enabled ? 1 : 0)
            .offset(y: visible || !motion.enabled ? 0 : 10)
            .onAppear {
                guard !visible else { return }
                if motion.enabled {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.85).delay(delay)) {
                        visible = true
                    }
                } else {
                    visible = true
                }
            }
    }
}

extension View {
    func smoothAppear(delay: Double = 0) -> some View {
        modifier(SmoothAppearModifier(delay: delay))
    }
}
