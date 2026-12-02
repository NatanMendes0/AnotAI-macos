import AppKit
import Combine
import SwiftUI

/// Owns the two nonactivating panels independently of the main window, so
/// recording controls remain available while another app is in front.
@MainActor
final class RecordingOverlayController: NSObject, ObservableObject, NSWindowDelegate {
    private let store: MeetingStore
    private let recorder: RecordingController
    private let settings: AppSettings
    private let presentation = RecordingOverlayPresentation()
    private var subscriptions: Set<AnyCancellable> = []
    private var controlsPanel: RecordingFloatingPanel?
    private var notesPanel: RecordingFloatingPanel?
    private var meetingID: UUID?

    init(store: MeetingStore, recorder: RecordingController, settings: AppSettings) {
        self.store = store
        self.recorder = recorder
        self.settings = settings
        super.init()

        // @Published sends before its value changes. Read state on the next
        // main-actor turn rather than presenting a panel with stale controls.
        recorder.$state.removeDuplicates().sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.synchronize() }
        }.store(in: &subscriptions)
        settings.objectWillChange.sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.synchronize() }
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.keepPanelsOnScreen() }
            }.store(in: &subscriptions)

        let focusNotifications = [
            NSApplication.didBecomeActiveNotification,
            NSApplication.didResignActiveNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification
        ]
        for name in focusNotifications {
            NotificationCenter.default.publisher(for: name)
                .sink { [weak self] _ in
                    Task { @MainActor [weak self] in self?.synchronize() }
                }.store(in: &subscriptions)
        }
    }

    func showControls() {
        guard recorder.isRecording else { return }
        settings.showFloatingRecordingControls = true
        synchronize()
    }

    private var appWindowIsFocused: Bool {
        guard NSApp.isActive, let window = NSApp.keyWindow else { return false }
        return !(window is RecordingFloatingPanel)
    }

    private func synchronize() {
        guard settings.showFloatingRecordingControls, let id = recorder.recordingMeetingID else {
            hideNotes()
            controlsPanel?.orderOut(nil)
            meetingID = nil
            return
        }

        if meetingID != id {
            hideNotes()
            meetingID = id
        }
        if appWindowIsFocused {
            if notesPanel?.isVisible == true { hideNotes() }
            controlsPanel?.orderOut(nil)
            return
        }
        if controlsPanel == nil { createControlsPanel() }
        keepPanelsOnScreen()
        if controlsPanel?.isVisible == false { controlsPanel?.orderFrontRegardless() }
    }

    private func createControlsPanel() {
        let visibleFrame = currentScreenFrame()
        let frame = CGRect(
            x: visibleFrame.maxX - FloatingRecordingLayout.controlsSize.width - 20,
            y: visibleFrame.maxY - FloatingRecordingLayout.controlsSize.height - 20,
            width: FloatingRecordingLayout.controlsSize.width,
            height: FloatingRecordingLayout.controlsSize.height
        )
        let panel = RecordingFloatingPanel(frame: frame, acceptsKeyboard: false)
        panel.title = "Controle de gravação — anotAI"
        panel.identifier = NSUserInterfaceItemIdentifier("recording-controls")
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.delegate = self
        panel.contentView = RecordingPanelHostingView(rootView: FloatingRecordingControls(
            recorder: recorder, settings: settings, presentation: presentation,
            onToggleNotes: { [weak self] in self?.toggleNotes() }
        ))
        if panel.setFrameUsingName("AnotAIRecordingControls") {
            panel.setContentSize(FloatingRecordingLayout.controlsSize)
        }
        panel.setFrameAutosaveName("AnotAIRecordingControls")
        controlsPanel = panel
    }

    private func toggleNotes() {
        if notesPanel?.isVisible == true {
            hideNotes()
        } else {
            showNotes()
        }
    }

    private func showNotes() {
        guard !appWindowIsFocused, let meetingID, recorder.recordingMeetingID == meetingID,
              let controlsPanel, controlsPanel.isVisible else { return }
        let panel: RecordingFloatingPanel
        if let existing = notesPanel {
            panel = existing
        } else {
            panel = RecordingFloatingPanel(
                frame: CGRect(origin: .zero, size: FloatingRecordingLayout.notesSize), acceptsKeyboard: true
            )
            panel.title = "Anotações rápidas — anotAI"
            panel.identifier = NSUserInterfaceItemIdentifier("recording-quick-notes")
            panel.contentMinSize = NSSize(width: 280, height: 180)
            panel.delegate = self
            panel.onCancel = { [weak self] in self?.hideNotes() }
            notesPanel = panel
        }
        panel.contentView = RecordingPanelHostingView(rootView: FloatingRecordingNotes(
            meetingID: meetingID, onClose: { [weak self] in self?.hideNotes() }
        )
            .environmentObject(store)
            .environmentObject(settings)
            .environmentObject(recorder)
        )
        panel.setFrame(FloatingRecordingLayout.notesFrame(
            beside: controlsPanel.frame, size: panel.frame.size, within: screenFrame(for: controlsPanel.frame)
        ), display: true)
        presentation.notesAreVisible = true
        // The nonactivating panel takes keyboard input without bringing the
        // main AnotAI window in front of the user's other app.
        panel.makeKeyAndOrderFront(nil)
    }

    private func hideNotes() {
        if let meetingID { store.flushNotes(for: meetingID) }
        notesPanel?.orderOut(nil)
        presentation.notesAreVisible = false
    }

    private func currentScreenFrame() -> CGRect {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        return screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1024, height: 768)
    }

    private func screenFrame(for frame: CGRect) -> CGRect {
        NSScreen.screens.first { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) }?.visibleFrame
            ?? currentScreenFrame()
    }

    private func keepPanelsOnScreen() {
        guard let controlsPanel else { return }
        controlsPanel.setFrame(FloatingRecordingLayout.clamp(controlsPanel.frame, within: screenFrame(for: controlsPanel.frame)), display: true)
        if let notesPanel, notesPanel.isVisible {
            notesPanel.setFrame(FloatingRecordingLayout.clamp(notesPanel.frame, within: screenFrame(for: notesPanel.frame)), display: true)
        }
    }

    private func positionNotes() {
        guard let controlsPanel, let notesPanel, notesPanel.isVisible else { return }
        notesPanel.setFrame(FloatingRecordingLayout.notesFrame(
            beside: controlsPanel.frame, size: notesPanel.frame.size, within: screenFrame(for: controlsPanel.frame)
        ), display: true)
    }

    func windowDidMove(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === controlsPanel { positionNotes() }
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === notesPanel { hideNotes() }
    }
}

@MainActor
final class RecordingFloatingPanel: NSPanel {
    private let acceptsKeyboard: Bool
    var onCancel: (() -> Void)?

    init(frame: CGRect, acceptsKeyboard: Bool) {
        self.acceptsKeyboard = acceptsKeyboard
        var style: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        if acceptsKeyboard { style.formUnion([.resizable, .closable]) }
        super.init(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = true
        isExcludedFromWindowsMenu = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { acceptsKeyboard }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

enum FloatingRecordingLayout {
    static let controlsSize = CGSize(width: 232, height: 44)
    static let notesSize = CGSize(width: 360, height: 300)

    static func clamp(_ frame: CGRect, within screen: CGRect) -> CGRect {
        let width = min(frame.width, screen.width)
        let height = min(frame.height, screen.height)
        return CGRect(
            x: min(max(frame.minX, screen.minX), screen.maxX - width),
            y: min(max(frame.minY, screen.minY), screen.maxY - height),
            width: width, height: height
        )
    }

    static func notesFrame(beside controls: CGRect, size: CGSize, within screen: CGRect) -> CGRect {
        let below = controls.minY - size.height - 10
        return clamp(CGRect(
            x: controls.midX - size.width / 2,
            y: below >= screen.minY ? below : controls.maxY + 10,
            width: size.width, height: size.height
        ), within: screen)
    }
}

@MainActor
private final class RecordingOverlayPresentation: ObservableObject {
    @Published var notesAreVisible = false
}

private struct FloatingRecordingControls: View {
    @ObservedObject var recorder: RecordingController
    @ObservedObject var settings: AppSettings
    @ObservedObject var presentation: RecordingOverlayPresentation
    let onToggleNotes: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            RecordingDragHandle()
                .frame(width: 16, height: 32)
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                AudioSourceMeter(source: .microphone, history: recorder.audioLevelHistory,
                                 isActive: recorder.isRecording && !recorder.isPaused, compact: true)
                AudioSourceMeter(source: .computer, history: recorder.audioLevelHistory,
                                 isActive: recorder.isRecording && !recorder.isPaused,
                                 isAvailable: recorder.captureSystemAudio, compact: true)
            }
            .padding(.trailing, 4)

            Rectangle()
                .fill(CoastalTheme.separator)
                .frame(width: 1, height: 24)
                .padding(.trailing, 3)
                .accessibilityHidden(true)

            Button {
                Task { await recorder.togglePause() }
            } label: {
                Image(systemName: recorder.isPaused ? "play.fill" : "pause.fill")
                    .frame(width: 32, height: 32)
                    .background(CoastalTheme.surfaceSoft, in: Circle())
            }
            .help(recorder.isPaused ? "Retomar gravação" : "Pausar gravação")
            .accessibilityLabel(recorder.isPaused ? "Retomar gravação" : "Pausar gravação")

            Button {
                Task { await recorder.stop() }
            } label: {
                Image(systemName: "stop.fill")
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(CoastalTheme.dangerAction, in: Circle())
            }
            .help("Parar gravação")
            .accessibilityLabel("Parar gravação")

            Button(action: onToggleNotes) {
                Image(systemName: "square.and.pencil")
                    .frame(width: 32, height: 32)
                    .background(presentation.notesAreVisible ? CoastalTheme.accentSoft : CoastalTheme.surfaceSoft, in: Circle())
            }
            .help(presentation.notesAreVisible ? "Fechar anotações rápidas" : "Abrir anotações rápidas")
            .accessibilityLabel(presentation.notesAreVisible ? "Fechar anotações rápidas" : "Abrir anotações rápidas")
        }
        .font(UIScale.font(size: 13, weight: .semibold, scale: settings.effectiveUIScale))
        .foregroundStyle(CoastalTheme.accent)
        .buttonStyle(.anotaiPlain)
        .disabled(recorder.isChangingCapture)
        .padding(6)
        .frame(width: FloatingRecordingLayout.controlsSize.width, height: FloatingRecordingLayout.controlsSize.height)
        .background(CoastalTheme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(CoastalTheme.border))
        .preferredColorScheme(settings.themeMode.colorScheme)
        .environment(\.uiScale, settings.effectiveUIScale)
    }
}

private struct FloatingRecordingNotes: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var recorder: RecordingController
    let meetingID: UUID
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                RecordingDragHandle().frame(width: 12, height: 32).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Anotações rápidas").anotaiFont(size: 13, weight: .semibold)
                    Text(store.meeting(meetingID)?.title ?? "Reunião em andamento")
                        .anotaiFont(size: 11)
                        .foregroundStyle(CoastalTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark").anotaiFont(size: 11, weight: .semibold)
                        .frame(
                            width: UIScale.dimension(28, scale: settings.effectiveUIScale, min: 24, max: 40),
                            height: UIScale.dimension(28, scale: settings.effectiveUIScale, min: 24, max: 40)
                        )
                }
                .buttonStyle(.anotaiPlain)
                .help("Fechar anotações rápidas")
                .accessibilityLabel("Fechar anotações rápidas")
            }
            .padding(10)
            .background(CoastalTheme.surfaceSoft)
            Divider()
            NotesEditor(meetingID: meetingID, compact: true, focusOnAppear: true, placeholder: "Anote tópicos, ideias e decisões da reunião…")
                .disabled(!store.canWrite || recorder.recordingMeetingID != meetingID)
            Divider()
            Text("Salvo automaticamente na reunião")
                .anotaiFont(size: 10.5)
                .foregroundStyle(CoastalTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
        }
        .foregroundStyle(CoastalTheme.text)
        .background(CoastalTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(CoastalTheme.border))
        .preferredColorScheme(settings.themeMode.colorScheme)
        .environment(\.uiScale, settings.effectiveUIScale)
    }
}

private final class RecordingPanelHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct RecordingDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = DragView()
        view.toolTip = "Arraste para mover"
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.secondaryLabelColor.withAlphaComponent(0.6).setFill()
            for x in [bounds.midX - 2.5, bounds.midX + 2.5] {
                for y in [bounds.midY - 5, bounds.midY, bounds.midY + 5] {
                    NSBezierPath(ovalIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)).fill()
                }
            }
        }
    }
}
