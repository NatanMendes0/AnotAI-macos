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
}

/// The artwork is shared with the Dock and Finder icon.
struct BrandIcon: View {
    var size: CGFloat = 28
    @Environment(\.uiScale) private var uiScale
    var body: some View {
        Image(nsImage: BrandAssets.icon).resizable().interpolation(.high).scaledToFit()
            .frame(width: size * uiScale, height: size * uiScale).accessibilityHidden(true)
    }
}
