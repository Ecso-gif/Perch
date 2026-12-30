import Foundation

/// Everything that can appear in the panel. Raw values are saved in preferences: don't rename them.
enum Feature: String, CaseIterable, Identifiable {
    // Monitor
    case temperature, memory, network, status
    // Switches
    case darkMode, keepScreenOn, lidAwake, hideNotch, hideDock, lockDock, hideDesktop, hideMenuBar, functionKeys
    // Actions
    case lockScreen, screenSaver, cleanKeyboard, cleanScreen, emptyTrash

    enum Section: String, CaseIterable { case monitor = "Monitor", switches = "Switches", actions = "Actions" }

    var id: String { rawValue }

    var section: Section {
        switch self {
        case .temperature, .memory, .network, .status: .monitor
        case .lockScreen, .screenSaver, .cleanKeyboard, .cleanScreen, .emptyTrash: .actions
        default: .switches
        }
    }

    var title: String {
        switch self {
        case .temperature: "Temperature"
        case .memory: "Memory"
        case .network: "Network"
        case .status: "Battery & Storage"
        case .darkMode: "Dark Mode"
        case .keepScreenOn: "Keep Screen On"
        case .lidAwake: "Awake, Lid Closed"
        case .hideNotch: "Hide Notch"
        case .hideDock: "Hide Dock"
        case .lockDock: "Lock Dock"
        case .hideDesktop: "Hide Desktop Files"
        case .hideMenuBar: "Hide Menu Bar"
        case .functionKeys: "F1–F12 Keys"
        case .lockScreen: "Lock Screen"
        case .screenSaver: "Screen Saver"
        case .cleanKeyboard: "Clean Keyboard"
        case .cleanScreen: "Clean Screen"
        case .emptyTrash: "Empty Trash"
        }
    }

    var symbol: String {
        switch self {
        case .temperature: "thermometer.medium"
        case .memory: "memorychip"
        case .network: "arrow.up.arrow.down"
        case .status: "battery.75percent"
        case .darkMode: "moon.fill"
        case .keepScreenOn: "sun.max.fill"
        case .lidAwake: "laptopcomputer"
        case .hideNotch: "rectangle.topthird.inset.filled"
        case .hideDock: "dock.arrow.down.rectangle"
        case .lockDock: "dock.rectangle"
        case .hideDesktop: "eye.slash.fill"
        case .hideMenuBar: "menubar.arrow.up.rectangle"
        case .functionKeys: "fn"
        case .lockScreen: "lock.fill"
        case .screenSaver: "sparkles.tv"
        case .cleanKeyboard: "keyboard"
        case .cleanScreen: "display"
        case .emptyTrash: "trash"
        }
    }

    var help: String {
        switch self {
        case .lidAwake: "Needs power and an external display"
        case .hideNotch: "Darkens the menu bar so the notch stands out less"
        case .hideDock: "Hides the Dock until you point at it. The Dock restarts briefly"
        case .lockDock: "Freezes the Dock's size, position and icons. The Dock restarts briefly"
        case .functionKeys: "Top row works as F1–F12 instead of brightness and volume"
        case .cleanKeyboard: "Ignores key presses while you wipe the keyboard"
        case .cleanScreen: "Fills the screen with one color while you wipe it"
        default: title
        }
    }
}

enum Readout: String, CaseIterable, Identifiable {
    case icon = "Icon only", cpu = "CPU temperature", gpu = "GPU temperature", memory = "Memory", network = "Network speed"
    var id: String { rawValue }
}
