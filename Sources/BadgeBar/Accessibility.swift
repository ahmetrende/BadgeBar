import AppKit
import ApplicationServices

/// Thin wrapper around the Accessibility trust check. Reading the Dock's
/// badge labels requires the user to grant Accessibility permission in
/// System Settings → Privacy & Security → Accessibility.
enum Accessibility {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Triggers the system prompt that deep-links the user to the
    /// Accessibility permission pane.
    static func prompt() {
        // The literal value of `kAXTrustedCheckOptionPrompt`. That constant is
        // imported as a mutable global, which Swift 6 rejects as not
        // concurrency-safe.
        let key = "AXTrustedCheckOptionPrompt"
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Opens System Settings → Privacy & Security → Accessibility.
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
