import AppKit
import CPerch
import IOKit
import IOKit.ps

public struct TemperatureGroup: Identifiable, Sendable {
    public let name: String
    public let readings: [(key: String, value: Double)]
    public var id: String { name }
    public var average: Double { readings.map(\.value).reduce(0, +) / Double(max(readings.count, 1)) }
    public var peak: Double { readings.map(\.value).max() ?? 0 }
}

public struct Snapshot: Sendable {
    public var temperatures: [TemperatureGroup] = []
    public var cpuTemperature: Double?
    public var gpuTemperature: Double?
    public var cpuLoad = 0.0
    public var gpuLoad = 0.0
    public var memoryUsed: UInt64 = 0
    public var memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    public var swapUsed: UInt64 = 0
    /// 1 normal, 2 warning, 4 critical, as macOS reports it.
    public var memoryPressure = 1
    public var download = 0.0
    public var upload = 0.0
    public var batteryLevel: Int?
    public var isCharging = false
    public var diskFree: Int64 = 0

    public init() {}
    public var memoryFraction: Double { memoryTotal == 0 ? 0 : Double(memoryUsed) / Double(memoryTotal) }
}

/// Reads hardware state. Call `sample()` from one queue only: rates are deltas between calls.
public final class Monitor: @unchecked Sendable {
    private var sensors: [(key: UInt32, name: String, format: PerchSensorFormat)] = []
    private var searchedSensors = false
    /// Kept because every call to `mach_host_self()` takes another reference to the port.
    private let host = mach_host_self()
    private var lastNetwork: (received: UInt64, sent: UInt64, time: TimeInterval)?
    private var lastTicks: (busy: Double, total: Double)?

    public init() {}

    public func sample() -> Snapshot {
        var s = Snapshot()
        readTemperatures(into: &s)
        s.cpuLoad = cpuLoad()
        s.gpuLoad = gpuLoad()
        readMemory(into: &s)
        readNetwork(into: &s)
        readBattery(into: &s)
        let home = URL(fileURLWithPath: NSHomeDirectory())
        s.diskFree = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        return s
    }

    // MARK: Temperatures

    private static func fourCC(_ key: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: key >> $0) }, encoding: .ascii) ?? "????"
    }

    private func discoverSensors() {
        guard perch_smc_open() else { return }
        for index in 0..<perch_smc_key_count() {
            var format = kPerchNotTemperature
            let key = perch_smc_key_at(index, &format)
            if format != kPerchNotTemperature { sensors.append((key, Self.fourCC(key), format)) }
        }
    }

    /// Apple doesn't document sensor names, and they differ between chips. A sensor belongs to the
    /// first group with a matching prefix; the groups in `cpuGroups` make up the CPU temperature.
    #if arch(x86_64)
    private static let cpuGroups = ["CPU"]
    private static let groups: [(name: String, prefixes: [String])] = [
        // TC also covers limits and targets, so only the measured kinds count:
        // cores (C, c), die (D, E, F) and next to the chip (P).
        ("CPU", ["TCAD", "TCXC", "TCXc"] + (0...9).flatMap { n in "CcDEFP".map { "TC\(n)\($0)" } }),
        ("GPU", ["TG", "TCGC", "TCGc"]),
        ("Memory", ["Tm", "TM"]),
        ("Battery", ["TB"]),
        ("SSD", ["TH"]),
        ("Wi-Fi", ["TW"]),
        ("Power circuitry", ["Tp"]),
    ]
    #else
    private static let cpuGroups = ["CPU group 1", "CPU group 2"]
    private static let groups: [(name: String, prefixes: [String])] = {
        // The M3 family names some of its core sensors differently.
        var brand = [CChar](repeating: 0, count: 128)
        var size = brand.count
        let known = sysctlbyname("machdep.cpu.brand_string", &brand, &size, nil, 0) == 0
        let m3 = known && String(cString: brand).hasPrefix("Apple M3")
        return [
            ("CPU group 1", ["Tp"] + (m3 ? ["Tf0", "Tf4"] : [])),
            ("CPU group 2", ["Te"]),
            ("GPU", ["Tg"] + (m3 ? ["Tf1", "Tf2"] : [])),
            ("Memory", ["Tm"]),
            ("Battery", ["TB"]),
            ("SSD", ["TH"]),
            ("Wi-Fi", ["TW"]),
            ("Power circuitry", ["TP"]),
        ]
    }()
    #endif

    private func readTemperatures(into s: inout Snapshot) {
        if !searchedSensors { searchedSensors = true; discoverSensors() }
        var buckets: [String: [(key: String, value: Double)]] = [:]
        for sensor in sensors {
            var raw: Float = 0
            // Sensors of parts that are powered down report 0 or nonsense.
            guard perch_smc_read_temperature(sensor.key, sensor.format, &raw), raw > 1, raw < 130 else { continue }
            let group = Self.groups.first { $0.prefixes.contains { sensor.name.hasPrefix($0) } }?.name ?? "Other sensors"
            buckets[group, default: []].append((sensor.name, Double(raw)))
        }
        s.temperatures = (Self.groups.map(\.name) + ["Other sensors"]).compactMap { name in
            buckets[name].map { TemperatureGroup(name: name, readings: $0.sorted { $0.key < $1.key }) }
        }
        let cpu = Self.cpuGroups.flatMap { buckets[$0] ?? [] }.map(\.value)
        if !cpu.isEmpty { s.cpuTemperature = cpu.reduce(0, +) / Double(cpu.count) }
        s.gpuTemperature = s.temperatures.first { $0.name == "GPU" }?.average
    }

    // MARK: Load

    private func cpuLoad() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let t = info.cpu_ticks
        let busy = Double(t.0) + Double(t.1) + Double(t.3)
        let total = busy + Double(t.2)
        defer { lastTicks = (busy, total) }
        guard let last = lastTicks, total > last.total else { return 0 }
        return min(max((busy - last.busy) / (total - last.total), 0), 1)
    }

    /// The busiest graphics chip, as some Macs have two.
    private func gpuLoad() -> Double {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return 0 }
        defer { IOObjectRelease(iterator) }
        var busiest = 0
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, nil, 0)?
                .takeRetainedValue() as? [String: Any]
            let percent = (stats?["Device Utilization %"] ?? stats?["GPU Activity(%)"]) as? Int
            busiest = max(busiest, percent ?? 0)
        }
        return Double(min(busiest, 100)) / 100
    }

    // MARK: Memory

    private func readMemory(into s: inout Snapshot) {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            // Same sum as Activity Monitor's "Memory Used": app + wired + compressed.
            let app = UInt64(vm.internal_page_count) - min(UInt64(vm.purgeable_count), UInt64(vm.internal_page_count))
            let pages = app + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)
            s.memoryUsed = min(pages * UInt64(vm_kernel_page_size), s.memoryTotal)
        }
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { s.swapUsed = swap.xsu_used }
        var level: Int32 = 1
        size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 { s.memoryPressure = Int(level) }
    }

    // MARK: Network and battery

    private func readNetwork(into s: inout Snapshot) {
        var received: UInt64 = 0, sent: UInt64 = 0
        perch_net_bytes(&received, &sent)
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastNetwork, now > last.time {
            let dt = now - last.time
            // Counters drop when an adapter is unplugged; treat that as no traffic.
            s.download = received >= last.received ? Double(received - last.received) / dt : 0
            s.upload = sent >= last.sent ? Double(sent - last.sent) / dt : 0
        }
        lastNetwork = (received, sent, now)
    }

    private func readBattery(into s: inout Snapshot) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as [CFTypeRef]? else { return }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            s.batteryLevel = d[kIOPSCurrentCapacityKey] as? Int
            s.isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
        }
    }
}

// MARK: - Apps by memory

public struct AppMemory: Identifiable {
    public let app: NSRunningApplication
    public let bytes: UInt64
    public var id: pid_t { app.processIdentifier }
    public var name: String { app.localizedName ?? "App" }

    /// Regular apps with their helper processes counted in, largest first.
    public static func current() -> [AppMemory] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let found = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var totals: [pid_t: UInt64] = [:]
        for pid in pids.prefix(Int(max(found, 0))) where pid > 0 {
            totals[perch_responsible_pid(pid), default: 0] += perch_footprint(pid)
        }
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder" }
            .compactMap { app in totals[app.processIdentifier].map { AppMemory(app: app, bytes: $0) } }
            .filter { $0.bytes > 0 }
            .sorted { $0.bytes > $1.bytes }
    }
}

// MARK: - Speed test

public struct SpeedResult: Sendable {
    public let download: Double, upload: Double   // bits per second
    public let latency: Double?                   // milliseconds

    /// Runs Apple's built-in `networkQuality` tool. Uses real data; takes about 15 seconds, 60 at most.
    public static func measure() async -> SpeedResult? {
        guard let output = await run("/usr/bin/networkQuality", ["-c", "-M", "60"]),
              let json = try? JSONSerialization.jsonObject(with: output) as? [String: Any],
              let down = json["dl_throughput"] as? Double, let up = json["ul_throughput"] as? Double,
              down > 0 else { return nil }
        return SpeedResult(download: down, upload: up, latency: json["base_rtt"] as? Double)
    }
}

/// Runs a tool without blocking and returns its output, or nil when it failed.
func run(_ path: String, _ arguments: [String]) async -> Data? {
    await withCheckedContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process(), out = Pipe()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { return continuation.resume(returning: nil) }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            continuation.resume(returning: process.terminationStatus == 0 ? data : nil)
        }
    }
}
