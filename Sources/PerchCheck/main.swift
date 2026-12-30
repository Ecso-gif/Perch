// Developer check: prints live readings; `--switches` flips each reversible switch and restores it.
import AppKit
import PerchCore

let monitor = Monitor()
var start = Date()
_ = monitor.sample()
print(String(format: "first sample %.0f ms", Date().timeIntervalSince(start) * 1000))
Thread.sleep(forTimeInterval: 1)
start = Date()
let s = monitor.sample()
print(String(format: "next sample  %.0f ms", Date().timeIntervalSince(start) * 1000))
print("CPU \(s.cpuTemperature ?? -1)° \(Int(s.cpuLoad * 100))%  GPU \(s.gpuTemperature ?? -1)° \(Int(s.gpuLoad * 100))%")
print("RAM \(s.memoryUsed >> 20) / \(s.memoryTotal >> 20) MB  swap \(s.swapUsed >> 20) MB  pressure \(s.memoryPressure)")
print("net down \(Int(s.download)) B/s up \(Int(s.upload)) B/s  battery \(s.batteryLevel ?? -1)% charging \(s.isCharging)  disk \(s.diskFree >> 30) GB")
for g in s.temperatures { print(String(format: "  %@: %.1f° avg, %.1f° max, %d sensors", g.name, g.average, g.peak, g.readings.count)) }
for a in AppMemory.current().prefix(6) { print("  \(a.name): \(a.bytes >> 20) MB") }
print("lid", LidRequirements.current(), "lock available", Switches.canLockScreen)

guard CommandLine.arguments.contains("--switches") else { exit(0) }

func check(_ name: String, _ get: () -> Bool, _ set: (Bool) -> Void) {
    let before = get()
    set(!before); Thread.sleep(forTimeInterval: 1.5)
    let flipped = get() == !before
    set(before); Thread.sleep(forTimeInterval: 1.5)
    print("\(flipped && get() == before ? "PASS" : "FAIL") \(name) (was \(before))")
}
check("dark mode", { Switches.darkMode }, { Switches.darkMode = $0 })
check("hide Dock", { Switches.dockHidden }, { Switches.dockHidden = $0 })
check("hide menu bar", { Switches.menuBarHidden }, { on in
    let done = DispatchSemaphore(value: 0)
    Task.detached { _ = await Switches.setMenuBarHidden(on); done.signal() }
    done.wait()
})
check("hide desktop files", { Switches.desktopFilesHidden }, { Switches.desktopFilesHidden = $0 })
check("lock Dock", { Switches.dockLocked }, { Switches.dockLocked = $0 })
check("function keys", { Switches.functionKeys }, { Switches.functionKeys = $0 })
let screen = AwakeAssertion.screen(), system = AwakeAssertion.system()
check("keep screen on", { screen.isOn }, { screen.isOn = $0 })
check("lid awake", { system.isOn }, { system.isOn = $0 })
