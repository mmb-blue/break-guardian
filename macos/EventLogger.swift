import Foundation

enum EventSource: String {
    case user = "USER"
    case auto = "AUTO"
    case system = "SYSTEM"
}

/// Thread-safe, column-aligned English event timeline logger (+ optional JSONL mirror).
final class EventLogger {
    private let logURL: URL?
    private let jsonlURL: URL?
    private let queue = DispatchQueue(label: "breakGuardian.eventLog")
    private let maxBytes: UInt64 = 2_000_000

    static let headerLine =
        "TIMESTAMP                 | SOURCE | EVENT               | MODE       | DETAILS"

    init(logPath: String, jsonlPath: String = "") {
        let trimmedLog = logPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLog.isEmpty {
            let candidate = GuardianConfig.expand(trimmedLog)
            self.logURL = GuardianConfig.isSafeDestination(candidate, allowedExtensions: ["log", "txt"]) ? candidate : nil
        } else {
            self.logURL = nil
        }

        let trimmedJsonl = jsonlPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedJsonl.isEmpty {
            let candidate = GuardianConfig.expand(trimmedJsonl)
            self.jsonlURL = GuardianConfig.isSafeDestination(candidate, allowedExtensions: ["jsonl"]) ? candidate : nil
        } else {
            self.jsonlURL = nil
        }
    }

    func log(source: EventSource, event: String, mode: String, details: String = "") {
        let now = Date()
        let tz = TimeZone.autoupdatingCurrent
        let timestamp = Self.formatTimestamp(now, timeZone: tz)
        let line = Self.formatRow(
            timestamp: timestamp,
            source: source.rawValue,
            event: event,
            mode: mode,
            details: details
        )

        queue.async { [weak self] in
            guard let self = self else { return }
            if let url = self.logURL {
                self.appendLine(line, to: url, writeHeaderIfNew: true)
            }
            if let jUrl = self.jsonlURL {
                let obj: [String: String] = [
                    "timestamp": Self.formatIsoTimestamp(now, timeZone: tz),
                    "timezone": tz.identifier,
                    "source": source.rawValue,
                    "event": Self.sanitizeCell(event),
                    "mode": Self.sanitizeCell(mode),
                    "details": Self.sanitizeCell(details)
                ]
                if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
                   let jsonStr = String(data: data, encoding: .utf8) {
                    self.appendLine(jsonStr, to: jUrl, writeHeaderIfNew: false)
                }
            }
        }
    }

    func flushSync() {
        queue.sync {}
    }

    static func formatTimestamp(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = timeZone
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return fmt.string(from: date)
    }

    static func formatIsoTimestamp(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let fmt = ISO8601DateFormatter()
        fmt.timeZone = timeZone
        fmt.formatOptions = [.withInternetDateTime]
        return fmt.string(from: date)
    }

    static func sanitizeCell(_ text: String) -> String {
        GuardianConfig.stripControlScalars(text)
            .replacingOccurrences(of: "|", with: "/")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatRow(timestamp: String, source: String, event: String, mode: String, details: String) -> String {
        let tsCol = pad(GuardianConfig.stripControlScalars(timestamp), to: 25)
        let srcCol = pad(sanitizeCell(source), to: 6)
        let evtCol = pad(sanitizeCell(event), to: 19)
        let modeCol = pad(sanitizeCell(mode), to: 10)
        // User-entered strings keep their original language, with control/ESC/bidi chars and pipes sanitized.
        var cleanDetails = GuardianConfig.stripControlScalars(details)
            .replacingOccurrences(of: "|", with: "/")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanDetails.count > 500 {
            cleanDetails = String(cleanDetails.prefix(500)) + "…"
        }
        if cleanDetails.isEmpty {
            return "\(tsCol) | \(srcCol) | \(evtCol) | \(modeCol)"
        }
        return "\(tsCol) | \(srcCol) | \(evtCol) | \(modeCol) | \(cleanDetails)"
    }

    private static func pad(_ value: String, to width: Int) -> String {
        if value.count >= width { return value }
        return value + String(repeating: " ", count: width - value.count)
    }

    private func appendLine(_ line: String, to url: URL, writeHeaderIfNew: Bool) {
        GuardianConfig.appendLineSecure(
            line,
            to: url,
            headerIfNew: writeHeaderIfNew ? Self.headerLine : nil,
            maxBytes: maxBytes,
            privateFile: true
        )
    }

    static func readTail(path: String, lines count: Int) -> String? {
        let url = GuardianConfig.expand(path)
        guard !GuardianConfig.isSymlink(at: url),
              let content = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let allLines = content.split(separator: "\n", omittingEmptySubsequences: true)
            .map { GuardianConfig.stripControlScalars(String($0)) }
        guard !allLines.isEmpty else { return nil }
        let hasHeader = allLines.first?.hasPrefix("TIMESTAMP") == true
        let body = hasHeader ? Array(allLines.dropFirst()) : allLines
        let tail = body.suffix(max(1, count))
        if hasHeader {
            return ([allLines[0]] + tail).joined(separator: "\n")
        }
        return tail.joined(separator: "\n")
    }
}
