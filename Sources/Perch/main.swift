import AppKit
import Combine
import SwiftUI

private final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    var onCancel: () -> Void = {}
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var item: NSStatusItem!
    private var panel: Panel!
    private var outsideClicks: Any?
    /// Where the panel is centered. Fixed while it is open, so a wider or narrower reading in
    /// the menu bar doesn't slide the panel out from under the pointer.
    private var center: CGFloat?
    private var symbol = ""
    private var subscriptions: Set<AnyCancellable> = []
    private var menuBarAppearance: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Status items are ordered by distance from the right edge. A large first-run value
        // puts Perch at the left end, beside the notch. Command-drag moves it afterwards.
        let position = "NSStatusItem Preferred Position Perch"
        if UserDefaults.standard.object(forKey: position) == nil { UserDefaults.standard.set(10_000, forKey: position) }

        Glass.holdSystemGlassClear()
        Focus.watch()
        model = AppModel()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "Perch"
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePanel)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.setAccessibilityLabel("Perch")
        }

        panel = Panel(contentRect: .init(x: 0, y: 0, width: 100, height: 100),
                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.onCancel = { [weak self] in
            guard let self else { return }
            if self.model.page == .home { self.closePanel() } else { self.model.show(.home) }
        }
        let host = NSHostingView(rootView: PanelView(model: model) { [weak self] in self?.place(size: $0) })
        host.sizingOptions = []
        panel.contentView = host

        // The menu bar goes light over a light wallpaper, even in Dark Mode. Matching it lets
        // the glass stay clear and untinted while the text on it stays readable.
        menuBarAppearance = item.button?.observe(\.effectiveAppearance, options: .initial) { [weak self] button, _ in
            MainActor.assumeIsolated {
                self?.panel.appearance = NSAppearance(named: button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) ?? .aqua)
            }
        }

        model.dismiss = { [weak self] in self?.closePanel() }
        model.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.updateTitle() }.store(in: &subscriptions)
        updateTitle()
    }

    private func updateTitle() {
        let s = model.stats
        let (newSymbol, text): (String, String) = switch model.readout {
        case .icon: ("gauge.with.dots.needle.50percent", "")
        case .cpu: ("cpu", Format.temperature(s.cpuTemperature, fahrenheit: model.fahrenheit))
        case .gpu: ("square.grid.3x3.fill", Format.temperature(s.gpuTemperature, fahrenheit: model.fahrenheit))
        case .memory: ("memorychip", Format.percent(s.memoryFraction))
        case .network: ("arrow.down", Format.rate(s.download))
        }
        guard let button = item.button else { return }
        if button.title != text { button.title = text }
        if newSymbol != symbol {
            symbol = newSymbol
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            image?.isTemplate = true
            button.image = image
        }
    }

    // MARK: Panel

    @objc private func togglePanel() { panel.isVisible ? closePanel() : openPanel() }

    private func openPanel() {
        model.isPanelOpen = true
        center = nil
        panel.contentView?.layoutSubtreeIfNeeded()
        place(size: panel.contentView?.fittingSize ?? panel.frame.size)
        panel.makeKeyAndOrderFront(nil)
        item.button?.highlight(true)
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // macOS draws the menu bar item, so a click on it also counts as outside. Leave
                // that one to togglePanel, or the panel would close and open again.
                if let frame = self.item.button?.window?.frame, NSMouseInRect(NSEvent.mouseLocation, frame, false) { return }
                self.closePanel()
            }
        }
    }

    private func closePanel() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        model.isPanelOpen = false
        item.button?.highlight(false)
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
    }

    /// Hangs the panel under the menu bar item, kept on screen.
    private func place(size: CGSize, attempt: Int = 0) {
        guard size.width > 0, size.height > 0, let window = item.button?.window,
              let screen = window.screen ?? NSScreen.main else { return }
        // macOS places the item a moment after launch; until then its frame is off screen.
        guard window.frame.maxY >= screen.frame.maxY - 1 else {
            guard attempt < 50 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.place(size: size, attempt: attempt + 1) }
            return
        }
        let margin = PanelView.margin
        let center = self.center ?? window.frame.midX
        self.center = center
        let x = min(max(center - size.width / 2, screen.frame.minX + 8 - margin),
                    screen.frame.maxX - size.width - 8 + margin)
        let top = min(window.frame.minY, screen.visibleFrame.maxY) - 6 + margin
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
    }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
