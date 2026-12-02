import SwiftUI
import AppKit

enum BrandAssets {
    static let icon: NSImage = {
        let bundled = Bundle.main.url(forResource: "AppIcon", withExtension: "png")
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Support/AppIcon.png")
        return NSImage(contentsOf: bundled ?? source) ?? NSImage(size: NSSize(width: 1024, height: 1024))
    }()

    private static let iconRasters: NSCache<NSNumber, CGImage> = {
        let cache = NSCache<NSNumber, CGImage>()
        cache.countLimit = 32
        return cache
    }()

    static func raster(pixelSize: Int) -> CGImage? {
        let key = NSNumber(value: pixelSize)
        if let cached = iconRasters.object(forKey: key) { return cached }
        guard var image = icon.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }

        // Prefilter large reductions so thin details do not disappear between samples.
        while image.width != pixelSize {
            let nextSize = max(pixelSize, image.width / 2)
            guard let context = CGContext(
                data: nil, width: nextSize, height: nextSize, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: nextSize, height: nextSize))
            guard let resized = context.makeImage() else { return nil }
            image = resized
        }
        iconRasters.setObject(image, forKey: key)
        return image
    }
}

/// The artwork is shared with the Dock and Finder icon.
struct BrandIcon: View {
    var size: CGFloat = 28
    @Environment(\.uiScale) private var uiScale
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let pixels = max(1, Int((size * uiScale * displayScale).rounded()))
        let image = BrandAssets.raster(pixelSize: pixels)
            .map { Image(decorative: $0, scale: displayScale) } ?? Image(nsImage: BrandAssets.icon)
        image.resizable().interpolation(.high).scaledToFit()
            .frame(width: CGFloat(pixels) / displayScale, height: CGFloat(pixels) / displayScale)
            .accessibilityHidden(true)
    }
}
