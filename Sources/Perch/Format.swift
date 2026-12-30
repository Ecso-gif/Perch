import Foundation

enum Format {
    static func temperature(_ celsius: Double?, fahrenheit: Bool) -> String {
        guard let celsius else { return "–" }
        return "\(Int((fahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded()))°"
    }
    static func percent(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))%" }
    static func memory(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_073_741_824
        return gb >= 1 ? String(format: "%.1f GB", gb) : "\(bytes / 1_048_576) MB"
    }
    /// Live traffic, in bytes per second like Activity Monitor.
    static func rate(_ bytes: Double) -> String {
        switch bytes {
        case 1e9...: String(format: "%.1f GB/s", bytes / 1e9)
        case 1e6...: String(format: "%.1f MB/s", bytes / 1e6)
        default: "\(Int(bytes / 1000)) KB/s"
        }
    }
    static func megabits(_ bits: Double) -> String { "\(Int((bits / 1e6).rounded())) Mbps" }
}
