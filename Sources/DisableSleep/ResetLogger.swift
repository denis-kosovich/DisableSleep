import Foundation

enum ResetLogger {
    private static let logDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/DisableSleep")
    private static let logFile = logDir.appendingPathComponent("reset.log")
    private static let assertionsStreamFile = logDir.appendingPathComponent("assertions.log")

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static func log(_ message: String) {
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let timestamp = dateFormatter.string(from: Date())
        let line = "[\(timestamp)] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }

        if FileManager.default.fileExists(atPath: logFile.path) {
            if let handle = try? FileHandle(forWritingTo: logFile) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            }
        } else {
            try? data.write(to: logFile)
        }
    }

    /// Appends raw `pmset -g assertionslog` output, prefixed with a timestamp
    /// so it can be correlated against reset.log entries.
    static func logAssertionsStream(_ text: String) {
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let timestamp = dateFormatter.string(from: Date())
        let line = "[\(timestamp)] \(text)"
        guard let data = line.data(using: .utf8) else { return }

        if FileManager.default.fileExists(atPath: assertionsStreamFile.path) {
            if let handle = try? FileHandle(forWritingTo: assertionsStreamFile) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            }
        } else {
            try? data.write(to: assertionsStreamFile)
        }
    }
}
