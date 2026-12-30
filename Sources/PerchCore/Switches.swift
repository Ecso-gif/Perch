import AppKit
import CPerch
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

public enum Appearance: String, CaseIterable, Sendable { case light = "Light", dark = "Dark", auto = "Auto" }

/// The accent color in System Settings, in Apple's order. Raw values are AppKit's.
public enum ThemeColor: Int, CaseIterable, Sendable {
    case multicolor = -2, blue = 4, purple = 5, pink = 6, red = 0, orange = 1, yellow = 2, green = 3, graphite = -1
}

/// The text highlight color in System Settings, in Apple's order. Raw values are AppKit's.
public enum HighlightColor: Int, CaseIterable, Sendable {
    case automatic = -1, blue = 4, purple = 5, pink = 6, red = 0, orange = 1, yellow = 2, green = 3, brown = 7, graphite = 8
}

/// Reads and changes macOS settings. Each getter reports what the system is
/// actually doing, so the panel stays right when a setting is changed elsewhere.
public enum Switches {
    // MARK: Appearance, Dock, menu bar, keys

    public static var darkMode: Bool {
        get { perch_dark_mode_get() }
        set { _ = perch_dark_mode_set(newValue) }
    }

    public static var appearance: Appearance {
        get { perch_auto_appearance_get() ? .auto : darkMode ? .dark : .light }
        set {
            _ = perch_auto_appearance_set(newValue == .auto)
            if newValue != .auto { darkMode = newValue == .dark }
        }
    }

    public static var themeColor: ThemeColor {
        get { ThemeColor(rawValue: perch_accent_get()) ?? .multicolor }
        set { _ = perch_accent_set(newValue.rawValue) }
    }

    /// Nil when a custom color was picked in System Settings.
    public static var highlightColor: HighlightColor? {
        get { HighlightColor(rawValue: perch_highlight_get()) }
        set { if let newValue { _ = perch_highlight_set(newValue.rawValue) } }
    }

    /// Automatically hides the Dock. macOS 27 ignores live changes, so the Dock restarts.
    public static var dockHidden: Bool {
        get { read("autohide", domain: "com.apple.dock") }
        set { write("autohide", newValue, domain: "com.apple.dock"); restartDock() }
    }

    public static var menuBarHidden: Bool {
        read("_HIHideMenuBar", domain: kCFPreferencesAnyApplication as String)
    }

    /// Needs the user's permission to control System Events. Returns false when refused.
    public static func setMenuBarHidden(_ hidden: Bool) async -> Bool {
        await run("/usr/bin/osascript",
                  ["-e", "tell application \"System Events\" to set autohide menu bar of dock preferences to \(hidden)"]) != nil
    }

    private static func restartDock() {
        Task { _ = await run("/usr/bin/killall", ["Dock"]) }
    }

    /// F1–F12 act as standard function keys.
    public static var functionKeys: Bool {
        get { perch_fkeys_get() }
        set {
            guard perch_fkeys_set(newValue) else { return }
            write("com.apple.keyboard.fnState", newValue, domain: kCFPreferencesAnyApplication as String)
        }
    }

    private static let dockLocks = ["size-immutable", "position-immutable", "contents-immutable"]

    /// Freezes the Dock's size, position and icons. The Dock restarts to apply it.
    public static var dockLocked: Bool {
        get { dockLocks.allSatisfy { read($0, domain: "com.apple.dock") } }
        set {
            for key in dockLocks { write(key, newValue ? true : nil, domain: "com.apple.dock") }
            restartDock()
        }
    }

    public static var desktopFilesHidden: Bool {
        get { read("StandardHideDesktopIcons", domain: "com.apple.WindowManager") }
        set { write("StandardHideDesktopIcons", newValue, domain: "com.apple.WindowManager") }
    }

    private static func read(_ key: String, domain: String) -> Bool {
        CFPreferencesAppSynchronize(domain as CFString)
        return CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? Bool ?? false
    }

    private static func write(_ key: String, _ value: Bool?, domain: String) {
        CFPreferencesSetValue(key as CFString, value as CFPropertyList?, domain as CFString,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    // MARK: Actions

    public static func lockScreen() -> Bool { perch_lock_screen() }
    public static var canLockScreen: Bool { perch_lock_available() }

    public static let screenSaverURL = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")
    public static func startScreenSaver() { NSWorkspace.shared.open(screenSaverURL) }

    /// Number of items in the Trash, or nil when Finder access was refused.
    public static func trashCount() async -> Int? {
        let output = await run("/usr/bin/osascript", ["-e", "tell application \"Finder\" to count items of trash"])
        return output.flatMap { Int(String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    /// Permanently deletes the Trash. Callers must confirm with the user first.
    public static func emptyTrash() async -> Bool {
        let script = "with timeout of 900 seconds\ntell application \"Finder\" to empty trash\nend timeout"
        return await run("/usr/bin/osascript", ["-e", script]) != nil
    }
}

/// Holds one sleep-prevention request while `isOn`. macOS drops it if the app quits.
public final class AwakeAssertion {
    private let type: String, reason: String
    private var id: IOPMAssertionID?

    public init(type: String, reason: String) { self.type = type; self.reason = reason }

    public static func screen() -> AwakeAssertion {
        AwakeAssertion(type: kIOPMAssertPreventUserIdleDisplaySleep, reason: "Perch: keep screen on")
    }
    public static func system() -> AwakeAssertion {
        AwakeAssertion(type: kIOPMAssertPreventUserIdleSystemSleep, reason: "Perch: stay awake with lid closed")
    }

    public var isOn: Bool {
        get { id != nil }
        set {
            if newValue, id == nil {
                var new = IOPMAssertionID(0)
                if IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                               reason as CFString, &new) == kIOReturnSuccess { id = new }
            } else if !newValue, let old = id {
                IOPMAssertionRelease(old)
                id = nil
            }
        }
    }
    deinit { isOn = false }
}

/// What macOS needs before it will stay awake with the lid closed.
public struct LidRequirements: Equatable, Sendable {
    public let hasPower: Bool
    public let hasDisplay: Bool

    public init(hasPower: Bool, hasDisplay: Bool) { self.hasPower = hasPower; self.hasDisplay = hasDisplay }

    public static func current() -> LidRequirements {
        let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue()
        let source = info.flatMap { IOPSGetProvidingPowerSourceType($0)?.takeUnretainedValue() } as String?
        var displays = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetOnlineDisplayList(16, &displays, &count)
        return LidRequirements(hasPower: source == kIOPSACPowerValue,
                               hasDisplay: displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 })
    }

    /// Short status for the switch, or nil when everything needed is connected.
    public var missing: String? {
        switch (hasPower, hasDisplay) {
        case (true, true): nil
        case (false, true): "Connect power"
        case (true, false): "Connect a display"
        case (false, false): "Connect power and a display"
        }
    }
}
