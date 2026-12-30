import SwiftUI

/// The Liquid Glass amount: 0 is clear, 1 is tinted, as in System Settings.
///
/// macOS reads its own `NSGlassTintAmount` once per launch, so an app can't change it live.
/// Perch holds the system glass at its clear end and mixes the amount itself.
///
/// Liquid Glass needs macOS 26 and, to build it in, Swift 6.2. Without either, the same controls
/// drive a frosted look instead. To see that look on a newer Mac: `swift build -Xswiftc -DPERCH_FROSTED`.
enum Glass {
    static let key = "glass"
    static let isLiquid: Bool = {
        #if compiler(>=6.2) && !PERCH_FROSTED
        if #available(macOS 26, *) { return true }
        #endif
        return false
    }()
    static let title = isLiquid ? "Liquid Glass" : "Glass"
    private static let systemKey = "NSGlassTintAmount"

    /// The Mac's own setting, used until the slider in Perch is moved.
    static let systemAmount: Double = {
        let value = CFPreferencesCopyValue(systemKey as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let amount = (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init) ?? 0.5
        return min(max(amount, 0), 1)
    }()

    /// Call before any glass is drawn. Only this run of Perch is affected; nothing is saved.
    static func holdSystemGlassClear() {
        var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments[systemKey] = "0.0"
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }
}

private struct AdjustableGlass<S: Shape>: ViewModifier {
    let shape: S
    let insideWindow: Bool
    @AppStorage(Glass.key) private var amount = Glass.systemAmount
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                // Clear glass bends the desktop behind it; frosted glass fades in over it as the
                // slider rises. The tint stops well short of solid, so it always looks like glass.
                #if compiler(>=6.2) && !PERCH_FROSTED
                if #available(macOS 26, *) {
                    Color.clear.glassEffect(.clear, in: shape)
                    Color.clear.glassEffect(.regular, in: shape).opacity(min(amount * 1.6, 1))
                } else { frosted }
                #else
                frosted
                #endif
                shape.fill(scheme == .dark ? Color(white: 0.1) : .white).opacity(amount * 0.3)
            }
        }
    }

    private var frosted: some View {
        Frost(insideWindow: insideWindow)
            .opacity(min(0.6 + amount * 0.6, 1))
            .clipShape(shape)
            .overlay { shape.stroke(.primary.opacity(0.18), lineWidth: 0.5) }
    }
}

/// The blur macOS used before Liquid Glass.
private struct Frost: NSViewRepresentable {
    let insideWindow: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = insideWindow ? .withinWindow : .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Clear glass shows whatever is behind it, so text and icons get a soft edge in the
/// opposite color. It fades out as the glass itself becomes frosted.
private struct Legible: ViewModifier {
    @AppStorage(Glass.key) private var amount = Glass.systemAmount
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let edge = (scheme == .dark ? Color.black : .white).opacity(max(0, 1 - amount * 1.6))
        content.shadow(color: edge, radius: 1.5).shadow(color: edge, radius: 5)
    }
}

/// Fill for the panel's insets and round buttons: a light frosting that keeps them distinct on clear glass.
struct Plate: ShapeStyle {
    var strength = 0.06
    var opacity = 0.5
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        let dark = environment.colorScheme == .dark
        return Color(white: dark ? 0.12 + strength : 1 - strength).opacity(opacity)
    }
}

extension View {
    /// Keeps text and icons readable on clear glass.
    func legible() -> some View { modifier(Legible()) }
    /// Glass that follows the slider in Customize. `insideWindow` is for glass over Perch's own content.
    func adjustableGlass(in shape: some Shape, insideWindow: Bool = false) -> some View {
        modifier(AdjustableGlass(shape: shape, insideWindow: insideWindow))
    }
    @ViewBuilder func prominentButton() -> some View {
        #if compiler(>=6.2) && !PERCH_FROSTED
        if #available(macOS 26, *) { buttonStyle(.glassProminent) } else { buttonStyle(.borderedProminent) }
        #else
        buttonStyle(.borderedProminent)
        #endif
    }
}
