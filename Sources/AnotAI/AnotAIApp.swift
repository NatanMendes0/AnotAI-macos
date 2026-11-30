import SwiftUI
import AppKit

@main
struct AnotAIApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store: MeetingStore
    @StateObject private var settings: AppSettings
    @StateObject private var recorder: RecordingController
    @StateObject private var library: LibraryController
    @StateObject private var updateChecker = UpdateChecker()
    @StateObject private var templateStore = TemplateStore.shared
    @StateObject private var mcpManager: MCPServerManager
    @StateObject private var recordingOverlay: RecordingOverlayController
    @State private var selectedMeetingID: UUID?

    init() {
        // Hidden CLI entry points for headless verification (--selftest, --transcribe, etc.).
        if AnotAICLI.runIfNeeded() {
            exit(0)
        }
        let settings = AppSettings()
        let store = MeetingStore(openImmediately: false)
        let recorder = RecordingController(store: store, settings: settings)
        let library = LibraryController(store: store, recorder: recorder)
        let mcp = MCPServerManager(store: store, settings: settings, recorder: recorder)
        let recordingOverlay = RecordingOverlayController(store: store, recorder: recorder, settings: settings)
        _settings = StateObject(wrappedValue: settings)
        _store = StateObject(wrappedValue: store)
        _recorder = StateObject(wrappedValue: recorder)
        _library = StateObject(wrappedValue: library)
        _mcpManager = StateObject(wrappedValue: mcp)
        _recordingOverlay = StateObject(wrappedValue: recordingOverlay)
        _selectedMeetingID = State(initialValue: store.meetings.first?.id)
    }

    var body: some Scene {
        Window("AnotAI v\(AppVersion.current)", id: "main") {
            Group {
                if library.needsOnboarding {
                    WelcomeFlowView()
                } else if library.accessError != nil {
                    LibraryRecoveryView()
                } else {
                    ContentView(selectedMeetingID: $selectedMeetingID)
                        .disabled(store.isChanging)
                }
            }
                .environmentObject(store)
                .environmentObject(library)
                .environmentObject(settings)
                .environmentObject(recorder)
                .environmentObject(updateChecker)
                .environmentObject(templateStore)
                .environmentObject(mcpManager)
                .buttonStyle(.anotaiStandard)
                .preferredColorScheme(settings.themeMode.colorScheme)
                .frame(minWidth: 960, minHeight: 620)
                .background(WindowRegistration())
                .onAppear {
                    updateChecker.checkOnLaunch()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    library.refresh()
                }
                .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
                    library.refresh()
                }
                .onChange(of: store.baseDir) { _, _ in
                    if store.meeting(selectedMeetingID) == nil { selectedMeetingID = store.meetings.first?.id }
                }
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .appSettings) {
                SettingsShortcutButton()
            }
            CommandGroup(replacing: .newItem) {
                Button("Nova reunião (gravar)") {
                    Task {
                        await recorder.startNewMeeting()
                        if let id = recorder.recordingMeetingID {
                            selectedMeetingID = id
                        }
                    }
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!store.canWrite || recorder.isRecording || recorder.isChangingCapture)

                Button(recorder.isPaused ? "Retomar gravação" : "Pausar gravação") {
                    Task { await recorder.togglePause() }
                }
                .disabled(!recorder.isRecording || recorder.isChangingCapture)

                Button("Parar gravação") {
                    Task { await recorder.stop() }
                }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!recorder.isRecording || recorder.isChangingCapture)
            }
        }

        Window("Configurações — AnotAI", id: "settings") {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(library)
                .environmentObject(recorder)
                .environmentObject(updateChecker)
                .environmentObject(templateStore)
                .environmentObject(mcpManager)
                .buttonStyle(.anotaiStandard)
                .preferredColorScheme(settings.themeMode.colorScheme)
        }
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuBarMenu(selectedMeetingID: $selectedMeetingID, onShowFloatingControls: {
                recordingOverlay.showControls()
            })
                .environmentObject(store)
                .environmentObject(recorder)
        } label: {
            Image(systemName: recorder.isPaused ? "pause.circle.fill" : recorder.isRecording ? "record.circle.fill" : "waveform.circle")
        }
    }
}

private struct WindowRegistration: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear.onAppear {
            AppDelegate.openMainWindowHandler = { [openWindow] in openWindow(id: "main") }
            AppDelegate.openSettingsWindowHandler = { [openWindow] in openWindow(id: "settings") }
        }
    }
}

private struct SettingsShortcutButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Configurações…") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "settings")
        }
        .keyboardShortcut(",", modifiers: .command)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var openMainWindowHandler: (() -> Void)?
    static var openSettingsWindowHandler: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let hasMainVisible = NSApp.windows.contains {
            $0.isVisible && $0.title.hasPrefix("AnotAI")
        }
        if !flag || !hasMainVisible {
            Self.openMainWindowHandler?()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        RecordingController.shared?.store.flushNotes()
        RecordingController.shared?.emergencyStop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

struct MenuBarMenu: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var recorder: RecordingController
    @Environment(\.openWindow) private var openWindow
    @Binding var selectedMeetingID: UUID?
    var onShowFloatingControls: () -> Void = {}

    var body: some View {
        if recorder.isRecording {
            Text(recorder.isPaused ? "Gravação em pausa" : "Gravando…")
            Button(recorder.isPaused ? "Retomar gravação" : "Pausar gravação") {
                Task { await recorder.togglePause() }
            }
            .disabled(recorder.isChangingCapture)
            Button("Parar gravação") {
                Task { await recorder.stop() }
            }
            .disabled(recorder.isChangingCapture)
            Button("Mostrar controle flutuante", action: onShowFloatingControls)
        } else {
            Button("Iniciar gravação") {
                Task {
                    await recorder.startNewMeeting()
                    if let id = recorder.recordingMeetingID { selectedMeetingID = id }
                }
            }
            .disabled(!store.canWrite || recorder.isChangingCapture)
        }
        Divider()
        Button("Abrir AnotAI") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        }
        Button("Configurações…") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "settings")
        }
        Divider()
        Button("Encerrar AnotAI") {
            NSApp.terminate(nil)
        }
    }
}
