import AppKit
import SwiftUI

struct WelcomeFlowView: View {
    @Environment(\.uiScale) private var uiScale
    @State private var initialLocation: LibraryLocation?
    @State private var legacyLibrary: LibrarySource?

    var body: some View {
        if let initialLocation {
            LibraryLocationForm(mode: .onboarding, initial: initialLocation, source: legacyLibrary) {
                self.initialLocation = nil
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 23) {
                    Image(systemName: "waveform.circle.fill")
                        .anotaiFont(size: 52)
                        .foregroundStyle(CoastalTheme.accent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Bem-vindo ao AnotAI")
                            .anotaiTextStyle(.largeTitle, weight: .bold)
                            .accessibilityAddTraits(.isHeader)
                        Text("Grave suas reuniões e transforme a conversa em anotações que você pode consultar depois.")
                            .anotaiTextStyle(.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 13) {
                        Label("Capture seu microfone e o áudio do Mac sem adicionar um bot à chamada.", systemImage: "mic")
                        Label("Transcreva com o Whisper no Mac ou com um provedor na nuvem.", systemImage: "text.bubble")
                        Label("Use a transcrição e suas anotações para gerar um Resumo por IA.", systemImage: "doc.text")
                    }
                    .anotaiTextStyle(.body)
                    .fixedSize(horizontal: false, vertical: true)

                    HStack {
                        Spacer()
                        Button("Continuar") {
                            legacyLibrary = .legacyMuesli()
                            initialLocation = .suggested()
                        }
                            .buttonStyle(.anotaiPrimary)
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .frame(maxWidth: UIScale.dimension(520, scale: uiScale, min: 480, max: 780))
                .padding(36)
                .frame(maxWidth: .infinity, minHeight: 420)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CoastalTheme.background)
        }
    }
}

struct LibraryLocationDraft: Identifiable {
    let id = UUID()
    let initial: LibraryLocation
    var source: LibrarySource?
    var openPickerInitially = false
}

struct LibraryLocationForm: View {
    enum Mode {
        case onboarding, change, recovery
    }

    @EnvironmentObject private var library: LibraryController
    @EnvironmentObject private var store: MeetingStore
    @Environment(\.uiScale) private var uiScale
    @State private var destination: LibraryLocation
    @State private var importHistory = true
    @State private var error: String?
    @State private var openPickerInitially: Bool

    let mode: Mode
    let source: LibrarySource?
    let close: () -> Void

    init(mode: Mode, initial: LibraryLocation, source: LibrarySource?, openPickerInitially: Bool = false, close: @escaping () -> Void) {
        self.mode = mode
        self.source = source
        self.close = close
        _destination = State(initialValue: initial)
        _openPickerInitially = State(initialValue: openPickerInitially)
    }

    private var title: String {
        switch mode {
        case .onboarding: return "Onde salvar suas gravações"
        case .change: return "Alterar pasta de gravações"
        case .recovery: return "Escolher outra pasta"
        }
    }

    private var confirmTitle: String {
        switch mode {
        case .onboarding: return source != nil && importHistory ? "Copiar histórico e continuar" : "Concluir"
        case .change: return "Copiar e ativar pasta"
        case .recovery: return "Usar pasta sem copiar"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(title)
                        .anotaiTextStyle(mode == .onboarding ? .largeTitle : .title2, weight: .bold)
                        .accessibilityAddTraits(.isHeader)

                    Text("O AnotAI salva o áudio, as transcrições e as anotações de cada reunião nesta pasta.")
                        .anotaiTextStyle(.body)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Label(destination.displayPath, systemImage: "folder")
                        .anotaiTextStyle(.body, design: .monospaced)
                        .textSelection(.enabled)
                        .accessibilityLabel("Destino: \(destination.displayPath)")
                    HStack {
                        Button("Escolher pasta…", action: chooseFolder)
                        Button("Usar padrão") {
                            destination = .suggested()
                            error = nil
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(15)
                .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                .disabled(store.isChanging)

                if mode == .onboarding {
                    if source != nil {
                        Toggle("Copiar meu histórico do Muesli", isOn: $importHistory)
                            .anotaiTextStyle(.body)
                            .disabled(store.isChanging)
                        if importHistory {
                            Text("Os arquivos originais continuarão na biblioteca do Muesli.")
                                .anotaiTextStyle(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("O iCloud Drive sincroniza os arquivos salvos nele. A transcrição e a IA podem processar áudio ou texto no Mac ou em um serviço na nuvem, conforme suas configurações.")
                        .anotaiTextStyle(.callout)
                        .foregroundStyle(.secondary)
                } else if mode == .change {
                    Text("O histórico será copiado. Os arquivos originais continuarão na pasta atual.")
                        .anotaiTextStyle(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("As reuniões antigas ficam na pasta anterior. Reconecte o volume para voltar a acessá-las.")
                        .anotaiTextStyle(.callout)
                        .foregroundStyle(.secondary)
                }

                if let error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .anotaiTextStyle(.callout)
                        .foregroundStyle(CoastalTheme.danger)
                }

                HStack {
                    Button(mode == .onboarding ? "Voltar" : "Cancelar", action: close)
                        .keyboardShortcut(.cancelAction)
                        .disabled(store.isChanging)
                    Spacer()
                    if store.isChanging {
                        ProgressView().controlSize(.small)
                        Text("Preparando a pasta…")
                            .anotaiTextStyle(.body)
                            .foregroundStyle(.secondary)
                    } else {
                        Button(confirmTitle, action: confirm)
                            .buttonStyle(.anotaiPrimary)
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
            .padding(30)
        }
        .frame(width: UIScale.dimension(490, scale: uiScale, min: 460, max: 720))
        .frame(maxHeight: (NSScreen.main?.visibleFrame.height ?? 800) * 0.85)
        .fixedSize(horizontal: false, vertical: true)
        .background(CoastalTheme.background)
        .task {
            if openPickerInitially {
                openPickerInitially = false
                chooseFolder()
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Escolher onde salvar as gravações"
        panel.message = "O AnotAI usará uma subpasta AnotAI dentro da pasta escolhida."
        panel.prompt = "Escolher pasta"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        panel.directoryURL = destination.root.deletingLastPathComponent()
        if panel.runModal() == .OK, let folder = panel.url {
            destination = .custom(in: folder)
            error = nil
        }
    }

    private func confirm() {
        error = nil
        let copySource = mode == .recovery || (mode == .onboarding && !importHistory) ? nil : source
        Task {
            do {
                try await library.change(to: destination, copying: copySource)
                if mode != .onboarding { close() }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct LibraryRecoveryView: View {
    @EnvironmentObject private var library: LibraryController
    @EnvironmentObject private var store: MeetingStore
    @Environment(\.uiScale) private var uiScale
    @State private var draft: LibraryLocationDraft?

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Pasta de gravações indisponível", systemImage: "externaldrive.badge.exclamationmark")
                .anotaiTextStyle(.title2, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            if let path = library.location?.displayPath {
                Text(path).anotaiTextStyle(.body, design: .monospaced).textSelection(.enabled)
            }
            Text(library.accessError ?? "Reconecte o volume ou escolha outra pasta.")
                .anotaiTextStyle(.body)
                .foregroundStyle(.secondary)
            HStack {
                Button("Tentar novamente") { library.refresh() }
                    .buttonStyle(.anotaiPrimary)
                Button("Escolher outra pasta…") {
                    draft = LibraryLocationDraft(initial: .suggested())
                }
            }
        }
        .frame(maxWidth: UIScale.dimension(500, scale: uiScale, min: 460, max: 760), alignment: .leading)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CoastalTheme.background)
        .sheet(item: $draft) { choice in
            LibraryLocationForm(mode: .recovery, initial: choice.initial, source: nil) { draft = nil }
                .interactiveDismissDisabled(store.isChanging)
        }
    }
}
