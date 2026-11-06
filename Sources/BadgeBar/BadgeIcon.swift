import AppKit

/// Renders a monitored app's icon with a red unread badge overlaid, sized for
/// the menu bar. The canvas widens to fit the badge so multi-digit counts
/// (e.g. "128") are never clipped.
///
/// Each image carries a 1x and a 2x bitmap, drawn once when it is made, and
/// AppKit picks the one matching each display. A `lockFocus` image is a single
/// bitmap at the scale current when it was made, which looks soft on a display
/// with a different scale (e.g. Retina laptop + 1x external monitor). Drawing
/// eagerly (not with a lazy drawing handler) keeps all drawing on the main
/// actor: a drawing handler may run on whatever thread the image is drawn on.
@MainActor
enum BadgeIcon {
    private static let iconSize: CGFloat = 18

    static func render(appIcon: NSImage, badge: String?, showsCount: Bool, dimWhenEmpty: Bool = false) -> NSImage {
        guard let badge, !badge.isEmpty else {
            return iconOnly(appIcon, dimmed: dimWhenEmpty)
        }
        guard showsCount else {
            return iconWithDot(appIcon)
        }

        let font = NSFont.systemFont(ofSize: 9, weight: .bold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
        ]
        let string = NSAttributedString(string: badge, attributes: attributes)
        let textSize = string.size()

        let badgeHeight = textSize.height + 2
        let badgeWidth = max(badgeHeight, textSize.width + 6)

        // Let the badge overflow the icon's right edge, and widen the canvas so
        // it isn't clipped by the status item.
        let overflow = max(0, badgeWidth - iconSize * 0.55)
        let canvas = NSSize(width: iconSize + overflow, height: iconSize)

        let badgeRect = NSRect(
            x: canvas.width - badgeWidth,
            y: canvas.height - badgeHeight,
            width: badgeWidth,
            height: badgeHeight
        )
        let textRect = NSRect(
            x: badgeRect.minX + (badgeWidth - textSize.width) / 2,
            y: badgeRect.minY + (badgeHeight - textSize.height) / 2,
            width: textSize.width,
            height: textSize.height
        )

        return makeImage(size: canvas) {
            appIcon.draw(in: NSRect(x: 0, y: 0, width: iconSize, height: iconSize),
                         from: .zero,
                         operation: .sourceOver,
                         fraction: 1.0)
            NSColor.systemRed.setFill()
            NSBezierPath(roundedRect: badgeRect, xRadius: badgeHeight / 2, yRadius: badgeHeight / 2).fill()
            string.draw(in: textRect)
        }
    }

    /// Icon with a small red dot in the corner — used when the count is hidden
    /// but a notification is present.
    private static func iconWithDot(_ appIcon: NSImage) -> NSImage {
        let size = NSSize(width: iconSize, height: iconSize)
        let diameter = iconSize * 0.42
        let dotRect = NSRect(x: size.width - diameter,
                             y: size.height - diameter,
                             width: diameter,
                             height: diameter)

        return makeImage(size: size) {
            appIcon.draw(in: NSRect(origin: .zero, size: size),
                         from: .zero,
                         operation: .sourceOver,
                         fraction: 1.0)
            NSColor.white.setFill()
            NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.2, dy: -1.2)).fill()
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
        }
    }

    private static func iconOnly(_ appIcon: NSImage, dimmed: Bool = false) -> NSImage {
        let size = NSSize(width: iconSize, height: iconSize)
        return makeImage(size: size) {
            appIcon.draw(in: NSRect(origin: .zero, size: size),
                         from: .zero,
                         operation: .sourceOver,
                         fraction: dimmed ? 0.35 : 1.0)
        }
    }

    /// Mac displays are 1x or 2x.
    private static let scales: [CGFloat] = [1, 2]

    /// A non-template image with one bitmap per display scale, each filled by
    /// running `draw` in a context of `size` points.
    private static func makeImage(size: NSSize, draw: () -> Void) -> NSImage {
        let image = NSImage(size: size)
        for scale in scales {
            guard let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int((size.width * scale).rounded(.up)),
                pixelsHigh: Int((size.height * scale).rounded(.up)),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            else { continue }
            // Set the point size BEFORE making the context: the context takes
            // its scale (pixels per point) from the rep when it is created.
            rep.size = size
            guard let context = NSGraphicsContext(bitmapImageRep: rep) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            draw()
            context.flushGraphics()
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(rep)
        }
        image.isTemplate = false
        return image
    }
}
