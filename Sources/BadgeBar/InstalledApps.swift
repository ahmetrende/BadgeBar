import AppKit

/// One installed application, as shown in the picker.
struct AppInfo: Identifiable, Hashable {
    let bundleId: String
    let path: String
    let name: String

    var id: String { bundleId }

    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    /// The candidate strings a Dock tile might use as its `AXTitle`, in
    /// priority order (display name first). Deduped while preserving order so
    /// tile matching is deterministic across launches.
    var dockTitles: [String] {
        var titles = [name]
        if let bundle = Bundle(path: path) {
            for key in ["CFBundleDisplayName", "CFBundleName"] {
                if let value = bundle.object(forInfoDictionaryKey: key) as? String {
                    titles.append(value)
                }
            }
        }
        var seen = Set<String>()
        return titles.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    func toMonitored() -> MonitoredApp {
        MonitoredApp(bundleId: bundleId, name: name, titles: dockTitles)
    }
}

/// Discovers installed applications via Spotlight metadata.
/// An `ObservableObject` (not `@Observable`) so the settings view can own it
/// with `@StateObject` — see `StateBox` in SettingsView.swift for why.
@MainActor
final class InstalledApps: ObservableObject {
    @Published private(set) var apps: [AppInfo] = []

    // `nonisolated(unsafe)` so `deinit` (not main-actor isolated under Swift 6)
    // can stop a query that is still gathering. Safe in practice: SwiftUI
    // releases this `@StateObject` on the main thread, where the query started.
    nonisolated(unsafe) private let query = NSMetadataQuery()

    deinit {
        query.stop()
    }

    func load() {
        guard !query.isStarted else { return }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(queryFinished(_:)),
            name: .NSMetadataQueryDidFinishGathering,
            object: query
        )
        query.predicate = NSPredicate(format: "kMDItemContentType == 'com.apple.application-bundle'")
        query.start()
    }

    @objc private func queryFinished(_ notification: Notification) {
        var byBundle: [String: AppInfo] = [:]
        for case let item as NSMetadataItem in query.results {
            guard let bundleId = item.value(forAttribute: kMDItemCFBundleIdentifier as String) as? String,
                  let path = item.value(forAttribute: kMDItemPath as String) as? String,
                  let name = item.value(forAttribute: kMDItemDisplayName as String) as? String
            else { continue }

            byBundle[bundleId] = AppInfo(
                bundleId: bundleId,
                path: path,
                name: name.replacingOccurrences(of: ".app", with: "")
            )
        }
        apps = Array(byBundle.values)
        query.stop()
    }
}
