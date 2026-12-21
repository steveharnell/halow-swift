import Foundation

public enum Setting: String, CaseIterable, Sendable {
    case ssid = "Network name"
    case bandwidth = "Bandwidth"
    case role = "Radio role"

    private var key: String {
        switch self {
        case .ssid: return "ssid"
        case .bandwidth: return "bss_bw"
        case .role: return "mode"
        }
    }
    public var query: String { "at+\(key)?" }
    public var options: [String] {
        switch self {
        case .ssid: return []
        case .bandwidth: return ["1MHz", "2MHz", "4MHz", "8MHz"]
        case .role: return ["sta", "ap"]
        }
    }
    public func label(_ value: String) -> String {
        switch self {
        case .role: return value == "sta" ? "Receiver (STA)" : "Transmitter (AP)"
        case .bandwidth: return value.replacingOccurrences(of: "MHz", with: " MHz")
        case .ssid: return value
        }
    }
    public func valid(_ value: String) -> Bool {
        if self != .ssid { return options.contains(value) }
        return (1...32).contains(value.utf8.count) &&
            value.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) ||
                (97...122).contains($0) || [45,46,95].contains($0) }
    }
    public func parse(_ result: QueryResult?) -> String? {
        guard let result, result.status == "received", result.command == query else { return nil }
        let lines = result.response.split(whereSeparator: { $0.isNewline })
        let prefix = "+\(key.uppercased()):"
        guard lines.count == 2, lines[1] == "OK", lines[0].hasPrefix(prefix) else { return nil }
        let value = String(lines[0].dropFirst(prefix.count))
        return valid(value) ? value : nil
    }

    // Legacy NetAT dialect. A setter is never retried, even after a lost acknowledgement.
    func apply(from old: String, to new: String, target: MAC,
               read: () throws -> QueryResult, send: (String) throws -> Void) throws -> QueryResult {
        guard target.bytes[0] & 1 == 0, target.bytes.contains(where: { $0 != 0 }),
              valid(old), valid(new), old != new else { throw ProbeError("Invalid change or device.") }
        guard parse(try read()) == old else {
            throw ProbeError("The original value could not be confirmed. Nothing sent. Refresh and review.")
        }
        let argument: String
        switch self {
        case .ssid: argument = new
        case .role: argument = new == "sta" ? "1" : "2"
        case .bandwidth: argument = String(new.dropLast(3))
        }
        // Even a socket error may occur after delivery. Always try a fresh read.
        do { try send("at+\(key)=\(argument)") } catch { /* Readback decides the outcome. */ }
        guard let result = try? read(), let actual = parse(result) else {
            throw ProbeError("Change unconfirmed. Reconnect and refresh before trying again.")
        }
        guard actual == new else {
            throw ProbeError("The bridge reported \(label(actual)) instead of \(label(new)). Refresh before retrying.")
        }
        return result
    }
}
