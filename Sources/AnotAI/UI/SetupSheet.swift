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
struct SetupSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var status: SetupStatus?
    @State private var refreshTimer: Timer?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("🎙️").font(.system(size: 40))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Configurar o AnotAI").font(.title2.weight(.semibold))
                    Text("Permissões de gravação e opções de IA")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 16)

            if let s = status {
                VStack(spacing: 10) {
                    SetupRow(
                        done: s.micGranted,
                        title: "Microfone",
                        detail: "Seu lado da conversa (identificado como “Eu”).",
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
                        title: "Áudio do sistema (Gravação de Tela e Áudio do Sistema)",
                        detail: "Os demais participantes (identificados como “Outros”) — capturados diretamente do áudio do Mac, sem bot na chamada. O macOS agrupa isso em Gravação de Tela; depois de ativar, reinicie o AnotAI.",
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
                        detail: "Groq (gratuito via conta em console.groq.com), Gemini, OpenAI, Claude ou Ollama local para usar Aprimorar e Perguntar dentro do AnotAI.",
                        actionLabel: "Abrir Ajustes de IA"
                    ) {
                        openAISettings()
                    }
                }
            }

            HStack {
                Text("Os arquivos seguem a pasta escolhida. A transcrição ou a IA na nuvem enviam áudio ou texto ao provedor configurado.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Concluir") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(.oat)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 560)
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
                .font(.title3)
                .foregroundStyle(done ? Color.green : Color.secondary)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(detail)
                    .font(.caption)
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
