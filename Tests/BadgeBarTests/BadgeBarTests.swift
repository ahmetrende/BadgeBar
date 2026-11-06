import AppKit
import Foundation
import Testing
@testable import BadgeBar

// Swift Testing (not XCTest): it ships with the Command Line Tools, so
// `swift test` runs on a machine without Xcode as well as in CI.

// MARK: - New-message detection

@Suite("New-message detection")
struct NewMessageTests {
    @Test func appearanceFires() {
        #expect(BadgeMonitor.isNewMessage(old: "", new: "1"))
        #expect(BadgeMonitor.isNewMessage(old: "", new: "12"))
    }

    @Test func numericIncreaseFires() {
        #expect(BadgeMonitor.isNewMessage(old: "2", new: "5"))
        #expect(BadgeMonitor.isNewMessage(old: "5", new: "9+"))   // 5 -> 9
        #expect(BadgeMonitor.isNewMessage(old: "9", new: "10"))
    }

    @Test func decreaseOrSameDoesNotFire() {
        #expect(!BadgeMonitor.isNewMessage(old: "5", new: "2"))
        #expect(!BadgeMonitor.isNewMessage(old: "3", new: "3"))
        #expect(!BadgeMonitor.isNewMessage(old: "1", new: ""))    // cleared
    }

    @Test func nonNumericChangeFires() {
        #expect(BadgeMonitor.isNewMessage(old: "A", new: "B"))
        #expect(!BadgeMonitor.isNewMessage(old: "A", new: "A"))
    }
}

// MARK: - Version comparison

@Test func versionComparison() {
    #expect(UpdateChecker.isNewer("1.0.2", than: "1.0.1"))
    #expect(UpdateChecker.isNewer("1.1.0", than: "1.0.9"))
    #expect(UpdateChecker.isNewer("1.0.10", than: "1.0.9"))
    #expect(!UpdateChecker.isNewer("1.0.1", than: "1.0.1"))
    #expect(!UpdateChecker.isNewer("1.0.0", than: "1.0.1"))
    #expect(!UpdateChecker.isNewer("1.0", than: "1.0.0"))
}

// MARK: - MonitoredApp overrides & persistence

@Suite("MonitoredApp")
struct MonitoredAppTests {
    @Test func overrideDefaults() {
        let app = MonitoredApp(bundleId: "a", name: "A", titles: ["A"])
        #expect(app.showCountOverride == nil)
        #expect(app.alertOverride == nil)
        #expect(app.showsCount(default: true))
        #expect(!app.showsCount(default: false))
    }

    @Test func overrideWins() {
        var app = MonitoredApp(bundleId: "a", name: "A", titles: ["A"])
        app.showCountOverride = false
        #expect(!app.showsCount(default: true))
        app.alertOverride = true
        #expect(app.alerts(default: false))
    }

    @Test func decodesLegacyJSONWithoutOverrides() throws {
        let json = Data(#"{"bundleId":"x","name":"X","titles":["X"]}"#.utf8)
        let app = try JSONDecoder().decode(MonitoredApp.self, from: json)
        #expect(app.bundleId == "x")
        #expect(app.titles == ["X"])
        #expect(app.showCountOverride == nil)
        #expect(app.alertOverride == nil)
    }
}

// MARK: - Badge icon rendering

@MainActor
@Suite("Badge icon")
struct BadgeIconTests {
    /// A plain grey square standing in for an app icon.
    private func fakeIcon() -> NSImage {
        NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor.gray.setFill()
            rect.fill()
            return true
        }
    }

    /// Draws `image` into a bitmap at `scale` and returns the bitmap.
    private func rasterize(_ image: NSImage, scale: CGFloat) throws -> NSBitmapImageRep {
        let width = Int(image.size.width * scale)
        let height = Int(image.size.height * scale)
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = image.size   // points; the pixel size sets the scale
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    @Test func plainIconIsMenuBarSized() {
        let image = BadgeIcon.render(appIcon: fakeIcon(), badge: nil, showsCount: true)
        #expect(image.size == NSSize(width: 18, height: 18))
        #expect(!image.isTemplate)
    }

    @Test func carriesOneBitmapPerDisplayScale() {
        let image = BadgeIcon.render(appIcon: fakeIcon(), badge: "3", showsCount: true)
        let widths = image.representations.map(\.pixelsWide).sorted()
        #expect(widths.count == 2)
        #expect(widths.last == Int((image.size.width * 2).rounded(.up)))
        #expect(image.representations.allSatisfy { $0 is NSBitmapImageRep })
    }

    @Test func wideBadgeWidensCanvas() {
        let one = BadgeIcon.render(appIcon: fakeIcon(), badge: "1", showsCount: true)
        let many = BadgeIcon.render(appIcon: fakeIcon(), badge: "128", showsCount: true)
        #expect(many.size.width > one.size.width)
        #expect(many.size.height == 18)
    }

    @Test(arguments: [1.0, 2.0])
    func badgeIsDrawnAtEveryScale(scale: CGFloat) throws {
        let image = BadgeIcon.render(appIcon: fakeIcon(), badge: "3", showsCount: true)
        let rep = try rasterize(image, scale: scale)
        #expect(rep.pixelsWide == Int(image.size.width * scale))

        // The badge sits in the top-right corner; its fill must be red there.
        // (Bitmap row 0 is the top row.)
        let color = try #require(rep.colorAt(x: rep.pixelsWide - Int(2 * scale), y: Int(4 * scale)))
        let rgb = try #require(color.usingColorSpace(.deviceRGB))
        #expect(rgb.redComponent > 0.7)
        #expect(rgb.greenComponent < 0.5)
    }

    @Test func hiddenCountShowsDotNotNumber() throws {
        let image = BadgeIcon.render(appIcon: fakeIcon(), badge: "128", showsCount: false)
        #expect(image.size == NSSize(width: 18, height: 18))   // dot does not widen
        let rep = try rasterize(image, scale: 2)
        let color = try #require(rep.colorAt(x: rep.pixelsWide - 8, y: 8))
        let rgb = try #require(color.usingColorSpace(.deviceRGB))
        #expect(rgb.redComponent > 0.7)
    }
}
