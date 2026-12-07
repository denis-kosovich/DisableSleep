import Foundation

struct PMSetController {
    static let pmsetPath = "/usr/bin/pmset"

    /// Runs the real `sudo pmset ...` command so CyberArk EPM's sudo hook fires
    /// (its browser-based approval flow), same as running it manually in Terminal.
    /// This blocks until the user approves/denies in the browser, so it must be
    /// called off the main thread.
    @discardableResult
    static func setDisableSleepWithPrompt(_ disabled: Bool) -> Bool {
        let value = disabled ? "1" : "0"

        // Run inside a pty so sudo/CyberArk's hook sees a TTY, matching Terminal behavior.
        let scriptTask = Process()
        scriptTask.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        scriptTask.arguments = ["-q", "/dev/null", "/usr/bin/sudo", pmsetPath, "-a", "disablesleep", value]

        let pipe = Pipe()
        scriptTask.standardError = pipe
        scriptTask.standardOutput = pipe
        do {
            try scriptTask.run()
            scriptTask.waitUntilExit()
            return scriptTask.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// Reads current disablesleep state from `pmset -g`.
    static func currentlyDisabled() -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: pmsetPath)
        task.arguments = ["-g"]
        let pipe = Pipe()
        task.standardOutput = pipe
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            let output = String(data: data, encoding: .utf8) ?? ""
            for line in output.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("SleepDisabled") {
                    return trimmed.hasSuffix("1")
                }
            }
        } catch {
            return false
        }
        return false
    }

    /// Dumps current power assertions for diagnostics (who's holding what).
    static func currentAssertions() -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: pmsetPath)
        task.arguments = ["-g", "assertions"]
        let pipe = Pipe()
        task.standardOutput = pipe
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return "<failed to read assertions>"
        }
    }

    private static var assertionsLogTask: Process?

    /// Starts `pmset -g assertionslog` as a long-running process, appending its
    /// continuous stream of assertion create/release events to assertions.log.
    /// Unlike currentAssertions(), this captures what changed leading up to a
    /// reset, not just what was held at the moment it was detected.
    static func startAssertionsLogStream() {
        guard assertionsLogTask == nil else { return }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: pmsetPath)
        task.arguments = ["-g", "assertionslog"]

        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            ResetLogger.logAssertionsStream(text)
        }

        do {
            try task.run()
            assertionsLogTask = task
        } catch {
            ResetLogger.log("Failed to start assertionslog stream: \(error)")
        }
    }
}
