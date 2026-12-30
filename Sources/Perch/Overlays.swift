import AppKit
import SwiftUI

/// Brings Perch to the front, then gives the front back to the app that had it.
@MainActor
struct Focus {
    private static var lastOther: NSRunningApplication?
    private static var observer: NSObjectProtocol?
    private let previous = Focus.lastOther

    init() { NSApp.activate() }

    /// Remembers the last app in front other than Perch, which can be in front itself, such as just after launch.
    static func watch() {
        if let front = NSWorkspace.shared.frontmostApplication, front != .current { lastOther = front }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app != .current else { return }
            MainActor.assumeIsolated { lastOther = app }
        }
    }

    func giveBack() {
        // If Perch is no longer in front, the user has already moved on to something else.
        guard NSApp.isActive, let previous, !previous.isTerminated else { return }
        NSApp.yieldActivation(to: previous)
        previous.activate(from: .current)
    }
}

/// A black strip behind the menu bar on every screen that has a notch.
@MainActor
final class NotchCover {
    private var windows: [NSWindow] = []
    private var observer: NSObjectProtocol?

    var isOn = false { didSet { if isOn != oldValue { rebuild() } } }
    static var hasNotch: Bool { NSScreen.screens.contains { $0.safeAreaInsets.top > 0 } }

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.rebuild() } }
    }

    private func rebuild() {
        windows.forEach { $0.orderOut(nil) }
        windows = !isOn ? [] : NSScreen.screens.filter { $0.safeAreaInsets.top > 0 }.map { screen in
            let height = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
            let frame = NSRect(x: screen.frame.minX, y: screen.frame.maxY - height, width: screen.frame.width, height: height)
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.backgroundColor = .black
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.animationBehavior = .none
            // Above the wallpaper and desktop icons, below every app window. Any higher and it covers
            // the fade macOS draws behind the menu bar, which leaves black text on black.
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.setFrame(frame, display: true)
            window.orderFrontRegardless()
            return window
        }
    }
}

/// Runs the "clean screen" and "clean keyboard" modes.
@MainActor
final class Cleaner {
    private final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true } }

    private var windows: [NSWindow] = []
    private var monitor: Any?
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var unlockTimer: Timer?
    private var hintTimer: Timer?
    private var focus: Focus?
    private let state = CleanState()

    // MARK: Screen

    /// Solid color on every display. Arrow keys or Space change it; Esc or a click ends it.
    func cleanScreen() {
        guard windows.isEmpty else { return }
        state.colorIndex = 0
        state.showsHint = true
        windows = NSScreen.screens.map { cover($0, CleanScreenView(state: state)) }
        focus = Focus()
        windows.first?.makeKeyAndOrderFront(nil)
        NSCursor.hide()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Only key events have a key code; reading it from a click raises an exception.
                guard event.type == .keyDown else { return self.endScreen() }
                switch event.keyCode {
                case 123: self.state.step(-1)
                case 124, 49: self.state.step(1)
                case 53: self.endScreen()
                default: break
                }
            }
            return nil
        }
        hintTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [state] _ in
            MainActor.assumeIsolated { withAnimation { state.showsHint = false } }
        }
    }

    private func endScreen() {
        guard monitor != nil else { return }
        hintTimer?.invalidate()
        NSCursor.unhide()
        closeWindows()
        focus?.giveBack()
        focus = nil
    }

    // MARK: Keyboard

    /// Ignores the keyboard for up to 2 minutes. Returns false when Accessibility access is missing.
    func cleanKeyboard() -> Bool {
        guard windows.isEmpty else { return true }
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(prompt) else { return false }

        let mediaKeys: CGEventMask = 1 << 14   // NX_SYSDEFINED: brightness, volume, playback
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(mediaKeys) { $0 | 1 << $1.rawValue }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    let cleaner = Unmanaged<Cleaner>.fromOpaque(info!).takeUnretainedValue()
                    MainActor.assumeIsolated { if let tap = cleaner.tap { CGEvent.tapEnable(tap: tap, enable: true) } }
                    return nil
                }
                // System events also carry mouse clicks; only swallow the media keys (subtype 8).
                if type.rawValue == 14, NSEvent(cgEvent: event)?.subtype.rawValue != 8 { return Unmanaged.passUnretained(event) }
                return nil
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        self.tap = tap
        tapSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        state.secondsLeft = 120
        windows = NSScreen.screens.map { cover($0, CleanKeyboardView(state: state) { [weak self] in self?.endKeyboard() }) }
        unlockTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.state.secondsLeft -= 1
                if self.state.secondsLeft <= 0 { self.endKeyboard() }
            }
        }
        return true
    }

    private func endKeyboard() {
        unlockTimer?.invalidate()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil
        tapSource = nil
        closeWindows()
    }

    // MARK: Windows

    private func cover<V: View>(_ screen: NSScreen, _ view: V) -> NSWindow {
        let window = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.contentView = NSHostingView(rootView: view.ignoresSafeArea())
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        return window
    }

    private func closeWindows() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
    }
}

@MainActor
final class CleanState: ObservableObject {
    static let colors: [Color] = [.black, .white, .red, .green, .blue]
    @Published var colorIndex = 0
    @Published var showsHint = true
    @Published var secondsLeft = 0
    func step(_ n: Int) { colorIndex = (colorIndex + n + Self.colors.count) % Self.colors.count }
}

private struct CleanScreenView: View {
    @ObservedObject var state: CleanState
    var body: some View {
        ZStack {
            CleanState.colors[state.colorIndex]
            if state.showsHint {
                Text("Arrow keys change the color. Press Esc or click to finish.")
                    .font(.title3)
                    .foregroundStyle(state.colorIndex == 1 ? .black : .white)
                    .opacity(0.7)
            }
        }
    }
}

private struct CleanKeyboardView: View {
    @ObservedObject var state: CleanState
    let done: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(spacing: 14) {
                Image(systemName: "keyboard").font(.system(size: 44, weight: .light))
                Text("Keyboard Off").font(.title2.weight(.semibold))
                Text("Wipe away. The power button still works.\nTurns back on in \(state.secondsLeft / 60):\(String(format: "%02d", state.secondsLeft % 60)).")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Button("Done", action: done).prominentButton().controlSize(.large).padding(.top, 6)
            }
            .padding(36)
            .adjustableGlass(in: .rect(cornerRadius: 32))
        }
    }
}
