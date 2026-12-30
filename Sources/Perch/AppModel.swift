import AppKit
import Combine
import PerchCore
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    enum Page { case home, temperatures, memory, settings }
    enum SpeedTest { case idle, running, done(SpeedResult), failed }

    @Published var page = Page.home
    @Published private(set) var stats = Snapshot()
    @Published private(set) var downloads = [Double](repeating: 0, count: 40)
    @Published private(set) var apps: [AppMemory] = []
    @Published private(set) var quitting: Set<pid_t> = []
    @Published private(set) var speedTest = SpeedTest.idle
    @Published private(set) var active: Set<Feature> = []
    @Published private(set) var appearance = Switches.appearance
    @Published private(set) var themeColor = Switches.themeColor
    @Published private(set) var highlightColor = Switches.highlightColor
    /// The home page is showing its remove and add buttons.
    @Published var editing = false
    @Published private(set) var lid = LidRequirements.current()
    /// One short line shown at the bottom of the panel, such as a missing permission.
    @Published private(set) var message: String?

    @Published var order: [Feature] { didSet { defaults.set(order.map(\.rawValue), forKey: "order") } }
    @Published var hidden: Set<Feature> { didSet { defaults.set(hidden.map(\.rawValue), forKey: "hidden") } }
    @Published var readout: Readout { didSet { defaults.set(readout.rawValue, forKey: "readout") } }
    @Published var fahrenheit: Bool { didSet { defaults.set(fahrenheit, forKey: "fahrenheit") } }
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled

    /// Set by the app delegate; closes the panel.
    var dismiss: () -> Void = {}
    var isPanelOpen = false { didSet { if isPanelOpen { panelOpened() } } }

    private let defaults = UserDefaults.standard
    private let monitor = Monitor()
    private let queue = DispatchQueue(label: "perch.monitor", qos: .utility)
    private var timer: Timer?
    private var sampling = false
    private var messageID = 0
    private var toggleID = 0
    private var emptyingTrash = false
    private let screenAwake = AwakeAssertion.screen()
    private let systemAwake = AwakeAssertion.system()
    private let notch = NotchCover()
    private let cleaner = Cleaner()

    init() {
        let saved = (defaults.stringArray(forKey: "order") ?? []).compactMap(Feature.init)
        order = saved + Feature.allCases.filter { !saved.contains($0) }
        hidden = Set((defaults.stringArray(forKey: "hidden") ?? []).compactMap(Feature.init))
        readout = Readout(rawValue: defaults.string(forKey: "readout") ?? "") ?? .cpu
        fahrenheit = defaults.bool(forKey: "fahrenheit")
        notch.isOn = defaults.bool(forKey: "hideNotch")
        refreshSwitches()
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        timer?.tolerance = 0.3
    }

    func visible(_ section: Feature.Section) -> [Feature] {
        order.filter { $0.section == section && !hidden.contains($0) }
    }

    // MARK: Monitoring

    private func sample() {
        guard !sampling else { return }
        sampling = true
        let monitor = monitor
        queue.async {
            let new = monitor.sample()
            DispatchQueue.main.async { MainActor.assumeIsolated {
                self.sampling = false
                self.stats = new
                self.downloads = Array(self.downloads.dropFirst()) + [new.download]
                if self.isPanelOpen {
                    self.lid = .current()
                    if self.page == .memory { self.refreshApps() }
                }
            } }
        }
    }

    private func panelOpened() {
        page = .home
        editing = false
        message = nil
        lid = .current()
        opensAtLogin = SMAppService.mainApp.status == .enabled
        refreshSwitches()
    }

    func show(_ page: Page) {
        if page == .memory { refreshApps() }
        self.page = page
    }

    private func refreshApps() {
        apps = Array(AppMemory.current().prefix(8))
        quitting.formIntersection(apps.map(\.id))
    }

    /// Asks the app to quit normally, so it can still offer to save open documents.
    func quit(_ item: AppMemory) {
        quitting.insert(item.id)
        guard item.app.terminate() else {
            quitting.remove(item.id)
            return say("\(item.name) could not be asked to quit.")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, !item.app.isTerminated else { return }
            self.quitting.remove(item.id)
            self.say("\(item.name) is still open. It may be waiting for you to save.")
        }
    }

    func runSpeedTest() {
        if case .running = speedTest { return }
        speedTest = .running
        Task {
            if let result = await SpeedResult.measure() { speedTest = .done(result) } else { speedTest = .failed }
        }
    }

    // MARK: Switches

    private func refreshSwitches() {
        var on: Set<Feature> = []
        if Switches.darkMode { on.insert(.darkMode) }
        if Switches.dockHidden { on.insert(.hideDock) }
        if Switches.dockLocked { on.insert(.lockDock) }
        if Switches.desktopFilesHidden { on.insert(.hideDesktop) }
        if Switches.menuBarHidden { on.insert(.hideMenuBar) }
        if Switches.functionKeys { on.insert(.functionKeys) }
        if screenAwake.isOn { on.insert(.keepScreenOn) }
        if systemAwake.isOn { on.insert(.lidAwake) }
        if notch.isOn { on.insert(.hideNotch) }
        active = on
        appearance = Switches.appearance
        themeColor = Switches.themeColor
        highlightColor = Switches.highlightColor
    }

    func toggle(_ feature: Feature) {
        let on = !active.contains(feature)
        switch feature {
        case .darkMode: Switches.darkMode = on
        case .keepScreenOn: screenAwake.isOn = on
        case .lidAwake:
            systemAwake.isOn = on
            if on, let missing = lid.missing { say("\(missing) to stay awake with the lid closed.") }
        case .hideNotch:
            notch.isOn = on
            defaults.set(on, forKey: "hideNotch")
            if on, !NotchCover.hasNotch { say("No screen with a notch is connected.") }
        case .hideDock: Switches.dockHidden = on
        case .lockDock: Switches.dockLocked = on
        case .hideDesktop: Switches.desktopFilesHidden = on
        case .functionKeys: Switches.functionKeys = on
        case .hideMenuBar:
            Task {
                if await !Switches.setMenuBarHidden(on) {
                    say("Allow Perch to control System Events in Privacy & Security › Automation.")
                }
                refreshSwitches()
            }
        default: return
        }
        refreshSwitches()
        if feature != .hideMenuBar { check(feature, is: on) }
    }

    /// macOS gives no error when a setting is managed or missing, so look again a moment later.
    private func check(_ feature: Feature, is on: Bool) {
        toggleID += 1
        let id = toggleID
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.toggleID == id else { return }
            self.refreshSwitches()
            if self.active.contains(feature) != on { self.say("macOS did not allow \(feature.title) to change.") }
        }
    }

    func set(_ new: Appearance) { Switches.appearance = new; refreshSwitches() }
    func set(_ new: ThemeColor) { Switches.themeColor = new; refreshSwitches() }
    func set(_ new: HighlightColor) { Switches.highlightColor = new; refreshSwitches() }

    // MARK: Actions

    func perform(_ feature: Feature) {
        switch feature {
        case .lockScreen:
            if Switches.lockScreen() { dismiss() } else { say("The screen could not be locked.") }
        case .screenSaver:
            dismiss()
            Switches.startScreenSaver()
        case .cleanScreen:
            dismiss()
            cleaner.cleanScreen()
        case .cleanKeyboard:
            if cleaner.cleanKeyboard() { dismiss() } else {
                say("Allow Perch in Privacy & Security › Accessibility, then try again.")
            }
        case .emptyTrash: Task { await emptyTrash() }
        default: break
        }
    }

    private func emptyTrash() async {
        guard !emptyingTrash else { return }
        emptyingTrash = true
        defer { emptyingTrash = false }
        guard let count = await Switches.trashCount() else {
            return say("Allow Perch to control Finder in Privacy & Security › Automation.")
        }
        guard count > 0 else { return say("The Trash is already empty.") }
        dismiss()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = count == 1 ? "Permanently delete 1 item in the Trash?" : "Permanently delete \(count) items in the Trash?"
        alert.informativeText = "You can’t undo this."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Empty Trash").hasDestructiveAction = true
        let focus = Focus()
        defer { focus.giveBack() }
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        if await !Switches.emptyTrash() {
            let failure = NSAlert()
            failure.messageText = "The Trash could not be emptied"
            failure.informativeText = "An item may be in use. Try emptying it from Finder."
            failure.runModal()
        }
    }

    // MARK: Settings

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            say("Open at login could not be changed: \(error.localizedDescription)")
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Puts `feature` where `target` is, within the same section.
    func move(_ feature: Feature, to target: Feature) {
        guard feature != target, feature.section == target.section,
              let from = order.firstIndex(of: feature), let to = order.firstIndex(of: target) else { return }
        order.insert(order.remove(at: from), at: to)
    }

    /// Moves `feature` past its visible neighbor.
    func move(_ feature: Feature, by step: Int) {
        let shown = visible(feature.section)
        guard let i = shown.firstIndex(of: feature), shown.indices.contains(i + step) else { return }
        move(feature, to: shown[i + step])
    }

    func resetControls() {
        hidden = []
        order = Feature.allCases
    }

    func say(_ text: String) {
        message = text
        messageID += 1
        let id = messageID
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in
            if self?.messageID == id { self?.message = nil }
        }
    }
}
