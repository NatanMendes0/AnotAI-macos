import AppKit

struct IconBuildError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

func pngData(for image: NSImage, size: Int) throws -> Data {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw IconBuildError(message: "Could not allocate the \(size) px icon.")
    }

    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    context.imageInterpolation = .high

    let bounds = NSRect(x: 0, y: 0, width: size, height: size)
    NSColor.clear.setFill()
    bounds.fill(using: .copy)
    image.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw IconBuildError(message: "Could not encode the \(size) px icon.")
    }
    return png
}

func buildIcon() throws {
    let fm = FileManager.default
    let support = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Support", isDirectory: true)
    // Reviewed macOS pre-Tahoe export from Icon Composer. Its native mask and
    // Dock margin are already included; do not add another mask or padding.
    let source = support.appendingPathComponent("AppIcon.png")
    guard let image = NSImage(contentsOf: source), image.size == NSSize(width: 1024, height: 1024) else {
        throw IconBuildError(message: "Expected a 1024 × 1024 PNG at \(source.path).")
    }

    let work = fm.temporaryDirectory.appendingPathComponent("anotai-icon-\(UUID().uuidString)", isDirectory: true)
    let iconset = work.appendingPathComponent("AnotAI.iconset", isDirectory: true)
    try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: work) }

    var rasters: [Int: Data] = [:]
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let size = points * scale
            let png = try rasters[size] ?? pngData(for: image, size: size)
            rasters[size] = png
            let suffix = scale == 1 ? "" : "@2x"
            try png.write(to: iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
        }
    }

    let output = work.appendingPathComponent("AppIcon.icns")
    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
    try iconutil.run()
    iconutil.waitUntilExit()
    guard iconutil.terminationStatus == 0 else {
        throw IconBuildError(message: "iconutil failed with status \(iconutil.terminationStatus).")
    }

    try Data(contentsOf: output).write(to: support.appendingPathComponent("AppIcon.icns"), options: .atomic)
}

do {
    try buildIcon()
} catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(EXIT_FAILURE)
}
