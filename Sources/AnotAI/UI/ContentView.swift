import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var recorder: RecordingController
    @EnvironmentObject private var updateChecker: UpdateChecker
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale
    @Binding var selectedMeetingID: UUID?

    @State private var searchText = ""
    @State private var showingAssistant = false
    @StateObject private var assistantConversations = AssistantConversationStore()
    @State private var showSetup = false
    @State private var showInspector = true
    @State private var inspectorWidth: CGFloat?

    private var activeMeetingID: UUID? { store.meeting(selectedMeetingID)?.id }

    var body: some View {
        ZStack {
            HStack(alignment: .top, spacing: 12) {
                SidebarView(
                    selectedMeetingID: $selectedMeetingID,
                    showingAssistant: $showingAssistant,
                    searchText: $searchText,
                    onOpenSetup: { showSetup = true }
                )
                .frame(width: UIScale.dimension(226, scale: uiScale, min: 205, max: 350))
                .frame(maxHeight: .infinity)
                .anotaiPanel()

                VStack(spacing: 12) {
                    if let update = updateChecker.availableUpdate, !updateChecker.bannerDismissed {
                        UpdateCornerBanner(
                            info: update,
                            installPhase: updateChecker.installPhase,
                            errorMessage: updateChecker.errorMessage,
                            isRecording: recorder.isRecording || recorder.isChangingCapture,
                            onInstall: {
                                updateChecker.installUpdate(
                                    isRecording: recorder.isRecording || recorder.isChangingCapture
                                )
                            },
                            onOpenUpdates: {
                                UserDefaults.standard.set("updates", forKey: "settingsSelectedTab")
                                NSApp.activate(ignoringOtherApps: true)
                                openWindow(id: "settings")
                            },
                            onDismiss: { updateChecker.bannerDismissed = true }
                        )
                        .anotaiPanel()
                        .transition(.opacity)
                    }

                    if recorder.isRecording {
                        VStack(spacing: 0) {
                            RecordBar()
                            if let consent = consentNoticeText {
                                Divider()
                                Label(consent, systemImage: "info.circle")
                                    .anotaiFont(size: 11)
                                    .foregroundStyle(CoastalTheme.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                            }
                        }
                        .anotaiPanel()
                    }

                    if let warning = recorder.systemAudioWarning ?? recorder.micWarning {
                        WarningBanner(text: warning) {
                            recorder.systemAudioWarning = nil
                            recorder.micWarning = nil
                        }
                        .anotaiPanel()
                    }

                    if let error = recorder.lastError {
                        ErrorBanner(text: error) {
                            recorder.lastError = nil
                        }
                        .anotaiPanel()
                    }

                    ZStack {
                        if showingAssistant {
                            AssistantChatView(conversations: assistantConversations)
                                .anotaiPanel()
                                .transition(.asymmetric(insertion: .opacity, removal: .identity))
                        } else if let id = activeMeetingID {
                            MeetingDetailView(meetingID: id, showInspector: $showInspector, inspectorWidth: $inspectorWidth)
                                .id(id)
                                .transition(.asymmetric(insertion: .opacity, removal: .identity))
                        } else {
                            EmptyHomeState(
                                onOpenSetup: { showSetup = true }
                            )
                            .anotaiPanel()
                            .transition(.asymmetric(insertion: .opacity, removal: .identity))
                        }
                    }
                    .animation(reduceMotion ? nil : WorkspaceMotion.content, value: activeMeetingID)
                    .animation(reduceMotion ? nil : WorkspaceMotion.content, value: showingAssistant)
                    .id(store.baseDir)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(14)
            .background(CoastalTheme.workspace)

            // Bottom center toast feedback
            if let toast = recorder.toastMessage {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Text(toast)
                            .anotaiFont(size: 12.5, weight: .medium)
                            .foregroundStyle(CoastalTheme.btnInkFg)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(CoastalTheme.btnInkBg, in: Capsule())
                            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                        Spacer()
                    }
                    .padding(.bottom, 18)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : WorkspaceMotion.content, value: recorder.toastMessage)
        .animation(
            reduceMotion ? nil : WorkspaceMotion.content,
            value: updateChecker.availableUpdate != nil && !updateChecker.bannerDismissed
        )
        .sheet(isPresented: $showSetup) {
            SetupSheet()
                .environmentObject(settings)
                .preferredColorScheme(settings.themeMode.colorScheme)
                .environment(\.uiScale, settings.effectiveUIScale)
        }
        .onChange(of: recorder.recordingMeetingID) { _, newID in
            if newID != nil {
                showingAssistant = false
            }
        }
        .onAppear {
            assistantConversations.openLibrary(store.isAvailable ? store.baseDir : nil)
            if SetupStatus.current(settings: settings).needsRecordingSetup {
                showSetup = true
            }
            if selectedMeetingID == nil {
                selectedMeetingID = store.meetings.first?.id
            }
        }
        .onChange(of: store.baseDir) { _, _ in
            assistantConversations.openLibrary(store.isAvailable ? store.baseDir : nil)
        }
        .onChange(of: store.isAvailable) { _, available in
            assistantConversations.openLibrary(available ? store.baseDir : nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: .flushMeetingNotes)) { _ in
            assistantConversations.flush()
        }
    }

    private var consentNoticeText: String? {
        guard recorder.isRecording, !recorder.isPaused else { return nil }
        let s = settings.consentSnippet.trimmingCharacters(in: .whitespacesAndNewlines)
        let provider = settings.hasAIConfigured ? settings.resolvedActiveProvider() : nil
        let openAIHost = URLComponents(string: settings.openAIBaseURL)?.host?.lowercased()
        let aiProviderIsLocal = provider == .openai
            && ["localhost", "127.0.0.1", "::1"].contains(openAIHost ?? "")
        let technical = RecordingPrivacyNotice.text(
            sttEngine: settings.sttEngine,
            cloudFallback: settings.sttCloudFallback,
            cloudSTTConfigured: settings.sttEngine == .local || !settings.resolvedSTTKeys().isEmpty,
            systemAudio: recorder.captureSystemAudio && recorder.systemAudioWarning == nil,
            automaticEnhancement: settings.autoEnhanceOnStop && settings.hasAIConfigured,
            aiProvider: provider,
            aiProviderIsLocal: aiProviderIsLocal,
            localSTTConfigured: settings.sttEngine != .local || settings.isSTTReady
        )
        return [settings.showConsentNotice ? s : nil, technical]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

private struct UpdateCornerBanner: View {
    let info: UpdateReleaseInfo
    let installPhase: UpdatePhase
    let errorMessage: String?
    let isRecording: Bool
    let onInstall: () -> Void
    let onOpenUpdates: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle")
                    .anotaiFont(size: 17, weight: .medium)
                    .foregroundStyle(CoastalTheme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Nova versão: \(info.latestVersion)")
                        .anotaiFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(CoastalTheme.infoFg)
                    Text("Instalada: v\(info.currentVersion)")
                        .anotaiFont(size: 11)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }

                switch installPhase {
                case .idle:
                    Button("Notas", action: onOpenUpdates)
                        .buttonStyle(.anotaiLink)
                        .anotaiFont(size: 11.5, weight: .medium)
                        .help("Ver notas da versão")

                    Button("Atualizar", action: onInstall)
                        .buttonStyle(.anotaiPlain)
                        .anotaiFont(size: 11.5, weight: .semibold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(CoastalTheme.brand, in: RoundedRectangle(cornerRadius: 6))
                        .help(isRecording ? "Pare a gravação antes de atualizar" : "Baixar, instalar e reiniciar automaticamente")

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .anotaiFont(size: 10.5, weight: .bold)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    }
                    .buttonStyle(.anotaiPlain)
                    .help("Dispensar")

                case .downloading(let progress):
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Baixando \(Int((progress * 100).rounded()))%…")
                            .anotaiFont(size: 11.5, weight: .medium)
                            .foregroundStyle(CoastalTheme.infoFg)
                    }

                case .preparing:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Preparando…")
                            .anotaiFont(size: 11.5, weight: .medium)
                            .foregroundStyle(CoastalTheme.infoFg)
                    }

                case .installing:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Instalando…")
                            .anotaiFont(size: 11.5, weight: .medium)
                            .foregroundStyle(CoastalTheme.infoFg)
                    }
                }
            }

            if let errorMessage, installPhase == .idle {
                Text(errorMessage)
                    .anotaiFont(size: 11)
                    .foregroundStyle(CoastalTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .background(CoastalTheme.infoBg)
    }
}

private struct EmptyHomeState: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var library: LibraryController
    @Environment(\.uiScale) private var uiScale
    let onOpenSetup: () -> Void

    private var captureSummary: String {
        guard settings.captureSystemAudio else { return "Somente microfone" }
        return Permissions.screenCaptureGranted
            ? "Microfone e áudio do sistema"
            : "Microfone · áudio do sistema sem permissão"
    }

    private var transcriptionSummary: String {
        guard settings.isSTTReady else { return "A configurar" }
        if settings.sttEngine == .local || settings.resolvedSTTKeys().isEmpty {
            return "Neste Mac · Whisper"
        }
        let provider = settings.sttEngine.shortLabel
        return settings.sttCloudFallback
            ? "Na nuvem · \(provider), com reserva local"
            : "Na nuvem · \(provider)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BrandIcon(size: 52)

                Text("Antes de gravar")
                    .anotaiFont(size: 30, weight: .semibold)
                    .foregroundStyle(CoastalTheme.text)
                    .accessibilityAddTraits(.isHeader)
                Text("Confira a captura, a transcrição e onde a reunião será salva. Para começar, use “+ Nova reunião” na barra lateral.")
                    .anotaiFont(size: 14)
                    .foregroundStyle(CoastalTheme.secondaryText)

                VStack(alignment: .leading, spacing: 12) {
                    summaryRow("Captura", value: captureSummary, icon: "mic")
                    summaryRow("Transcrição", value: transcriptionSummary, icon: "text.alignleft")
                    summaryRow("Pasta", value: library.location?.displayPath ?? store.baseDir.path, icon: "folder")
                        .help(store.baseDir.path)
                }
                .anotaiCard(padding: 16)

                if SetupStatus.current(settings: settings).needsRecordingSetup {
                    Button("Verificar permissões", action: onOpenSetup)
                        .buttonStyle(.anotaiPlain)
                        .anotaiFont(size: 13, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(CoastalTheme.border, lineWidth: 1))
                }
            }
            .frame(maxWidth: UIScale.dimension(510, scale: uiScale, min: 480, max: 760), alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func summaryRow(_ title: String, value: String, icon: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(CoastalTheme.accent)
                .frame(width: UIScale.dimension(18, scale: uiScale, min: 16, max: 32))
                .accessibilityHidden(true)
            Text(title)
                .fontWeight(.semibold)
                .frame(width: UIScale.dimension(82, scale: uiScale, min: 76, max: 150), alignment: .leading)
            Text(value)
                .foregroundStyle(CoastalTheme.secondaryText)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .anotaiFont(size: 13)
        .accessibilityElement(children: .combine)
    }
}

private struct WarningBanner: View {
    let text: String
    let dismiss: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(CoastalTheme.warnFg)
            Text(text).anotaiTextStyle(.caption).foregroundStyle(CoastalTheme.warnFg)
            Spacer()
            Button(action: dismiss) {
                Image(systemName: "xmark").anotaiTextStyle(.caption2).foregroundStyle(CoastalTheme.warnFg)
            }.buttonStyle(.anotaiPlain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(CoastalTheme.warnBg)
    }
}

private struct ErrorBanner: View {
    let text: String
    let dismiss: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(CoastalTheme.danger)
            Text(text).anotaiTextStyle(.caption).foregroundStyle(CoastalTheme.danger)
                .textSelection(.enabled)
            Spacer()
            Button(action: dismiss) {
                Image(systemName: "xmark").anotaiTextStyle(.caption2).foregroundStyle(CoastalTheme.danger)
            }.buttonStyle(.anotaiPlain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(CoastalTheme.dangerSoft)
    }
}
