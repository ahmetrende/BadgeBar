import AppKit

/// Checks GitHub Releases for a newer version. No dependency, no background
/// polling — only runs when the user picks "Check for Updates…".
enum UpdateChecker {
    struct Result {
        let current: String
        let latest: String
        let hasUpdate: Bool
        let url: URL
    }

    private static let releasesURL = URL(string: "https://github.com/ahmetrende/BadgeBar/releases/latest")!
    private static let apiURL = URL(string: "https://api.github.com/repos/ahmetrende/BadgeBar/releases/latest")!

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static func check() async -> Result? {
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 10

        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String
        else { return nil }

        let latest = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let page = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesURL
        return Result(current: currentVersion,
                      latest: latest,
                      hasUpdate: isNewer(latest, than: currentVersion),
                      url: page)
    }

    /// Checks GitHub, then shows the result in a modal alert. Shared by the
    /// menu-bar menus and the Settings window.
    @MainActor
    static func checkAndPresent() {
        Task { @MainActor in
            present(await check())
        }
    }

    @MainActor
    private static func present(_ result: Result?) {
        NSApp.activate()
        let alert = NSAlert()
        // The check waits on the network, so the user may be in another app
        // by now and macOS may decline our activation. Float the alert so it
        // is never hidden behind other windows.
        alert.window.level = .floating

        guard let result else {
            alert.messageText = L.t("Couldn't check for updates")
            alert.informativeText = L.t("Please try again later.")
            alert.addButton(withTitle: L.t("OK"))
            alert.runModal()
            return
        }

        if result.hasUpdate {
            alert.messageText = L.t("Update available")
            alert.informativeText = "BadgeBar \(result.latest)  (\(result.current))"
            alert.addButton(withTitle: L.t("Download"))
            alert.addButton(withTitle: L.t("Later"))
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(result.url)
            }
        } else {
            alert.messageText = L.t("You're up to date")
            alert.informativeText = L.t("BadgeBar %@ is the latest version.", result.current)
            alert.addButton(withTitle: L.t("OK"))
            alert.runModal()
        }
    }

    /// Compares dotted numeric versions (e.g. "1.0.10" > "1.0.9").
    static func isNewer(_ candidate: String, than base: String) -> Bool {
        let a = numericParts(candidate)
        let b = numericParts(base)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func numericParts(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
    }
}
