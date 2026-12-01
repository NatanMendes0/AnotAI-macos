import SwiftUI
import AVFoundation

struct SetupStatus {
    let micGranted: Bool
    let micUndetermined: Bool
    let screenGranted: Bool
    let aiReady: Bool

    var needsRecordingSetup: Bool { !micGranted }

    @MainActor
    static func current(settings: AppSettings) -> SetupStatus {
        let micStatus = Permissions.micStatus
        return SetupStatus(
            micGranted: micStatus == .authorized,
            micUndetermined: micStatus == .notDetermined,
            screenGranted: Permissions.screenCaptureGranted,
            aiReady: settings.hasAIConfigured
        )
    }
}

/// Recording permissions and optional AI setup.
enum SetupSheetLayout {
    static func size(scale: Double, available: CGSize) -> CGSize {
        CGSize(
            width: min(UIScale.dimension(560, scale: scale, min: 520, max: 780), available.width * 0.9),
            height: min(UIScale.dimension(560, scale: scale, min: 520, max: 900), available.height * 0.85)
        )
    }
}

struct SetupSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.uiScale) private var uiScale
    @State private var status: SetupStatus?
    @State private var refreshTimer: Timer?

    var body: some View {
        let size = SetupSheetLayout.size(scale: uiScale, available: NSScreen.main?.visibleFrame.size ?? CGSize(width: 1024, height: 768))
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: "mic")
                            .anotaiFont(size: 22, weight: .semibold)
                            .foregroundStyle(CoastalTheme.accent)
                            .frame(
                                width: UIScale.dimension(42, scale: uiScale, min: 38, max: 68),
                                height: UIScale.dimension(42, scale: uiScale, min: 38, max: 68)
                            )
                            .background(CoastalTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Configurar o AnotAI").anotaiTextStyle(.title2, weight: .semibold)
                            Text("Escolha quais fontes de áudio o AnotAI pode capturar.")
                                .anotaiTextStyle(.body)
                                .foregroundStyle(.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 16)

                    if let s = status {
                        VStack(spacing: 10) {
                            SetupRow(
                                done: s.micGranted,
                                title: "Microfone",
                                detail: "Sua voz aparece como “Eu” na transcrição.",
                                actionLabel: s.micUndetermined ? "Permitir" : "Abrir Ajustes"
                            ) {
                                if s.micUndetermined {
                                    Task { _ = await Permissions.ensureMicAccess(); refresh() }
                                } else {
                                    Permissions.openMicSettings()
                                }
                            }
                            SetupRow(
                                done: s.screenGranted,
                                title: "Áudio do sistema",
                                detail: "O áudio do Mac aparece como “Outros”. Ative em Gravação de Tela e Áudio do Sistema e reinicie o AnotAI. A captura é de áudio.",
                                actionLabel: "Ativar"
                            ) {
                                if !Permissions.requestScreenCapture() {
                                    Permissions.openScreenCaptureSettings()
                                }
                                refresh()
                            }
                            SetupRow(
                                done: s.aiReady,
                                title: "IA para aprimoramento (opcional)",
                                detail: "Configure um provedor local ou na nuvem para gerar o Resumo por IA e fazer perguntas sobre a reunião.",
                                actionLabel: "Abrir Ajustes de IA"
                            ) {
                                openAISettings()
                            }
                        }
                    }

                }
                .padding(24)
            }
            Divider()
            HStack(alignment: .center, spacing: 16) {
                Text("Os arquivos seguem a pasta escolhida. A transcrição ou a IA na nuvem enviam áudio ou texto ao provedor configurado.")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Concluir") { dismiss() }
                    .buttonStyle(.anotaiPrimary)
                    .keyboardShortcut(.defaultAction)
                    .fixedSize()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .frame(width: size.width, height: size.height)
        .background(CoastalTheme.background)
        .onAppear {
            refresh()
            refreshTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                Task { @MainActor in refresh() }
            }
        }
        .onDisappear {
            refreshTimer?.invalidate()
            refreshTimer = nil
        }
    }

    private func refresh() {
        status = SetupStatus.current(settings: settings)
    }

    private func openAISettings() {
        UserDefaults.standard.set("ai", forKey: "settingsSelectedTab")
        dismiss()
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "settings")
    }
}

struct SetupRow: View {
    let done: Bool
    let title: String
    let detail: String
    let actionLabel: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .anotaiTextStyle(.title3)
                .foregroundStyle(done ? CoastalTheme.ok : CoastalTheme.secondaryText)
                .padding(.top, 1)
                .accessibilityLabel(done ? "Configurado" : "Pendente")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).anotaiTextStyle(.body, weight: .medium)
                Text(detail)
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !done {
                Button(actionLabel, action: action)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }
}
