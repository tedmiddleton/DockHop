import AppKit
import Foundation
import ServiceManagement

/// Manages DockHop's Launch at Login registration via macOS `SMAppService`.
@MainActor
enum LaunchAtLoginManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func toggle() {
        setEnabled(!isEnabled)
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "Could Not Update Launch at Login"
            if Bundle.main.bundleURL.pathExtension != "app" {
                alert.informativeText =
                    "Launch at Login requires running from DockHop.app. Build the app bundle with Scripts/build-app.sh and move DockHop.app to /Applications."
            } else {
                alert.informativeText =
                    "macOS returned an error while updating Login Items: \(error.localizedDescription)"
            }
            alert.addButton(withTitle: "OK")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}
