import SwiftUI

struct AppMotion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("animations") private var animations = true

    var enabled: Bool { animations && !reduceMotion }
    var press: Animation? { enabled ? .spring(duration: 0.19, bounce: 0.10) : nil }
    var change: Animation? { enabled ? .smooth(duration: 0.22) : nil }
    var reveal: Animation? { enabled ? .smooth(duration: 0.30) : nil }
    var result: Animation? { enabled ? .snappy(duration: 0.29, extraBounce: 0.02) : nil }
}

struct PressButtonStyle: ButtonStyle {
    enum Appearance { case plain, bordered, primary }
    let appearance: Appearance

    @Environment(\.isEnabled) private var isEnabled
    @EnvironmentObject private var theme: ThemeManager
    private var motion = AppMotion()

    init(appearance: Appearance = .plain) { self.appearance = appearance }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        if appearance == .plain {
            configuration.label
                .scaleEffect(pressed && motion.enabled ? 0.98 : 1)
                .opacity(pressed && motion.enabled ? 0.82 : 1)
                .animation(motion.press, value: pressed)
        } else {
            configuration.label
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .foregroundStyle(appearance == .primary ? Color.black : theme.accent)
                .background(
                    appearance == .primary ? theme.accent : theme.accent.opacity(0.13),
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .opacity(isEnabled ? (pressed && motion.enabled ? 0.87 : 1) : 0.45)
                .scaleEffect(pressed && motion.enabled ? 0.97 : 1)
                .animation(motion.press, value: pressed)
        }
    }
}
