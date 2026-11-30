import Testing
import Foundation
import SwiftUI
import AppKit
@testable import AnotAI

@Suite(.serialized)
struct UIScaleTests {
    private func withCleanUIScale(_ body: () async throws -> Void) async throws {
        let store = Bundle.main.bundleIdentifier == AppVersion.bundleID
            ? UserDefaults.standard
            : (UserDefaults(suiteName: AppVersion.bundleID) ?? .standard)
        let previous = store.object(forKey: "uiScale")
        store.removeObject(forKey: "uiScale")
        defer {
            if let previous {
                store.set(previous, forKey: "uiScale")
            } else {
                store.removeObject(forKey: "uiScale")
            }
        }
        try await body()
    }

    @Test func appZoomClampAndStepping() {
        #expect(AppZoom.clamp(.nan) == 1.0)
        #expect(AppZoom.clamp(.infinity) == 1.0)
        #expect(AppZoom.clamp(0.1) == 0.85)
        #expect(AppZoom.clamp(4.0) == 2.00)
        #expect(AppZoom.clamp(1.25) == 1.25)

        #expect(AppZoom.nextZoomIn(from: 1.0) == 1.10)
        #expect(AppZoom.nextZoomIn(from: 1.15) == 1.25)
        #expect(AppZoom.nextZoomIn(from: 2.00) == 2.00)

        #expect(AppZoom.nextZoomOut(from: 1.0) == 0.90)
        #expect(AppZoom.nextZoomOut(from: 1.15) == 1.10)
        #expect(AppZoom.nextZoomOut(from: 0.85) == 0.85)

        #expect(AppZoom.isDefault(1.0))
        #expect(!AppZoom.isDefault(1.10))
        #expect(AppZoom.percentageLabel(for: 1.25) == "125%")
    }

    @Test func appSettingsZoomPersistsAndResets() async throws {
        try await withCleanUIScale {
            await MainActor.run {
                let settings = AppSettings()
                #expect(settings.effectiveUIScale == 1.0)
                #expect(settings.isDefaultZoom)
                #expect(settings.canZoomIn)
                #expect(settings.canZoomOut)

                settings.zoomIn()
                #expect(settings.effectiveUIScale == 1.10)
                #expect(!settings.isDefaultZoom)

                settings.setZoom(2.00)
                #expect(!settings.canZoomIn)
                #expect(settings.canZoomOut)
                settings.zoomIn()
                #expect(settings.effectiveUIScale == 2.00)

                settings.resetZoom()
                #expect(settings.effectiveUIScale == 1.0)
                #expect(settings.isDefaultZoom)

                settings.setZoom(0.85)
                #expect(!settings.canZoomOut)
                settings.zoomOut()
                #expect(settings.effectiveUIScale == 0.85)

                settings.setZoom(1.40)
                let reloaded = AppSettings()
                #expect(reloaded.effectiveUIScale == 1.40)
                #expect(reloaded.zoomPercentageLabel == "140%")
            }
        }
    }

    @Test func uiScaleSizingRespectsBoundsAndRounding() {
        #expect(UIScale.size(14, scale: 1.0) == 14)
        #expect(UIScale.size(14, scale: 1.5) == 21)
        #expect(UIScale.size(13, scale: 2.0) == 26)
        #expect(UIScale.size(12, scale: .nan) == 12)
        #expect(UIScale.dimension(226, scale: 2.0, min: 210, max: 360) == 360)
        #expect(UIScale.dimension(226, scale: 0.85, min: 210, max: 360) == 210)
    }

    @Test func zoomShortcutMatcherHandlesEqualsPlusMinusZero() {
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "=", modifiers: [.command], isNonActivatingPanel: false) == .zoomIn)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "+", modifiers: [.command, .shift], isNonActivatingPanel: false) == nil)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "+", modifiers: [.command, .shift], isNonActivatingPanel: true) == .zoomIn)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "=", modifiers: [.command], isNonActivatingPanel: true) == .zoomIn)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "-", modifiers: [.command], isNonActivatingPanel: false) == nil)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "-", modifiers: [.command], isNonActivatingPanel: true) == .zoomOut)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "0", modifiers: [.command], isNonActivatingPanel: false) == nil)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "0", modifiers: [.command], isNonActivatingPanel: true) == .reset)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "=", modifiers: [.command, .option], isNonActivatingPanel: false) == nil)
        #expect(ZoomShortcutMatcher.action(forCharactersIgnoringModifiers: "=", modifiers: [], isNonActivatingPanel: true) == nil)
    }

    @Test func meetingSplitViewInspectorLimitsNeverInvert() {
        for scale in [0.85, 1.0, 1.5, 2.0] {
            for width: CGFloat in [960, 600, 200] {
                let limits = MeetingSplitView<EmptyView, EmptyView>.inspectorLimits(
                    totalWidth: width,
                    dividerWidth: 12,
                    scale: scale
                )
                #expect(limits.lowerBound >= 0)
                #expect(limits.lowerBound <= limits.upperBound)
            }
        }
    }

    @Test func settingsWindowSizingClampsToVisibleScreen() {
        let largeScreen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let normalSize = SettingsWindowSizing.dimensions(scale: 1.0, visibleFrame: largeScreen)
        #expect(normalSize == CGSize(width: 760, height: 580))

        let smallScreen = CGRect(x: 0, y: 0, width: 1280, height: 720)
        let zoomedSize = SettingsWindowSizing.dimensions(scale: 2.0, visibleFrame: smallScreen)
        #expect(zoomedSize.width <= 1280 * 0.92 + 0.5)
        #expect(zoomedSize.height <= 720 * 0.92 + 0.5)
        #expect(zoomedSize.width >= 760)
        #expect(zoomedSize.height >= 580)
    }

    @Test func meetingSplitViewInspectorLimitsNeverStarveAtDoubleScale() {
        let minWinLimits = MeetingSplitView<EmptyView, EmptyView>.inspectorLimits(
            totalWidth: 570,
            dividerWidth: 12,
            scale: 2.0
        )
        #expect(minWinLimits.lowerBound < minWinLimits.upperBound)
        #expect(minWinLimits.upperBound >= 250)

        let defaultWinLimits = MeetingSplitView<EmptyView, EmptyView>.inspectorLimits(
            totalWidth: 790,
            dividerWidth: 12,
            scale: 2.0
        )
        #expect(defaultWinLimits.lowerBound < defaultWinLimits.upperBound)
        #expect(defaultWinLimits.upperBound >= 380)
    }

    @Test func libraryLocationFormFitsWithinMinimumWindowHeightAtDoubleScale() async {
        await MainActor.run {
            let tmpDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("anotai-uiscale-test-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: tmpDir) }
            let store = MeetingStore(baseDir: tmpDir)
            let recorder = RecordingController(store: store, settings: AppSettings())
            let library = LibraryController(store: store, recorder: recorder)

            let view = LibraryLocationForm(
                mode: .onboarding,
                initial: .suggested(),
                source: LibrarySource(root: tmpDir),
                close: {}
            )
            .environmentObject(library)
            .environmentObject(store)
            .environment(\.uiScale, 2.0)

            let controller = NSHostingController(rootView: view)
            let fitted = controller.sizeThatFits(in: CGSize(width: 720, height: 620))
            #expect(fitted.height <= 620)
            #expect(fitted.height >= 200)
        }
    }
}
