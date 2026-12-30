import PerchCore
import SwiftUI

struct PanelView: View {
    static let width: CGFloat = 332
    static let margin: CGFloat = 32   // room for the glass shadow

    @ObservedObject var model: AppModel
    var onResize: (CGSize) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 14) {
            switch model.page {
            case .home: HomePage(model: model)
            case .temperatures: TemperaturePage(model: model)
            case .memory: MemoryPage(model: model)
            case .settings: SettingsPage(model: model)
            }
            if let message = model.message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.quiet)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .legible()
                    .transition(.opacity)
            }
        }
        .padding(16)
        .frame(width: Self.width)
        .adjustableGlass(in: .rect(cornerRadius: 30))
        .environment(\.theme, model.themeColor.color)
        .padding(Self.margin)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onResize($0) }
    }
}

// MARK: - Shared pieces

private extension Color {
    /// Secondary text. The system's `.secondary` is too faint on glass.
    /// Dark glass turns mid grey over a bright desktop, so its text stays closer to white.
    static let quiet = Color(nsColor: NSColor(name: nil) {
        $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.9) : NSColor(white: 0, alpha: 0.68)
    })
    /// Solid fill for "on" switches and bars when the theme color is graphite.
    static func solid(_ scheme: ColorScheme) -> Color { scheme == .dark ? .white : .black }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue: Color? = nil }
private extension EnvironmentValues {
    /// The Mac's theme color; nil for graphite, which Perch shows as plain black or white.
    var theme: Color? { get { self[ThemeKey.self] } set { self[ThemeKey.self] = newValue } }
}
private extension ThemeColor {
    var color: Color? {
        switch self {
        case .multicolor, .blue: .blue
        case .purple: .purple
        case .pink: Color(red: 0.97, green: 0.31, blue: 0.62)
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .graphite: nil
        }
    }
    var title: String { "\(self)".capitalized }
}

/// Quiet inset that groups related content on the glass.
private struct Inset: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(12).background(Plate(opacity: 0.35), in: .rect(cornerRadius: 18))
    }
}
private extension View { func inset() -> some View { modifier(Inset()) } }

private struct PageHeader: View {
    let title: String
    let back: () -> Void
    var body: some View {
        ZStack {
            Text(title).font(.headline).legible()
            HStack {
                Button(action: back) { Image(systemName: "chevron.left").legible().frame(width: 28, height: 28).contentShape(.circle) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                Spacer()
            }
        }
    }
}

private struct Bar: View {
    let fraction: Double
    var color: Color?
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Capsule().fill(.primary.opacity(0.1)).frame(height: 5).overlay(alignment: .leading) {
            GeometryReader { g in
                Capsule().fill(color ?? theme ?? .solid(scheme)).frame(width: max(5, g.size.width * min(max(fraction, 0), 1)))
            }
        }
        .animation(.smooth, value: fraction)
    }
}

private struct Sparkline: View {
    let values: [Double]
    @Environment(\.theme) private var theme
    var body: some View {
        GeometryReader { g in
            // 100 KB/s floor keeps idle chatter from looking like heavy traffic.
            let top = max(values.max() ?? 0, 100_000)
            Path { p in
                for (i, v) in values.enumerated() {
                    let point = CGPoint(x: g.size.width * Double(i) / Double(max(values.count - 1, 1)),
                                        y: g.size.height * (1 - v / top))
                    if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
                }
            }
            .stroke(theme ?? .primary, style: .init(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Home

private struct HomePage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let monitors = model.visible(.monitor), switches = model.visible(.switches), actions = model.visible(.actions)
        if model.editing {
            Text("Click a control to remove it. Drag to rearrange.").font(.caption).foregroundStyle(Color.quiet).legible()
        }
        if !monitors.isEmpty {
            VStack(spacing: 8) { ForEach(monitors) { monitor($0).editable($0, model, badge: .topLeading, x: -6, y: -6) } }
        }
        if !switches.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: 3), spacing: 12) {
                ForEach(switches) { feature in
                    RoundButton(feature: feature, isOn: model.active.contains(feature), size: 42) { model.toggle(feature) }
                        .editable(feature, model, badge: .top, x: -17, y: -4)
                }
            }
        }
        if !actions.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2, alignment: .top), count: 5), spacing: 10) {
                ForEach(actions) { feature in
                    RoundButton(feature: feature, isOn: nil, size: 34) { model.perform(feature) }
                        .editable(feature, model, badge: .top, x: -15, y: -4)
                }
            }
            .inset()
        }
        if model.editing { AddControls(model: model) }
        HStack {
            if model.editing {
                Button("Reset") { withAnimation(.smooth) { model.resetControls() } }
                Spacer()
                Button { withAnimation(.smooth) { model.editing = false } } label: {
                    Text("Done").fontWeight(.semibold).foregroundStyle(.primary)
                }
            } else {
                Button { withAnimation(.smooth) { model.editing = true } } label: { Label("Edit Controls", systemImage: "plus.circle") }
                Spacer()
                Button { model.show(.settings) } label: { Label("Customize", systemImage: "slider.horizontal.3") }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .buttonStyle(FooterButton())
    }

    @ViewBuilder private func monitor(_ feature: Feature) -> some View {
        let s = model.stats
        switch feature {
        case .temperature:
            Button { model.show(.temperatures) } label: {
                HStack(spacing: 0) {
                    gauge("CPU", s.cpuTemperature, s.cpuLoad)
                    Divider().frame(height: 40).padding(.horizontal, 12)
                    gauge("GPU", s.gpuTemperature, s.gpuLoad)
                    chevron
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .legible()
            .inset()
            .help("See all temperatures")
        case .memory:
            Button { model.show(.memory) } label: {
                VStack(spacing: 8) {
                    HStack {
                        Text("Memory").font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Format.memory(s.memoryUsed)) of \(Int(s.memoryTotal >> 30)) GB")
                            .font(.subheadline).foregroundStyle(Color.quiet).monospacedDigit()
                        chevron
                    }
                    Bar(fraction: s.memoryFraction, color: s.memoryPressure >= 4 ? .red : s.memoryPressure == 2 ? .orange : nil)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .legible()
            .inset()
            .help("Free up memory")
        case .network:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(Format.rate(s.download), systemImage: "arrow.down").accessibilityLabel("Download \(Format.rate(s.download))")
                    Label(Format.rate(s.upload), systemImage: "arrow.up").accessibilityLabel("Upload \(Format.rate(s.upload))")
                }
                .font(.subheadline).monospacedDigit().labelStyle(TightLabel())
                .frame(width: 92, alignment: .leading)
                Sparkline(values: model.downloads).frame(height: 28)
                speedTest
            }
            .legible()
            .inset()
        case .status:
            HStack {
                if let level = s.batteryLevel {
                    Label("\(level)%", systemImage: s.isCharging ? "battery.100percent.bolt" : "battery.75percent")
                        .accessibilityLabel("Battery \(level)%\(s.isCharging ? ", charging" : "")")
                    Spacer()
                }
                Label("\(s.diskFree.formatted(.byteCount(style: .file))) free", systemImage: "internaldrive")
            }
            .font(.subheadline).monospacedDigit().labelStyle(TightLabel())
            .legible()
            .inset()
        default: EmptyView()
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Color.quiet)
    }

    private func gauge(_ name: String, _ temperature: Double?, _ load: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.caption).foregroundStyle(Color.quiet)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Format.temperature(temperature, fahrenheit: model.fahrenheit))
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                Text(Format.percent(load)).font(.caption).foregroundStyle(Color.quiet)
            }
            .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var speedTest: some View {
        switch model.speedTest {
        case .running:
            ProgressView().controlSize(.small).frame(width: 74)
        case .done(let r):
            Button { model.runSpeedTest() } label: {
                VStack(alignment: .trailing, spacing: 3) {
                    Text("↓ \(Format.megabits(r.download))")
                    Text("↑ \(Format.megabits(r.upload))")
                }
                .font(.caption.weight(.medium)).monospacedDigit().frame(width: 74, alignment: .trailing).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Speed test result. Click to test again")
        case .idle, .failed:
            Button { model.runSpeedTest() } label: {
                Text({ if case .failed = model.speedTest { "Try Again" } else { "Test" } }())
                    .font(.caption.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.primary.opacity(0.08), in: .capsule)
            }
            .buttonStyle(.plain)
            .help("Measures your internet speed with Apple’s networkQuality tool. Takes about 15 seconds and uses data")
        }
    }
}

private struct FooterButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption)
            .legible()
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(Plate(strength: configuration.isPressed ? 0.22 : 0.12), in: .capsule)
            .contentShape(.capsule)
    }
}

/// While editing, covers a control with a remove button that can also be dragged to a new place.
private struct Editable: ViewModifier {
    let feature: Feature
    @ObservedObject var model: AppModel
    let alignment: Alignment
    let x: CGFloat, y: CGFloat

    @ViewBuilder func body(content: Content) -> some View {
        if model.editing {
            content
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    Button { withAnimation(.smooth) { _ = model.hidden.insert(feature) } } label: {
                        Color.clear
                            .overlay(alignment: alignment) { Badge(symbol: "minus").offset(x: x, y: y) }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help("Remove \(feature.title)")
                    .accessibilityLabel("Remove \(feature.title)")
                    .accessibilityAction(named: "Move Earlier") { model.move(feature, by: -1) }
                    .accessibilityAction(named: "Move Later") { model.move(feature, by: 1) }
                    .draggable(feature.rawValue) {
                        Image(systemName: feature.symbol).font(.title2).frame(width: 42, height: 42)
                    }
                    .dropDestination(for: String.self) { items, _ in
                        guard let dragged = items.first.flatMap(Feature.init), dragged.section == feature.section else { return false }
                        withAnimation(.smooth) { model.move(dragged, to: feature) }
                        return true
                    }
                }
        } else {
            content
        }
    }
}
private extension View {
    func editable(_ feature: Feature, _ model: AppModel, badge: Alignment, x: CGFloat, y: CGFloat) -> some View {
        modifier(Editable(feature: feature, model: model, alignment: badge, x: x, y: y))
    }
}

private struct Badge: View {
    let symbol: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(scheme == .dark ? .black : .white)
            .frame(width: 17, height: 17)
            .background(Color(white: scheme == .dark ? 0.85 : 0.3), in: .circle)
    }
}

/// The controls that aren't on the panel. Clicking one puts it back.
private struct AddControls: View {
    @ObservedObject var model: AppModel
    var body: some View {
        let removed = model.order.filter(model.hidden.contains)
        VStack(alignment: .leading, spacing: 10) {
            Text(removed.isEmpty ? "Controls you remove appear here, ready to add back." : "Add Controls")
                .font(.caption.weight(removed.isEmpty ? .regular : .semibold)).foregroundStyle(Color.quiet).legible()
                .frame(maxWidth: .infinity, alignment: removed.isEmpty ? .center : .leading)
            if !removed.isEmpty {
                // More than one row scrolls, so the panel never outgrows the screen.
                if removed.count > 5 {
                    ScrollView { grid(removed) }.scrollIndicators(.visible).frame(height: 104)
                } else {
                    grid(removed)
                }
            }
        }
        .inset()
    }

    private func grid(_ removed: [Feature]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2, alignment: .top), count: 5), spacing: 10) {
            ForEach(removed) { feature in
                RoundButton(feature: feature, isOn: nil, size: 34) {
                    withAnimation(.smooth) { _ = model.hidden.remove(feature) }
                }
                .overlay(alignment: .top) { Badge(symbol: "plus").offset(x: -15, y: -4).allowsHitTesting(false) }
                .accessibilityLabel("Add \(feature.title)")
            }
        }
        .padding(.top, 4)
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) { configuration.icon.font(.caption).foregroundStyle(Color.quiet); configuration.title }
    }
}

/// `isOn` is nil for one-shot actions.
private struct RoundButton: View {
    let feature: Feature
    let isOn: Bool?
    let size: CGFloat
    let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    // `@State` is a macro that needs Xcode's plugins; the type itself builds with the Command Line Tools.
    private let hoverState = State(initialValue: false)
    private var hovering: Bool { hoverState.wrappedValue }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: feature.symbol)
                    .font(.system(size: size * 0.4, weight: .medium))
                    .foregroundStyle(isOn == true ? AnyShapeStyle(theme == .yellow || theme == nil && scheme == .dark ? .black : .white) : AnyShapeStyle(.primary))
                    .frame(width: size, height: size)
                    .background {
                        if isOn == true { Circle().fill(theme ?? .solid(scheme)).legible() }
                        else { Circle().fill(Plate(strength: hovering ? 0.22 : 0.12)) }
                    }
                Text(feature.title)
                    .font(.caption2)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .legible()
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hoverState.wrappedValue = $0 }
        .animation(.smooth(duration: 0.2), value: isOn)
        .help(feature.help)
        .accessibilityLabel(feature.title)
        .accessibilityValue(isOn.map { $0 ? "On" : "Off" } ?? "")
    }
}

// MARK: - Temperatures

private struct TemperaturePage: View {
    @ObservedObject var model: AppModel
    private let expandedState = State(initialValue: Set<String>())
    private var expanded: Set<String> {
        get { expandedState.wrappedValue }
        nonmutating set { expandedState.wrappedValue = newValue }
    }

    var body: some View {
        PageHeader(title: "Temperatures") { model.show(.home) }
        ScrollView {
            VStack(spacing: 2) {
                if model.stats.temperatures.isEmpty {
                    Text("No sensors could be read on this Mac.").font(.callout).foregroundStyle(Color.quiet).padding(.vertical, 30)
                }
                ForEach(model.stats.temperatures) { group in
                    let open = expanded.contains(group.name)
                    Button { withAnimation(.smooth) { if open { expanded.remove(group.name) } else { expanded.insert(group.name) } } } label: {
                        HStack {
                            Text(group.name)
                            Spacer()
                            if group.readings.count > 1 {
                                Text("max \(Format.temperature(group.peak, fahrenheit: model.fahrenheit))")
                                    .font(.caption).foregroundStyle(Color.quiet)
                            }
                            Text(Format.temperature(group.average, fahrenheit: model.fahrenheit)).fontWeight(.semibold)
                                .frame(width: 40, alignment: .trailing)
                            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Color.quiet)
                                .rotationEffect(.degrees(open ? 90 : 0))
                        }
                        .monospacedDigit().padding(.vertical, 7).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if open {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 4) {
                            ForEach(group.readings, id: \.key) { reading in
                                HStack {
                                    Text(reading.key).foregroundStyle(Color.quiet)
                                    Spacer()
                                    Text(Format.temperature(reading.value, fahrenheit: model.fahrenheit))
                                }
                            }
                        }
                        .font(.caption).monospacedDigit().padding(.bottom, 8)
                    }
                }
            }
            .legible()
            .padding(.horizontal, 4)
        }
        .scrollIndicators(.never)
        .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Memory

private struct MemoryPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let s = model.stats
        PageHeader(title: "Memory") { model.show(.home) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Format.memory(s.memoryUsed)).font(.system(size: 28, weight: .semibold, design: .rounded))
                Text("of \(Int(s.memoryTotal >> 30)) GB used").foregroundStyle(Color.quiet)
                Spacer()
            }
            .monospacedDigit()
            Bar(fraction: s.memoryFraction, color: s.memoryPressure >= 4 ? .red : s.memoryPressure == 2 ? .orange : nil)
            Text(advice).font(.caption).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
        }
        .legible()
        .inset()
        VStack(spacing: 0) {
            ForEach(model.apps) { item in
                HStack(spacing: 10) {
                    Image(nsImage: item.app.icon ?? NSImage()).resizable().frame(width: 24, height: 24)
                    Text(item.name).lineLimit(1).legible()
                    Spacer()
                    Text(Format.memory(item.bytes)).foregroundStyle(Color.quiet).monospacedDigit().legible()
                    Button { model.quit(item) } label: {
                        Text(model.quitting.contains(item.id) ? "Quitting…" : "Quit")
                            .font(.caption.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Plate(strength: 0.12), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.quitting.contains(item.id))
                    .accessibilityLabel("Quit \(item.name)")
                }
                .padding(.vertical, 5)
            }
        }
        .padding(.horizontal, 4)
    }

    private var advice: String {
        let swap = model.stats.swapUsed > 0 ? " \(Format.memory(model.stats.swapUsed)) is on disk as swap." : ""
        return switch model.stats.memoryPressure {
        case 4...: "Memory is very tight. Quit an app below.\(swap)"
        case 2...: "Memory is getting tight. Quitting an app below will help.\(swap)"
        default: "macOS has enough memory right now.\(swap)"
        }
    }
}

// MARK: - Customize

/// The sample from System Settings: toolbar glass over a photo, so the slider's effect is easy to see.
private struct GlassPreview: View {
    /// Apple's own picture and title, read from macOS so they aren't copied into Perch.
    private static let system = Bundle(path: "/System/Library/PrivateFrameworks/AppearancePreferencesFramework.framework")
    private static let photo = system?.image(forResource: "apple-park")
    private static let title = system?.localizedString(forKey: "Welcome to Apple Park", value: nil, table: nil) ?? "Welcome"

    @AppStorage(Glass.key) private var amount = Glass.systemAmount
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let photo = Self.photo {
                    Image(nsImage: photo).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [.blue, .cyan, .green], startPoint: .top, endPoint: .bottom)
                }
            }
            .frame(width: 268, height: 152)
            .clipped()
            Text(Self.title).font(.system(size: 15, weight: .bold)).fixedSize().padding(.leading, 16).padding(.top, 5)
        }
        .frame(width: 268, height: 180, alignment: .topLeading)
        .background(scheme == .dark ? Color(white: 0.08) : .white)
        .overlay(alignment: .top) {
            HStack(spacing: 7) {
                HStack(spacing: 18) {
                    Image(systemName: "square.and.arrow.up")
                    Image(systemName: "ellipsis")
                }
                .frame(width: 74, height: 36).adjustableGlass(in: .capsule, insideWindow: true)
                Image(systemName: "square.on.square").frame(width: 36, height: 36).adjustableGlass(in: .circle, insideWindow: true)
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                    Text("Search").font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                }
                .padding(.leading, 10).frame(height: 36).adjustableGlass(in: .capsule, insideWindow: true)
            }
            .font(.system(size: 16))
            // The sky is bright, so icons stay dark until the glass itself is dark enough for white.
            .foregroundStyle(scheme == .dark && amount > 0.25 ? .white : .black)
            .padding(8)
        }
        .clipShape(.rect(cornerRadius: 18))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Glass.title) preview")
    }
}

/// A small desktop with one window, for the Light, Dark and Auto choices.
private struct MiniDesktop: View {
    let dark: Bool
    var body: some View {
        LinearGradient(colors: dark ? [Color(red: 0.05, green: 0.1, blue: 0.3), Color(red: 0.25, green: 0.2, blue: 0.5)]
                                    : [Color(red: 0.45, green: 0.75, blue: 1), Color(red: 0.75, green: 0.88, blue: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .bottomTrailing) {
                UnevenRoundedRectangle(topLeadingRadius: 6).fill(dark ? Color(white: 0.16) : .white)
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 3) { ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 5, height: 5) } }
                            .padding(6)
                    }
                    .frame(width: 58, height: 34)
            }
    }
}

private struct SettingsPage: View {
    @ObservedObject var model: AppModel
    @AppStorage(Glass.key) private var glass = Glass.systemAmount
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    /// The icon in System Settings is new in macOS 15.
    private var endSymbol: String {
        if #available(macOS 15, *) { "capsule.on.rectangle" } else { "square.on.square" }
    }

    @ViewBuilder private var glassSlider: some View {
        #if compiler(>=6.2) && !PERCH_FROSTED
        if #available(macOS 26, *) {
            Slider(value: $glass, in: 0...1) { Text(Glass.title) } ticks: {
                SliderTick(0.0)
                SliderTick(1.0)
            }
        } else {
            Slider(value: $glass, in: 0...1) { Text(Glass.title) }
        }
        #else
        Slider(value: $glass, in: 0...1) { Text(Glass.title) }
        #endif
    }

    var body: some View {
        PageHeader(title: "Customize") { model.show(.home) }
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Appearance").legible()
                    HStack(spacing: 10) { ForEach(Appearance.allCases, id: \.self, content: appearance) }
                    row("Theme color") { HStack(spacing: 5) { ForEach(ThemeColor.allCases, id: \.self, content: swatch) } }
                    row("Text highlight color") {
                        Picker("Text highlight color", selection: Binding(get: { model.highlightColor }, set: { if let new = $0 { model.set(new) } })) {
                            ForEach(HighlightColor.allCases, id: \.self) { choice in
                                Label { Text(choice.title) } icon: { Image(nsImage: choice.swatch(theme: theme)) }.tag(Optional(choice))
                                if choice == .automatic { Divider() }
                            }
                            if model.highlightColor == nil { Text("Other").tag(HighlightColor?.none) }
                        }
                        .labelsHidden().fixedSize().tint(.solid(scheme)).legible()
                    }
                }
                .controlSize(.small)
                .inset()
                VStack(alignment: .leading, spacing: 8) {
                    Text(Glass.title).legible()
                    GlassPreview()
                    HStack(spacing: 8) {
                        Image(systemName: endSymbol).accessibilityHidden(true)
                        glassSlider.labelsHidden()
                        Image(systemName: endSymbol + ".fill").accessibilityHidden(true)
                    }
                    .foregroundStyle(Color.quiet)
                    .padding(.top, 2)
                }
                .controlSize(.small)
                .inset()
                VStack(spacing: 10) {
                    row("Controls on the panel") {
                        Button("Edit…") { model.editing = true; model.show(.home) }
                            .tint(.solid(scheme)).legible()
                    }
                    row("Menu bar shows") {
                        Picker("Menu bar shows", selection: $model.readout) { ForEach(Readout.allCases) { Text($0.rawValue).tag($0) } }
                            .labelsHidden().fixedSize().tint(.solid(scheme)).legible()
                    }
                    row("Use Fahrenheit") { Toggle("Use Fahrenheit", isOn: $model.fahrenheit).labelsHidden() }
                    row("Open at login") {
                        Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin)).labelsHidden()
                    }
                }
                .toggleStyle(.switch).controlSize(.small)
                .inset()
            }
        }
        .tint(theme ?? (scheme == .dark ? .gray : .black))
        .scrollIndicators(.never)
        .frame(maxHeight: 680).fixedSize(horizontal: false, vertical: true)
    }

    private func row<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack {
            Text(title).legible()
            Spacer()
            trailing()
        }
    }

    private func appearance(_ choice: Appearance) -> some View {
        let selected = model.appearance == choice
        return Button { model.set(choice) } label: {
            VStack(spacing: 5) {
                MiniDesktop(dark: choice == .dark)
                    .overlay {
                        if choice == .auto {
                            MiniDesktop(dark: true).mask { HStack(spacing: 0) { Color.clear; Color.black } }
                        }
                    }
                    .frame(height: 52)
                    .clipShape(.rect(cornerRadius: 9))
                    .padding(3)
                    .overlay { if selected { RoundedRectangle(cornerRadius: 12).strokeBorder(theme ?? .solid(scheme), lineWidth: 2.5) } }
                Text(choice.rawValue).font(.caption).fontWeight(selected ? .semibold : .regular).legible()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(choice.rawValue) appearance")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func swatch(_ choice: ThemeColor) -> some View {
        let selected = model.themeColor == choice
        return Button { model.set(choice) } label: {
            Circle()
                .fill(choice == .multicolor
                      ? AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red], center: .center))
                      : AnyShapeStyle(choice.color ?? .gray))
                .overlay { if selected { Circle().fill(.white).frame(width: 6, height: 6) } }
                .frame(width: 16, height: 16)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(choice.title)
        .accessibilityLabel(choice.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension HighlightColor {
    var title: String { self == .automatic ? "Automatic" : "\(self)".capitalized }

    /// Automatic follows the theme color, so its dot does too.
    func swatch(theme: Color?) -> NSImage {
        let color: NSColor = switch self {
        case .automatic: NSColor(theme ?? .gray).withAlphaComponent(0.5)
        case .blue: .systemBlue
        case .purple: .systemPurple
        case .pink: NSColor(srgbRed: 0.97, green: 0.31, blue: 0.62, alpha: 1)
        case .red: .systemRed
        case .orange: .systemOrange
        case .yellow: .systemYellow
        case .green: .systemGreen
        case .brown: .systemBrown
        case .graphite: .systemGray
        }
        return NSImage(size: NSSize(width: 12, height: 12), flipped: false) {
            color.setFill()
            NSBezierPath(ovalIn: $0).fill()
            return true
        }
    }
}
