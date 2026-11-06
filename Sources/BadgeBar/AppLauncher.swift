import AppKit

/// Shared app open/activate logic used by both the menu-bar items and the
/// floating alert.
@MainActor
enum AppLauncher {
    /// The pending Launch Services fallback from the last `activate`, if any.
    private static var pendingFallback: Task<Void, Never>?

    /// Toggle: if the app is frontmost, hide it; otherwise bring it forward
    /// (launching if needed).
    static func toggle(bundleId: String) {
        if let running = runningApp(bundleId), running.isActive {
            // A quick second click hides the app: drop the fallback from the
            // first click, or it would show the app again.
            pendingFallback?.cancel()
            pendingFallback = nil
            running.hide()
            return
        }
        activate(bundleId: bundleId)
    }

    /// Always bring the app to the front (launching if needed). Used when the
    /// user clicks a floating alert.
    ///
    /// macOS 14+ uses cooperative activation: an app that is not active (we
    /// are a background agent) may have its `activate()` request declined. So
    /// we first yield our activation to the target, then ask it to activate,
    /// and if it still is not frontmost shortly after, fall back to a Launch
    /// Services open — the same path a Dock click takes.
    static func activate(bundleId: String) {
        pendingFallback?.cancel()
        pendingFallback = nil
        guard let running = runningApp(bundleId) else {
            launch(bundleId)
            return
        }
        running.unhide()
        NSApp.yieldActivation(to: running)
        running.activate()

        pendingFallback = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            // `try?` swallows the cancellation error, so check explicitly.
            guard !Task.isCancelled,
                  !running.isTerminated, !running.isHidden, !running.isActive
            else { return }
            launch(bundleId)
        }
    }

    private static func runningApp(_ bundleId: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
            .first { !$0.isTerminated }
    }

    private static func launch(_ bundleId: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
