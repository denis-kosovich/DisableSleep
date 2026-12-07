import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var toggleMenuItem: NSMenuItem!
    private var statusMenuItem: NSMenuItem!

    private var sleepDisabled = false
    private var pollTimer: Timer?
    private var userInitiatedChangeUntil: Date?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()

        statusMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(.separator())

        toggleMenuItem = NSMenuItem(title: "", action: #selector(toggleSleep), keyEquivalent: "")
        toggleMenuItem.target = self
        menu.addItem(toggleMenuItem)
        menu.addItem(.separator())

        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu

        sleepDisabled = PMSetController.currentlyDisabled()
        refreshUI()
        ResetLogger.log("App launched. Initial state: SleepDisabled=\(sleepDisabled ? 1 : 0)")

        registerSystemNotifications()
        startPolling()
        PMSetController.startAssertionsLogStream()
    }

    private func registerSystemNotifications() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let events: [(Notification.Name, String)] = [
            (NSWorkspace.willSleepNotification, "System will sleep"),
            (NSWorkspace.didWakeNotification, "System did wake"),
            (NSWorkspace.screensDidSleepNotification, "Screen did sleep (lock/display off)"),
            (NSWorkspace.screensDidWakeNotification, "Screen did wake (unlock/display on)"),
            (NSWorkspace.sessionDidResignActiveNotification, "Session resigned active (fast user switch / lock)"),
            (NSWorkspace.sessionDidBecomeActiveNotification, "Session became active"),
        ]
        for (name, label) in events {
            workspaceCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                let state = PMSetController.currentlyDisabled()
                ResetLogger.log("\(label). SleepDisabled=\(state ? 1 : 0)")
            }
        }
    }

    private func startPolling() {
        pollTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.pollState()
        }
    }

    private func pollState() {
        let current = PMSetController.currentlyDisabled()
        if current != sleepDisabled {
            if let until = userInitiatedChangeUntil, Date() < until {
                ResetLogger.log("State changed to SleepDisabled=\(current ? 1 : 0) (user-initiated toggle)")
            } else {
                ResetLogger.log("UNEXPECTED state change: was \(sleepDisabled ? 1 : 0), now \(current ? 1 : 0) (no recent user toggle)")
                ResetLogger.log("Assertions at time of change:\n\(PMSetController.currentAssertions())")
                showAlert(current
                    ? "Sleep was unexpectedly disabled again (no recent user toggle)."
                    : "Sleep protection was unexpectedly turned off. Use the menu bar icon to re-enable.")
            }
            sleepDisabled = current
            refreshUI()
        }
    }

    @objc private func toggleSleep() {
        let wantDisabled = !sleepDisabled

        toggleMenuItem.isEnabled = false
        statusMenuItem.title = "Waiting for approval…"
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "hourglass", accessibilityDescription: "Waiting for approval")
            button.image?.isTemplate = true
        }

        ResetLogger.log("User requested toggle to SleepDisabled=\(wantDisabled ? 1 : 0)")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let success = PMSetController.setDisableSleepWithPrompt(wantDisabled)
            DispatchQueue.main.async {
                guard let self else { return }
                if success {
                    self.sleepDisabled = wantDisabled
                    self.userInitiatedChangeUntil = Date().addingTimeInterval(15)
                    ResetLogger.log("Toggle succeeded. SleepDisabled=\(wantDisabled ? 1 : 0)")
                } else {
                    self.showAlert("Failed to change sleep settings. The approval request may have been denied or timed out.")
                    ResetLogger.log("Toggle failed or was denied. SleepDisabled remains \(self.sleepDisabled ? 1 : 0)")
                }
                self.toggleMenuItem.isEnabled = true
                self.refreshUI()
            }
        }
    }

    private func refreshUI() {
        sleepDisabled = PMSetController.currentlyDisabled()

        if let button = statusItem.button {
            if sleepDisabled {
                button.image = NSImage(systemSymbolName: "eye.fill", accessibilityDescription: "Sleep Disabled")
                button.image?.isTemplate = true
            } else {
                button.image = Icons.eyeClosed
            }
        }

        statusMenuItem.title = sleepDisabled ? "Sleep: Disabled" : "Sleep: Enabled (normal)"
        toggleMenuItem.title = sleepDisabled ? "Re-enable Sleep" : "Disable Sleep"
    }

    private func showAlert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Disable Sleep"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}
