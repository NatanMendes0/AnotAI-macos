import AppKit
import SwiftUI

struct WelcomeFlowView: View {
    @State private var initialLocation: LibraryLocation?
    @State private var legacyLibrary: LibrarySource?

    var body: some View {
        if let initialLocation {
            LibraryLocationForm(mode: .onboarding, initial: initialLocation, source: legacyLibrary) {
                self.initialLocation = nil
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 23) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(CoastalTheme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bem-vindo ao AnotAI")
                        .font(.largeTitle.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Grave suas reuniões e transforme a conversa em anotações que você pode consultar depois.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 13) {
                    Label("Capture seu microfone e o áudio do Mac sem adicionar um bot à chamada.", systemImage: "mic")
                    Label("Transcreva com o Whisper no Mac ou com um provedor na nuvem.", systemImage: "text.bubble")
                    Label("Use a transcrição e suas anotações para gerar uma ata com IA.", systemImage: "doc.text")
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Spacer()
                    Button("Continuar") {
                        legacyLibrary = .legacyMuesli()
                        initialLocation = .suggested()
                    }
                        .buttonStyle(AnotAIPrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
            .frame(maxWidth: 520)
            .padding(36)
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
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title)
                    .font((mode == .onboarding ? Font.largeTitle : .title2).weight(.bold))
                    .accessibilityAddTraits(.isHeader)

                Text("O AnotAI salva o áudio, as transcrições e as anotações de cada reunião nesta pasta.")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                Label(destination.displayPath, systemImage: "folder")
                    .font(.body.monospaced())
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
                        .disabled(store.isChanging)
                    if importHistory {
                        Text("Os arquivos originais continuarão na biblioteca do Muesli.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("O iCloud Drive sincroniza os arquivos salvos nele. A transcrição e a IA podem processar áudio ou texto no Mac ou em um serviço na nuvem, conforme suas configurações.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if mode == .change {
                Text("O histórico será copiado. Os arquivos originais continuarão na pasta atual.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("As reuniões antigas ficam na pasta anterior. Reconecte o volume para voltar a acessá-las.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(CoastalTheme.danger)
            }

            HStack {
                Button(mode == .onboarding ? "Voltar" : "Cancelar", action: close)
                    .keyboardShortcut(.cancelAction)
                    .disabled(store.isChanging)
                Spacer()
                if store.isChanging {
                    ProgressView().controlSize(.small)
                    Text("Preparando a pasta…").foregroundStyle(.secondary)
                } else {
                    Button(confirmTitle, action: confirm)
                        .buttonStyle(AnotAIPrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 490)
        .padding(30)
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
    @State private var draft: LibraryLocationDraft?

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Pasta de gravações indisponível", systemImage: "externaldrive.badge.exclamationmark")
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            if let path = library.location?.displayPath {
                Text(path).font(.body.monospaced()).textSelection(.enabled)
            }
            Text(library.accessError ?? "Reconecte o volume ou escolha outra pasta.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Tentar novamente") { library.refresh() }
                    .buttonStyle(AnotAIPrimaryButtonStyle())
                Button("Escolher outra pasta…") {
                    draft = LibraryLocationDraft(initial: .suggested())
                }
            }
        }
        .frame(maxWidth: 500, alignment: .leading)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CoastalTheme.background)
        .sheet(item: $draft) { choice in
            LibraryLocationForm(mode: .recovery, initial: choice.initial, source: nil) { draft = nil }
                .interactiveDismissDisabled(store.isChanging)
        }
    }
}
