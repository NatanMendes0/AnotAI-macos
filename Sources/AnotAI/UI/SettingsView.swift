import SwiftUI
import AppKit

enum SettingsWindowSizing {
    static func dimensions(scale: Double, visibleFrame: CGRect?) -> CGSize {
        let scaledWidth = UIScale.dimension(760, scale: scale, min: 700, max: 1320)
        let scaledHeight = UIScale.dimension(580, scale: scale, min: 540, max: 1000)
        guard let visibleFrame else {
            return CGSize(width: scaledWidth, height: scaledHeight)
        }
        let maxWidth = max(760, (visibleFrame.width * 0.92).rounded(.down))
        let maxHeight = max(580, (visibleFrame.height * 0.92).rounded(.down))
        return CGSize(
            width: min(scaledWidth, maxWidth),
            height: min(scaledHeight, maxHeight)
        )
    }
}

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var updateChecker: UpdateChecker
    @EnvironmentObject private var templateStore: TemplateStore
    @EnvironmentObject private var mcpManager: MCPServerManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale

    @AppStorage("settingsSelectedTab") private var selectedTabRaw: String = SettingsTab.ai.rawValue

    enum SettingsTab: String, CaseIterable, Identifiable {
        case general = "general"
        case transcription = "transcription"
        case ai = "ai"
        case quickPrompts = "quickPrompts"
        case templates = "templates"
        case recording = "recording"
        case mcp = "mcp"
        case updates = "updates"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: return "Geral"
            case .transcription: return "Transcrição"
            case .ai: return "Modelos de IA"
            case .quickPrompts: return "Prompts rápidos"
            case .templates: return "Modelos de Notas"
            case .recording: return "Gravação"
            case .mcp: return "Servidor MCP"
            case .updates: return "Atualizações"
            }
        }

        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .transcription: return "waveform"
            case .ai: return "sparkles"
            case .quickPrompts: return "text.bubble"
            case .templates: return "doc.text"
            case .recording: return "mic"
            case .mcp: return "network"
            case .updates: return "arrow.down.circle"
            }
        }
    }

    private var selectedTab: SettingsTab {
        get { SettingsTab(rawValue: selectedTabRaw) ?? .ai }
        nonmutating set { selectedTabRaw = newValue.rawValue }
    }

    var body: some View {
        let windowSize = SettingsWindowSizing.dimensions(
            scale: uiScale,
            visibleFrame: NSScreen.main?.visibleFrame
        )
        HStack(spacing: 0) {
            // Left tab list (matching Windows Settings modal)
            VStack(alignment: .leading, spacing: 4) {
                Text("Configurações")
                    .anotaiFont(size: 15, weight: .bold, design: .rounded)
                    .foregroundStyle(CoastalTheme.text)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(SettingsTab.allCases) { tab in
                            Button {
                                selectedTab = tab
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: tab.icon)
                                        .anotaiFont(size: 13)
                                        .frame(width: UIScale.dimension(16, scale: uiScale, min: 14, max: 28))
                                    Text(tab.title)
                                        .anotaiFont(size: 13, weight: selectedTab == tab ? .semibold : .medium)
                                    Spacer()
                                    if tab == .updates && updateChecker.availableUpdate != nil {
                                        Circle().fill(CoastalTheme.infoFg).frame(width: 7, height: 7)
                                    }
                                }
                                .foregroundStyle(selectedTab == tab ? CoastalTheme.text : CoastalTheme.secondaryText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    selectedTab == tab ? CoastalTheme.surface : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 7)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(selectedTab == tab ? CoastalTheme.separator : Color.clear, lineWidth: 1)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.anotaiPlain)
                            .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
                        }
                    }
                }

                Spacer(minLength: 4)

                Text("anotAI v\(AppVersion.current)")
                    .anotaiTextStyle(.caption2)
                    .foregroundStyle(CoastalTheme.faintText)
                    .padding(.horizontal, 10)
            }
            .padding(12)
            .frame(width: UIScale.dimension(186, scale: uiScale, min: 175, max: 290))
            .background(CoastalTheme.surfaceSoft)
            .animation(reduceMotion ? nil : WorkspaceMotion.content, value: selectedTab)

            Rectangle().fill(CoastalTheme.separator).frame(width: 1)

            GeometryReader { pane in
                ZStack {
                    sectionScrollView(width: pane.size.width)
                        .id(selectedTab)
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
                .frame(width: pane.size.width, height: pane.size.height)
                .clipped()
                .background(CoastalTheme.background)
                .animation(reduceMotion ? nil : WorkspaceMotion.content, value: selectedTab)
            }
        }
        .frame(width: windowSize.width, height: windowSize.height)
    }

    private func sectionScrollView(width: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch selectedTab {
                case .general: GeneralSettingsTab()
                case .transcription: TranscriptionSettingsTab()
                case .ai: AISettingsTab()
                case .quickPrompts: QuickPromptsSettingsTab()
                case .templates: TemplatesSettingsTab()
                case .recording: RecordingSettingsTab()
                case .mcp: MCPSettingsTab()
                case .updates: UpdatesSettingsTab()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
            .frame(width: width)
        }
    }
}

// MARK: - 1. Geral

private struct GeneralSettingsTab: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var library: LibraryController
    @EnvironmentObject private var recorder: RecordingController
    @State private var libraryDraft: LibraryLocationDraft?

    @Environment(\.uiScale) private var uiScale

    var body: some View {
        Text("Geral")
            .anotaiTextStyle(.title3, weight: .bold)
            .foregroundStyle(CoastalTheme.text)

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tema da interface")
                    .anotaiFont(size: 13, weight: .semibold)
                    .foregroundStyle(CoastalTheme.text)
                Picker("", selection: Binding(
                    get: { settings.themeMode },
                    set: { settings.themeMode = $0 }
                )) {
                    ForEach(AppThemeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            Divider()

            Toggle(isOn: $settings.autoEnhanceOnStop) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Aprimorar e gerar título automaticamente ao parar a gravação")
                        .anotaiFont(size: 13, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                    Text("Assim que os últimos blocos do Whisper terminarem, a IA gera o Resumo por IA e renomeia a reunião.")
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Pasta de gravações")
                    .anotaiFont(size: 13, weight: .medium)
                    .foregroundStyle(CoastalTheme.text)
                Text(library.location?.displayPath ?? "Escolha uma pasta na apresentação inicial.")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)
                    .textSelection(.enabled)

                if library.location != nil {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Group {
                                Button("Alterar pasta…") { openLocation(library.location ?? .suggested(), chooseFolder: true) }
                                Button("Restaurar padrão…") { openLocation(.suggested()) }
                            }
                            .disabled(!store.canWrite || recorder.hasLibraryWork || store.libraryWorkCount > 0)
                            Button("Abrir no Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([store.meetingsDir])
                            }
                            .disabled(!store.isAvailable)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Button("Alterar pasta…") { openLocation(library.location ?? .suggested(), chooseFolder: true) }
                                Button("Restaurar padrão…") { openLocation(.suggested()) }
                            }
                            .disabled(!store.canWrite || recorder.hasLibraryWork || store.libraryWorkCount > 0)
                            Button("Abrir no Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([store.meetingsDir])
                            }
                            .disabled(!store.isAvailable)
                        }
                    }
                    if let error = library.accessError {
                        Text(error).anotaiTextStyle(.caption).foregroundStyle(CoastalTheme.danger)
                    } else if recorder.hasLibraryWork || store.libraryWorkCount > 0 {
                        Text("Aguarde o fim da gravação ou da operação em andamento para trocar a pasta.")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Tamanho do texto e zoom")
                    .anotaiFont(size: 13, weight: .semibold)
                    .foregroundStyle(CoastalTheme.text)
                Text("Aumenta ou reduz textos e controles em todo o app (⌘+, ⌘- e ⌘0).")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        zoomStepControls
                        Spacer(minLength: 8)
                        zoomResetButton
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        zoomStepControls
                        zoomResetButton
                    }
                }
            }
        }
        .anotaiCard()

        HStack {
            Spacer()
            Button("Encerrar anotAI completamente") {
                NSApp.terminate(nil)
            }
            .foregroundStyle(CoastalTheme.danger)
        }
        .sheet(item: $libraryDraft) { choice in
            LibraryLocationForm(mode: .change, initial: choice.initial, source: choice.source,
                                openPickerInitially: choice.openPickerInitially) { libraryDraft = nil }
                .interactiveDismissDisabled(store.isChanging)
                .environment(\.uiScale, settings.effectiveUIScale)
        }
    }

    private var zoomStepControls: some View {
        let nearest = AppZoom.levels.min(by: {
            abs($0 - settings.effectiveUIScale) < abs($1 - settings.effectiveUIScale)
        }) ?? AppZoom.defaultScale

        return HStack(spacing: 6) {
            Button {
                settings.zoomOut()
            } label: {
                Image(systemName: "minus")
                    .frame(
                        width: UIScale.dimension(18, scale: uiScale, min: 16, max: 28),
                        height: UIScale.dimension(16, scale: uiScale, min: 14, max: 26)
                    )
            }
            .disabled(!settings.canZoomOut)
            .accessibilityLabel("Diminuir zoom")
            .help("Diminuir zoom (⌘-)")

            Picker("Nível de zoom", selection: Binding(
                get: { nearest },
                set: { settings.setZoom($0) }
            )) {
                ForEach(AppZoom.levels, id: \.self) { level in
                    Text(AppZoom.percentageLabel(for: level)).tag(level)
                }
            }
            .labelsHidden()
            .frame(width: UIScale.dimension(96, scale: uiScale, min: 88, max: 150))

            Button {
                settings.zoomIn()
            } label: {
                Image(systemName: "plus")
                    .frame(
                        width: UIScale.dimension(18, scale: uiScale, min: 16, max: 28),
                        height: UIScale.dimension(16, scale: uiScale, min: 14, max: 26)
                    )
            }
            .disabled(!settings.canZoomIn)
            .accessibilityLabel("Aumentar zoom")
            .help("Aumentar zoom (⌘+)")
        }
    }

    private var zoomResetButton: some View {
        Button("Restaurar padrão") {
            settings.resetZoom()
        }
        .disabled(settings.isDefaultZoom)
        .help("Tamanho padrão 100% (⌘0)")
    }

    private func openLocation(_ initial: LibraryLocation, chooseFolder: Bool = false) {
        guard let current = library.location else { return }
        libraryDraft = LibraryLocationDraft(initial: initial, source: LibrarySource(root: current.root),
                                            openPickerInitially: chooseFolder)
    }
}

// MARK: - 2. Transcrição (Whisper Local ou API na Nuvem)

private struct TranscriptionSettingsTab: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.uiScale) private var uiScale
    @StateObject private var downloader = ModelDownloader()
    @State private var installed: Set<String> = []
    @State private var testingCloud = false
    @State private var cloudTestMsg: String?
    @State private var cloudTestOK = false
    @State private var openRouterModels: [String] = AppSettings.sttOpenRouterModels
    @State private var loadingOrModels = false

    private let languages: [(code: String, label: String)] = [
        ("pt", "Português (Brasil)"),
        ("auto", "Automático (multilíngue)"),
        ("en", "Inglês"),
        ("es", "Espanhol"),
    ]

    var body: some View {
        Text("Transcrição")
            .anotaiTextStyle(.title3, weight: .bold)
            .foregroundStyle(CoastalTheme.text)

        // Engine Picker
        VStack(alignment: .leading, spacing: 10) {
            Text("Motor de transcrição")
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)
            Picker("", selection: Binding(
                get: { settings.sttEngine },
                set: {
                    settings.sttEngine = $0
                    cloudTestMsg = nil
                }
            )) {
                ForEach(STTEngine.allCases) { eng in
                    Text(eng.label).tag(eng)
                }
            }
            .labelsHidden()

            if settings.sttEngine == .groq {
                Text("💡 Groq Whisper API é gratuito com conta em console.groq.com e ultrarrápido (whisper-large-v3-turbo). Se você já salvou chaves Groq em Modelos de IA, pode deixar as chaves abaixo em branco para reutilizá-las automaticamente.")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.infoFg)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(CoastalTheme.infoBg, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.infoBorder, lineWidth: 1))
            } else if settings.sttEngine != .local {
                Text("Se você já configurou a chave deste provedor na aba Modelos de IA, pode deixar em branco aqui para reutilizá-la automaticamente.")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)
            }
        }
        .anotaiCard()

        // Cloud STT Settings when engine != local
        if settings.sttEngine != .local {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Configuração da API (\(settings.sttEngine.shortLabel))")
                        .anotaiFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(CoastalTheme.text)
                    Spacer()
                    Button {
                        runCloudTest()
                    } label: {
                        if testingCloud {
                            ProgressView().controlSize(.mini)
                        } else {
                            Text("Testar chave(s)")
                        }
                    }
                    .controlSize(.small)
                    .disabled(testingCloud)
                }

                switch settings.sttEngine {
                case .groq:
                    MultiKeyEditor(keys: $settings.sttGroqKeys, placeholder: "gsk_... (opcional se já salvou em IA)")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Modelo Whisper Groq")
                            .anotaiTextStyle(.caption, weight: .medium)
                            .foregroundStyle(CoastalTheme.secondaryText)
                        TextField("whisper-large-v3-turbo", text: $settings.sttGroqModel)
                            .textFieldStyle(.roundedBorder)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(AppSettings.sttGroqModels, id: \.self) { m in
                                    PresetChip(label: m, active: settings.sttGroqModel == m) {
                                        settings.sttGroqModel = m
                                    }
                                }
                            }
                        }
                    }
                case .openai:
                    MultiKeyEditor(keys: $settings.sttOpenAIKeys, placeholder: "sk-... (opcional se já salvou em IA)")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Modelo OpenAI STT")
                            .anotaiTextStyle(.caption, weight: .medium)
                            .foregroundStyle(CoastalTheme.secondaryText)
                        TextField("whisper-1", text: $settings.sttOpenAIModel)
                            .textFieldStyle(.roundedBorder)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(AppSettings.sttOpenAIModels, id: \.self) { m in
                                    PresetChip(label: m, active: settings.sttOpenAIModel == m) {
                                        settings.sttOpenAIModel = m
                                    }
                                }
                            }
                        }
                    }
                case .openrouter:
                    MultiKeyEditor(keys: $settings.sttOpenRouterKeys, placeholder: "sk-or-v1-...")
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Modelo OpenRouter STT")
                                .anotaiTextStyle(.caption, weight: .medium)
                                .foregroundStyle(CoastalTheme.secondaryText)
                            Spacer()
                            Button(loadingOrModels ? "Buscando…" : "Listar modelos") {
                                loadOpenRouterModels()
                            }
                            .buttonStyle(.anotaiPlain)
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.infoFg)
                            .disabled(loadingOrModels)
                        }
                        TextField("openai/whisper-large-v3-turbo", text: $settings.sttOpenRouterModel)
                            .textFieldStyle(.roundedBorder)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(openRouterModels, id: \.self) { m in
                                    PresetChip(label: m, active: settings.sttOpenRouterModel == m) {
                                        settings.sttOpenRouterModel = m
                                    }
                                }
                            }
                        }
                    }
                case .local:
                    EmptyView()
                }

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Modo de envio na nuvem")
                            .anotaiFont(size: 13, weight: .semibold)
                            .foregroundStyle(CoastalTheme.text)
                        Text("Lotes maiores economizam requisições de API (limite seguro ~18 MB).")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    }
                    Spacer()
                    Picker("", selection: $settings.sttCloudIntervalSec) {
                        Text("Tempo real (~12 s)").tag(12.0)
                        Text("Lote 1 min").tag(60.0)
                        Text("Lote 5 min").tag(300.0)
                        Text("Lote 8 min (máx. Groq)").tag(480.0)
                    }
                    .labelsHidden()
                    .frame(width: UIScale.dimension(210, scale: uiScale, min: 190, max: 320))
                }

                Toggle(isOn: $settings.sttCloudFallback) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Usar Whisper local como reserva automática (fallback)")
                            .anotaiFont(size: 13, weight: .medium)
                            .foregroundStyle(CoastalTheme.text)
                        Text("Se a API ficar offline ou atingir o limite, continua transcrevendo localmente.")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    }
                }

                if let msg = cloudTestMsg {
                    Text(msg)
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(cloudTestOK ? CoastalTheme.ok : CoastalTheme.danger)
                        .textSelection(.enabled)
                }
            }
            .anotaiCard()
        }

        // Language & Local Block Interval
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Idioma da fala")
                        .anotaiFont(size: 13, weight: .semibold)
                        .foregroundStyle(CoastalTheme.text)
                    Text("Português melhora muito a precisão tanto no Whisper local quanto na nuvem.")
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
                Spacer()
                Picker("", selection: $settings.language) {
                    ForEach(languages, id: \.code) { l in
                        Text(l.label).tag(l.code)
                    }
                }
                .labelsHidden()
                .frame(width: UIScale.dimension(210, scale: uiScale, min: 190, max: 320))
            }

            if settings.sttEngine == .local {
                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tamanho do bloco local")
                            .anotaiFont(size: 13, weight: .semibold)
                            .foregroundStyle(CoastalTheme.text)
                        Text("Intervalo de corte (em silêncio) para atualizar a transcrição ao vivo.")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    }
                    Spacer()
                    Picker("", selection: $settings.chunkSeconds) {
                        Text("12 s (rápido)").tag(12.0)
                        Text("20 s (padrão)").tag(20.0)
                        Text("30 s").tag(30.0)
                        Text("45 s (mais contexto)").tag(45.0)
                    }
                    .labelsHidden()
                    .frame(width: UIScale.dimension(190, scale: uiScale, min: 175, max: 300))
                }
            }
        }
        .anotaiCard()

        // Local whisper.cpp binary + models (always available for local or fallback)
        VStack(alignment: .leading, spacing: 10) {
            Text(settings.sttEngine == .local ? "Mecanismo Whisper Local (whisper-cli)" : "Reserva Local (whisper-cli + modelos ggml)")
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)

            let binary = settings.resolveWhisperBinary()
            HStack(spacing: 8) {
                Image(systemName: binary != nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(binary != nil ? CoastalTheme.ok : CoastalTheme.danger)
                Text(binary != nil
                     ? "whisper-cli encontrado em \(binary!.path)"
                     : "whisper-cli não encontrado. Instale com: brew install whisper-cpp")
                    .anotaiFont(size: 12.5)
                    .foregroundStyle(CoastalTheme.text)
                Spacer()
                if binary == nil {
                    Button("Copiar comando") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("brew install whisper-cpp", forType: .string)
                    }
                    .controlSize(.small)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Caminho personalizado do whisper-cli (opcional)")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)
                TextField("/opt/homebrew/bin/whisper-cli", text: $settings.whisperPathOverride)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .anotaiCard()

        VStack(alignment: .leading, spacing: 10) {
            Text("Modelos Whisper Locais (ggml)")
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)

            if settings.modelURL == nil {
                Label("O modelo selecionado não está instalado. Baixe um modelo abaixo para usar a transcrição local.",
                      systemImage: "exclamationmark.triangle.fill")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.danger)
            }

            ForEach(WhisperModelInfo.catalog) { model in
                let isHere = installed.contains(model.id)
                let isSelected = settings.modelFileName == model.id
                let isDownloading = downloader.downloading == model.id

                HStack(spacing: 10) {
                    Button {
                        if isHere { settings.modelFileName = model.id }
                    } label: {
                        Image(systemName: isSelected && isHere ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(isHere ? (isSelected ? CoastalTheme.accent : CoastalTheme.secondaryText) : CoastalTheme.faintText)
                    }
                    .buttonStyle(.anotaiPlain)
                    .disabled(!isHere)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.label)
                            .anotaiFont(size: 13, weight: isSelected ? .semibold : .regular)
                            .foregroundStyle(CoastalTheme.text)
                        Text("\(model.id) · \(model.sizeMB) MB")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    }

                    Spacer()

                    if isDownloading {
                        ProgressView(value: downloader.progress)
                            .frame(width: 90)
                        Button("Cancelar") { downloader.cancel() }
                            .controlSize(.small)
                    } else if isHere {
                        if !isSelected {
                            Button("Usar") { settings.modelFileName = model.id }
                                .controlSize(.small)
                        } else {
                            Text("Ativo")
                                .anotaiTextStyle(.caption, weight: .semibold)
                                .foregroundStyle(CoastalTheme.ok)
                        }
                        Button {
                            try? FileManager.default.removeItem(at: settings.modelsDir.appendingPathComponent(model.id))
                            refreshInstalled()
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(CoastalTheme.danger)
                        }
                        .buttonStyle(.anotaiPlain)
                    } else {
                        Button("Baixar") {
                            downloader.download(model, to: settings.modelsDir)
                        }
                        .controlSize(.small)
                        .disabled(downloader.downloading != nil)
                    }
                }
                .padding(.vertical, 4)
            }

            if let err = downloader.error {
                Text(err).anotaiTextStyle(.caption).foregroundStyle(CoastalTheme.danger)
            }
        }
        .anotaiCard()
        .onAppear(perform: refreshInstalled)
        .onChange(of: downloader.downloading) { _, _ in refreshInstalled() }
    }

    private func refreshInstalled() {
        var set = Set<String>()
        for m in WhisperModelInfo.catalog where ModelDownloader.isDownloaded(m, in: settings.modelsDir) {
            set.insert(m.id)
        }
        installed = set
    }

    private func runCloudTest() {
        testingCloud = true
        cloudTestMsg = "Validando chave(s)…"
        cloudTestOK = false
        let eng = settings.sttEngine
        let keys = settings.resolvedSTTKeys(for: eng)
        Task {
            let res = await CloudTranscriber.validateKeys(engine: eng, keys: keys)
            testingCloud = false
            cloudTestOK = res.ok
            cloudTestMsg = res.message
        }
    }

    private func loadOpenRouterModels() {
        loadingOrModels = true
        let key = settings.resolvedSTTKeys(for: .openrouter).first
        Task {
            let list = await CloudTranscriber.fetchOpenRouterSTTModels(key: key)
            openRouterModels = list
            loadingOrModels = false
        }
    }
}

// MARK: - 3. Modelos de IA (Groq, Gemini, OpenAI, Anthropic, Ollama + Multi-Key)

private struct AISettingsTab: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var ollamaModels: [String] = []
    @State private var testStatus: [AIProvider: String] = [:]
    @State private var testIsError: [AIProvider: Bool] = [:]
    @State private var testingProvider: AIProvider?

    var body: some View {
        Text("Modelos de IA")
            .anotaiTextStyle(.title3, weight: .bold)
            .foregroundStyle(CoastalTheme.text)

        // Tip card recommending Groq (matching Windows README/UI)
        VStack(alignment: .leading, spacing: 4) {
            Text("💡 Dica: Groq gratuito e ultrarrápido")
                .anotaiFont(size: 12.5, weight: .bold)
                .foregroundStyle(CoastalTheme.infoFg)
            Text("Crie uma conta gratuita em console.groq.com, gere uma ou mais chaves de API (gsk_...) e use o modelo recomendado qwen/qwen3.8-27b. Você também pode combinar Groq, Gemini, OpenAI, Claude ou Ollama local.")
                .anotaiTextStyle(.caption)
                .foregroundStyle(CoastalTheme.infoFg)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CoastalTheme.infoBg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(CoastalTheme.infoBorder, lineWidth: 1))

        // Active Provider selector
        VStack(alignment: .leading, spacing: 8) {
            Text("Provedor ativo para ✨ Aprimorar, Perguntar e Títulos")
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)
            Picker("", selection: Binding(
                get: { settings.aiProvider },
                set: { settings.aiProvider = $0 }
            )) {
                ForEach(AIProvider.allCases) { p in
                    Text(p.label).tag(p)
                }
            }
            .labelsHidden()

            if settings.aiProvider == .auto {
                Text("No modo Automático, o AnotAI prioriza nesta ordem: Groq → Gemini → Anthropic → OpenAI → Ollama.")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)
            }
        }
        .anotaiCard()

        // GROQ
        ProviderCard(
            title: "Groq (Gratuito / Ultrarrápido)",
            subtitle: "Múltiplas chaves rotacionam automaticamente em caso de limite.",
            provider: .groq,
            testing: testingProvider == .groq,
            status: testStatus[.groq],
            isError: testIsError[.groq] ?? false,
            onTest: { runTest(.groq) }
        ) {
            MultiKeyEditor(
                keys: $settings.groqKeys,
                placeholder: "gsk_..."
            )
            VStack(alignment: .leading, spacing: 4) {
                Text("Modelo Groq")
                    .anotaiTextStyle(.caption, weight: .medium)
                    .foregroundStyle(CoastalTheme.secondaryText)
                TextField("qwen/qwen3.8-27b", text: $settings.groqModel)
                    .textFieldStyle(.roundedBorder)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(AppSettings.groqRecommendedModels, id: \.self) { m in
                            PresetChip(label: m, active: settings.groqModel == m) {
                                settings.groqModel = m
                            }
                        }
                    }
                }
            }
        }

        // GEMINI
        ProviderCard(
            title: "Google Gemini",
            subtitle: "Chaves do Google AI Studio (aistudio.google.com).",
            provider: .gemini,
            testing: testingProvider == .gemini,
            status: testStatus[.gemini],
            isError: testIsError[.gemini] ?? false,
            onTest: { runTest(.gemini) }
        ) {
            MultiKeyEditor(
                keys: $settings.geminiKeys,
                placeholder: "AIza..."
            )
            VStack(alignment: .leading, spacing: 4) {
                Text("Modelo Gemini")
                    .anotaiTextStyle(.caption, weight: .medium)
                    .foregroundStyle(CoastalTheme.secondaryText)
                TextField("gemini-2.5-flash", text: $settings.geminiModel)
                    .textFieldStyle(.roundedBorder)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(AppSettings.geminiRecommendedModels, id: \.self) { m in
                            PresetChip(label: m, active: settings.geminiModel == m) {
                                settings.geminiModel = m
                            }
                        }
                    }
                }
            }
        }

        // OPENAI / COMPATIBLE
        ProviderCard(
            title: "OpenAI (ou API compatível / 9router / OpenRouter)",
            subtitle: "Compatível com OpenAI, OpenRouter (https://openrouter.ai/api/v1) ou 9router local.",
            provider: .openai,
            testing: testingProvider == .openai,
            status: testStatus[.openai],
            isError: testIsError[.openai] ?? false,
            onTest: { runTest(.openai) }
        ) {
            MultiKeyEditor(
                keys: $settings.openAIKeys,
                placeholder: "sk-..."
            )
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Base URL")
                        .anotaiTextStyle(.caption, weight: .medium)
                        .foregroundStyle(CoastalTheme.secondaryText)
                    TextField("https://api.openai.com/v1", text: $settings.openAIBaseURL)
                        .textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Modelo")
                        .anotaiTextStyle(.caption, weight: .medium)
                        .foregroundStyle(CoastalTheme.secondaryText)
                    TextField("gpt-4o-mini", text: $settings.openAIModel)
                        .textFieldStyle(.roundedBorder)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(AppSettings.openAIRecommendedModels, id: \.self) { m in
                        PresetChip(label: m, active: settings.openAIModel == m) {
                            settings.openAIModel = m
                        }
                    }
                }
            }
        }

        // ANTHROPIC
        ProviderCard(
            title: "Anthropic (Claude)",
            subtitle: "Chaves da Anthropic armazenadas com segurança no Keychain do macOS.",
            provider: .anthropic,
            testing: testingProvider == .anthropic,
            status: testStatus[.anthropic],
            isError: testIsError[.anthropic] ?? false,
            onTest: { runTest(.anthropic) }
        ) {
            MultiKeyEditor(
                keys: $settings.anthropicKeys,
                placeholder: "sk-ant-..."
            )
            VStack(alignment: .leading, spacing: 4) {
                Text("Modelo Claude")
                    .anotaiTextStyle(.caption, weight: .medium)
                    .foregroundStyle(CoastalTheme.secondaryText)
                Picker("", selection: $settings.anthropicModel) {
                    ForEach(AppSettings.anthropicModels, id: \.id) { m in
                        Text(m.label).tag(m.id)
                    }
                }
                .labelsHidden()
            }
        }

        // OLLAMA
        ProviderCard(
            title: "Ollama (Totalmente Local)",
            subtitle: "Executa 100% offline neste Mac sem enviar dados para a nuvem.",
            provider: .ollama,
            testing: testingProvider == .ollama,
            status: testStatus[.ollama],
            isError: testIsError[.ollama] ?? false,
            onTest: { runTest(.ollama) }
        ) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("URL do Servidor")
                        .anotaiTextStyle(.caption, weight: .medium)
                        .foregroundStyle(CoastalTheme.secondaryText)
                    TextField("http://localhost:11434", text: $settings.ollamaBaseURL)
                        .textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Modelo Ollama")
                        .anotaiTextStyle(.caption, weight: .medium)
                        .foregroundStyle(CoastalTheme.secondaryText)
                    HStack(spacing: 6) {
                        TextField("qwen3:8b", text: $settings.ollamaModel)
                            .textFieldStyle(.roundedBorder)
                        Button("Listar") {
                            Task { ollamaModels = await Enhancer.fetchOllamaModels(baseURL: settings.ollamaBaseURL) }
                        }
                        .controlSize(.small)
                    }
                }
            }
            if !ollamaModels.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ollamaModels, id: \.self) { m in
                            PresetChip(label: m, active: settings.ollamaModel == m) {
                                settings.ollamaModel = m
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            Task { ollamaModels = await Enhancer.fetchOllamaModels(baseURL: settings.ollamaBaseURL) }
        }
    }

    private func runTest(_ provider: AIProvider) {
        testingProvider = provider
        testStatus[provider] = "Testando…"
        testIsError[provider] = false
        Task {
            defer { testingProvider = nil }
            do {
                let res = try await Enhancer(settings: settings).testProvider(provider)
                testStatus[provider] = "✅ \(res)"
                testIsError[provider] = false
            } catch {
                testStatus[provider] = "❌ \(error.localizedDescription)"
                testIsError[provider] = true
            }
        }
    }
}

private struct ProviderCard<Content: View>: View {
    let title: String
    let subtitle: String
    let provider: AIProvider
    let testing: Bool
    let status: String?
    let isError: Bool
    let onTest: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .anotaiFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(CoastalTheme.text)
                    Text(subtitle)
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
                Spacer()
                Button(action: onTest) {
                    if testing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text("Testar")
                    }
                }
                .controlSize(.small)
                .disabled(testing)
            }

            content

            if let status {
                Text(status)
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(isError ? CoastalTheme.danger : CoastalTheme.ok)
                    .textSelection(.enabled)
            }
        }
        .anotaiCard()
    }
}

private struct MultiKeyEditor: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale
    @Binding var keys: [String]
    let placeholder: String
    @State private var reveal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Chaves de API (Keychain)")
                    .anotaiTextStyle(.caption, weight: .medium)
                    .foregroundStyle(CoastalTheme.secondaryText)
                Spacer()
                Button {
                    reveal.toggle()
                } label: {
                    Text(reveal ? "Ocultar" : "Mostrar")
                        .contentTransition(.opacity)
                        .animation(reduceMotion ? nil : WorkspaceMotion.content, value: reveal)
                }
                .buttonStyle(.anotaiPlain)
                .anotaiTextStyle(.caption)
                .foregroundStyle(CoastalTheme.infoFg)
            }

            let displayIndices = keys.isEmpty ? [0] : Array(keys.indices)
            ForEach(displayIndices, id: \.self) { idx in
                HStack(spacing: 6) {
                    Text("#\(idx + 1)")
                        .anotaiTextStyle(.caption, monospacedDigit: true)
                        .foregroundStyle(CoastalTheme.faintText)
                        .frame(width: UIScale.dimension(24, scale: uiScale, min: 22, max: 40), alignment: .leading)

                    Group {
                        if reveal {
                            TextField(placeholder, text: binding(for: idx))
                        } else {
                            SecureField(placeholder, text: binding(for: idx))
                        }
                    }
                    .textFieldStyle(.roundedBorder)

                    if keys.count > 1 || (keys.count == 1 && !keys[0].isEmpty) {
                        Button {
                            removeKey(at: idx)
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundStyle(CoastalTheme.danger)
                        }
                        .buttonStyle(.anotaiPlain)
                        .help("Remover chave")
                    }
                }
            }

            Button {
                if keys.isEmpty {
                    keys = ["", ""]
                } else {
                    keys.append("")
                }
            } label: {
                Label("Adicionar outra chave de API", systemImage: "plus.circle")
                    .anotaiTextStyle(.caption, weight: .medium)
            }
            .buttonStyle(.anotaiPlain)
            .foregroundStyle(CoastalTheme.accent)
            .padding(.top, 2)
        }
    }

    private func binding(for index: Int) -> Binding<String> {
        Binding(
            get: { index < keys.count ? keys[index] : "" },
            set: { newVal in
                var copy = keys
                while copy.count <= index { copy.append("") }
                copy[index] = newVal
                keys = copy
            }
        )
    }

    private func removeKey(at index: Int) {
        var copy = keys
        guard index < copy.count else { return }
        copy.remove(at: index)
        keys = copy
    }
}

private struct PresetChip: View {
    let label: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .anotaiTextStyle(.caption2, weight: active ? .semibold : .regular)
                .foregroundStyle(active ? CoastalTheme.btnInkFg : CoastalTheme.secondaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(active ? CoastalTheme.btnInkBg : CoastalTheme.surfaceSoft, in: Capsule())
                .overlay(Capsule().stroke(CoastalTheme.separator, lineWidth: 1))
        }
        .buttonStyle(.anotaiPlain)
    }
}

// MARK: - 4. Modelos de Notas (Templates)

private struct TemplatesSettingsTab: View {
    @EnvironmentObject private var templateStore: TemplateStore
    @Environment(\.uiScale) private var uiScale
    @State private var name = ""
    @State private var desc = ""
    @State private var sectionsText = "Resumo Executivo: Principais conclusões\nDecisões: Tudo o que foi acordado\nPlano de Ação: Tarefas, responsáveis e prazos"

    var body: some View {
        Text("Modelos de Notas (Templates)")
            .anotaiTextStyle(.title3, weight: .bold)
            .foregroundStyle(CoastalTheme.text)

        VStack(alignment: .leading, spacing: 10) {
            Text("Modelos Padrão")
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)
            ForEach(MeetingTemplate.builtin) { tpl in
                VStack(alignment: .leading, spacing: 2) {
                    Text(tpl.name)
                        .anotaiFont(size: 13, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                    Text(tpl.description)
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
                .padding(.vertical, 2)
            }
        }
        .anotaiCard()

        VStack(alignment: .leading, spacing: 10) {
            Text("Seus Modelos Personalizados")
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)

            if templateStore.customTemplates.isEmpty {
                Text("Nenhum modelo personalizado criado ainda.")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)
            } else {
                ForEach(templateStore.customTemplates) { tpl in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tpl.name).anotaiFont(size: 13, weight: .medium).foregroundStyle(CoastalTheme.text)
                            Text("\(tpl.sections.count) seções").anotaiTextStyle(.caption).foregroundStyle(CoastalTheme.secondaryText)
                        }
                        Spacer()
                        Button {
                            templateStore.deleteCustom(id: tpl.id)
                        } label: {
                            Image(systemName: "trash").foregroundStyle(CoastalTheme.danger)
                        }
                        .buttonStyle(.anotaiPlain)
                    }
                }
            }

            Divider()

            Text("Criar novo modelo")
                .anotaiTextStyle(.caption, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)
            TextField("Nome (ex.: Comitê de TI)", text: $name)
                .textFieldStyle(.roundedBorder)
            TextField("Descrição curta", text: $desc)
                .textFieldStyle(.roundedBorder)
            Text("Seções (uma por linha, formato `Título: instrução`):")
                .anotaiTextStyle(.caption)
                .foregroundStyle(CoastalTheme.secondaryText)
            TextEditor(text: $sectionsText)
                .anotaiFont(size: 12, design: .monospaced)
                .frame(height: UIScale.dimension(80, scale: uiScale, min: 76, max: 140))
                .padding(6)
                .background(CoastalTheme.surfaceSoft, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(CoastalTheme.separator, lineWidth: 1))

            Button("Salvar modelo") {
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let secs = sectionsText.components(separatedBy: .newlines).compactMap { line -> TemplateSection? in
                    let t = line.trimmingCharacters(in: .whitespaces)
                    guard !t.isEmpty else { return nil }
                    let parts = t.split(separator: ":", maxSplits: 1)
                    let title = String(parts[0]).trimmingCharacters(in: .whitespaces)
                    let hint = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : ""
                    return title.isEmpty ? nil : TemplateSection(title: title, hint: hint)
                }
                guard !trimmedName.isEmpty, !secs.isEmpty else { return }
                let tpl = MeetingTemplate(
                    id: "custom_\(UUID().uuidString.prefix(8))",
                    name: trimmedName,
                    description: desc.trimmingCharacters(in: .whitespacesAndNewlines),
                    sections: secs,
                    isBuiltin: false
                )
                templateStore.saveCustom(tpl)
                name = ""
                desc = ""
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .anotaiCard()
    }
}

// MARK: - 5. Gravação

private struct RecordingSettingsTab: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Text("Gravação e Áudio")
            .anotaiTextStyle(.title3, weight: .bold)
            .foregroundStyle(CoastalTheme.text)

        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $settings.showFloatingRecordingControls) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mostrar controle flutuante durante a gravação")
                        .anotaiFont(size: 13, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                    Text("Pause, pare e faça anotações rápidas sobre as outras janelas. Arraste o controle para posicioná-lo na tela.")
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
            }
        }
        .anotaiCard()

        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $settings.captureSystemAudio) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Capturar áudio do sistema (ScreenCaptureKit)")
                        .anotaiFont(size: 13, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                    Text("Registra os outros participantes da chamada como “Outros”.")
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
            }

            Divider()

            Toggle(isOn: $settings.echoCancellation) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cancelamento de eco (Voice Processing)")
                        .anotaiFont(size: 13, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                    Text("Evita que a voz das caixas de som entre no seu microfone como “Eu”.")
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                    if settings.echoCancellation && settings.vpKnownBad {
                        Text("O processamento de voz falhou neste Mac na última tentativa; desative e ative novamente para testar de novo.")
                            .anotaiTextStyle(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Divider()

            Toggle(isOn: $settings.showConsentNotice) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Exibir lembrete personalizado ao gravar")
                        .anotaiFont(size: 13, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                    Text("O aviso técnico sobre captura, transcrição local/nuvem e envio para IA continua visível durante a gravação.")
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
            }
            if settings.showConsentNotice {
                TextField("Texto do lembrete", text: $settings.consentSnippet)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .anotaiCard()

        VStack(alignment: .leading, spacing: 8) {
            Text("Permissões do macOS")
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)
            HStack(spacing: 10) {
                Button("Ajustes de Microfone") { Permissions.openMicSettings() }
                Button("Gravação de Tela e Áudio") { Permissions.openScreenCaptureSettings() }
            }
        }
        .anotaiCard()
    }
}

// MARK: - 6. Atualizações

private struct UpdatesSettingsTab: View {
    @EnvironmentObject private var updateChecker: UpdateChecker
    @EnvironmentObject private var recorder: RecordingController

    private var recordingBlocksUpdate: Bool {
        recorder.isRecording || recorder.isChangingCapture
    }

    var body: some View {
        Text("Atualizações")
            .anotaiTextStyle(.title3, weight: .bold)
            .foregroundStyle(CoastalTheme.text)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("anotAI para macOS")
                        .anotaiFont(size: 14, weight: .semibold)
                        .foregroundStyle(CoastalTheme.text)
                    Text("Versão instalada: v\(AppVersion.current)")
                        .anotaiTextStyle(.caption)
                        .foregroundStyle(CoastalTheme.secondaryText)
                }
                Spacer()
                Button {
                    Task { await updateChecker.check(interactive: true) }
                } label: {
                    HStack(spacing: 5) {
                        if updateChecker.checking { ProgressView().controlSize(.mini) }
                        Text(updateChecker.checking ? "Verificando…" : "🔄 Verificar atualizações")
                    }
                }
                .disabled(updateChecker.isBusy)
            }

            Divider()

            if let info = updateChecker.availableUpdate {
                VStack(alignment: .leading, spacing: 8) {
                    Text("🎉 Nova versão disponível: \(info.latestVersion)")
                        .anotaiFont(size: 13.5, weight: .bold)
                        .foregroundStyle(CoastalTheme.ok)

                    ScrollView {
                        Text(info.releaseNotes)
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.bodyText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(maxHeight: 150)
                    .background(CoastalTheme.surfaceSoft, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(CoastalTheme.separator, lineWidth: 1))

                    switch updateChecker.installPhase {
                    case .idle:
                        EmptyView()
                    case .downloading(let progress):
                        ProgressView(value: progress)
                        Text("Baixando \(info.zipName)… \(Int((progress * 100).rounded()))%")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    case .preparing:
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Extraindo e validando atualização…")
                                .anotaiTextStyle(.caption)
                                .foregroundStyle(CoastalTheme.secondaryText)
                        }
                    case .installing:
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Substituindo app e reiniciando…")
                                .anotaiTextStyle(.caption)
                                .foregroundStyle(CoastalTheme.secondaryText)
                        }
                    }

                    HStack(spacing: 10) {
                        Button("Atualizar e reiniciar") {
                            updateChecker.installUpdate(isRecording: recordingBlocksUpdate)
                        }
                        .buttonStyle(.anotaiPrimary)
                        .disabled(updateChecker.isBusy || recordingBlocksUpdate)

                        Button("🌐 Ver no GitHub") {
                            updateChecker.openReleasePage()
                        }
                        .disabled(updateChecker.installPhase != .idle)
                    }

                    if recordingBlocksUpdate {
                        Text("Finalize a gravação em andamento antes de atualizar e reiniciar o aplicativo.")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.warnFg)
                    }

                    if let err = updateChecker.errorMessage {
                        Text("❌ \(err)")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.danger)
                    }
                }
            } else if let okMsg = updateChecker.upToDateMessage {
                Text("✅ \(okMsg)")
                    .anotaiFont(size: 13, weight: .medium)
                    .foregroundStyle(CoastalTheme.ok)
            } else if let err = updateChecker.errorMessage {
                Text("❌ \(err)")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.danger)
            } else {
                Text("Clique no botão acima para verificar se há novas versões disponíveis no GitHub.")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)
            }
        }
        .anotaiCard()
    }
}

// MARK: - 7. Servidor MCP

private struct MCPSettingsTab: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var mcpManager: MCPServerManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale

    @State private var selectedGuide: Int = 0
    @State private var showToken: Bool = false
    @State private var copiedToast: String?
    @State private var portText: String = ""

    var body: some View {
        let localURL = "http://127.0.0.1:\(settings.mcpPort)"

        VStack(alignment: .leading, spacing: 4) {
            Text("Servidor MCP (Model Context Protocol)")
                .anotaiTextStyle(.title3, weight: .bold)
                .foregroundStyle(CoastalTheme.text)
            Text("Conecte agentes de IA externos (Gemini Cloud, ChatGPT/Codex, Claude Desktop, Antigravity, Cursor) diretamente às reuniões, transcrições e gravações do AnotAI.")
                .anotaiTextStyle(.caption)
                .foregroundStyle(CoastalTheme.secondaryText)
        }

        // 1. Status do Servidor
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Circle()
                    .fill(mcpManager.isRunning ? CoastalTheme.ok : CoastalTheme.danger)
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 2) {
                    Text(mcpManager.isRunning ? "Servidor MCP Ativo" : "Servidor MCP Inativo")
                        .anotaiFont(size: 14, weight: .bold)
                        .foregroundStyle(CoastalTheme.text)

                    if mcpManager.isRunning {
                        Text("Ouvindo em \(mcpManager.serverURL) • Conexões ativas: \(mcpManager.clientCount)")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    } else if let err = mcpManager.lastError {
                        Text("Erro: \(err)")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.danger)
                    } else {
                        Text("Ative o servidor abaixo para receber conexões locais ou via túnel.")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)
                    }
                }

                Spacer()

                if mcpManager.isRunning {
                    Button("Reiniciar") {
                        mcpManager.restart()
                    }
                    .buttonStyle(.anotaiStandard)
                    .controlSize(.small)
                }
            }

            Divider()

            Toggle("Habilitar Servidor MCP no aplicativo", isOn: Binding(
                get: { settings.mcpEnabled },
                set: { val in
                    settings.mcpEnabled = val
                    if val {
                        mcpManager.start()
                    } else {
                        mcpManager.stop()
                    }
                }
            ))
            .anotaiFont(size: 13, weight: .medium)
            .foregroundStyle(CoastalTheme.text)
        }
        .anotaiCard()

        // 2. Opções de Rede e Segurança
        VStack(alignment: .leading, spacing: 14) {
            Text("Configurações de Rede & Segurança")
                .anotaiFont(size: 13, weight: .bold)
                .foregroundStyle(CoastalTheme.text)

            HStack {
                Text("Porta HTTP / SSE:")
                    .anotaiFont(size: 13)
                    .foregroundStyle(CoastalTheme.bodyText)
                TextField(String(AppVersion.mcpPort), text: $portText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: UIScale.dimension(80, scale: uiScale, min: 72, max: 130))
                    .onAppear {
                        portText = String(settings.mcpPort)
                    }
                    .onSubmit {
                        if let p = Int(portText), p > 1024, p <= 65535 {
                            settings.mcpPort = p
                            mcpManager.restart()
                        } else {
                            portText = String(settings.mcpPort)
                        }
                    }
                Text("(Padrão: \(AppVersion.mcpPort))")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.faintText)
            }

            Toggle("Permitir conexões de outras máquinas / túneis de rede (0.0.0.0)", isOn: Binding(
                get: { settings.mcpAllowRemote },
                set: { val in
                    settings.mcpAllowRemote = val
                    mcpManager.restart()
                }
            ))
            .anotaiFont(size: 12)
            .foregroundStyle(CoastalTheme.bodyText)

            Divider()

            Toggle("Exigir autenticação via Bearer Token", isOn: Binding(
                get: { settings.mcpRequireAuth },
                set: { val in
                    settings.mcpRequireAuth = val
                    if val {
                        settings.ensureMCPAuthToken()
                    }
                    mcpManager.restart()
                }
            ))
            .anotaiFont(size: 13, weight: .medium)
            .foregroundStyle(CoastalTheme.text)

            if settings.mcpRequireAuth || !settings.mcpAuthToken.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Token de Autenticação:")
                        .anotaiTextStyle(.caption, weight: .semibold)
                        .foregroundStyle(CoastalTheme.secondaryText)

                    ScrollView(.horizontal) {
                        Text(showToken ? settings.mcpAuthToken : String(repeating: "•", count: 24))
                            .anotaiFont(size: 12, design: .monospaced)
                            .foregroundStyle(CoastalTheme.text)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .background(CoastalTheme.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))

                    HStack(spacing: 8) {
                        Button {
                            showToken.toggle()
                        } label: {
                            Image(systemName: showToken ? "eye.slash" : "eye")
                                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                                .animation(reduceMotion ? nil : WorkspaceMotion.content, value: showToken)
                        }
                        .buttonStyle(.anotaiPlain)
                        .foregroundStyle(CoastalTheme.secondaryText)
                        .accessibilityLabel(showToken ? "Ocultar token" : "Mostrar token")

                        Button("Copiar Token") {
                            copyToClipboard(settings.ensureMCPAuthToken(), label: "Token copiado!")
                        }
                        .buttonStyle(.anotaiStandard)
                        .controlSize(.small)

                        Button("Gerar Novo") {
                            _ = mcpManager.generateNewToken()
                            copyToClipboard(settings.mcpAuthToken, label: "Novo token gerado e copiado!")
                        }
                        .buttonStyle(.anotaiStandard)
                        .controlSize(.small)
                    }
                }
            }
        }
        .anotaiCard()

        // 3. Guias de Conexão Rápida
        VStack(alignment: .leading, spacing: 14) {
            Text("Como Conectar seu Assistente de IA")
                .anotaiFont(size: 13, weight: .bold)
                .foregroundStyle(CoastalTheme.text)

            Picker("Guia", selection: $selectedGuide) {
                Text("Nuvem (Gemini Cloud e ChatGPT)").tag(0)
                Text("Local (stdio)").tag(1)
                Text("Ferramentas Disponíveis").tag(2)
            }
            .pickerStyle(.menu)

            if selectedGuide == 0 {
                // Nuvem / Web (Gemini Cloud e ChatGPT)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Para conectar assistentes na nuvem (ChatGPT Web ou Gemini Cloud) ao AnotAI no seu Mac:")
                        .anotaiFont(size: 12)
                        .foregroundStyle(CoastalTheme.bodyText)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Passo 1: Crie um túnel seguro no Terminal (Cloudflare Tunnel gratuito):")
                            .anotaiFont(size: 12, weight: .semibold)
                            .foregroundStyle(CoastalTheme.text)

                        let command = "cloudflared tunnel --url \(localURL)"
                        HStack {
                            Text(command)
                                .anotaiFont(size: 11, design: .monospaced)
                                .foregroundStyle(CoastalTheme.text)
                            Spacer()
                            Button("Copiar") {
                                copyToClipboard(command, label: "Comando copiado!")
                            }
                            .controlSize(.mini)
                        }
                        .padding(8)
                        .background(CoastalTheme.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Passo 2: No ChatGPT (Custom GPT / Actions) ou Gemini Cloud:")
                            .anotaiFont(size: 12, weight: .semibold)
                            .foregroundStyle(CoastalTheme.text)

                        Text("• Para **ChatGPT Actions / Custom GPTs**: Cole a URL do OpenAPI abaixo substituindo pelo domínio do seu túnel:")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)

                        HStack {
                            Text("https://<seu-tunnel>.trycloudflare.com/openapi.json")
                                .anotaiFont(size: 11, design: .monospaced)
                                .foregroundStyle(CoastalTheme.text)
                            Spacer()
                            Button("Copiar Endpoint") {
                                copyToClipboard("\(localURL)/openapi.json", label: "Endpoint OpenAPI copiado!")
                            }
                            .controlSize(.mini)
                        }
                        .padding(8)
                        .background(CoastalTheme.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))

                        Text("• Para **Clientes MCP SSE (Gemini Cloud / MCP Connector)**: Use a URL de SSE:")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.secondaryText)

                        HStack {
                            Text("https://<seu-tunnel>.trycloudflare.com/sse")
                                .anotaiFont(size: 11, design: .monospaced)
                                .foregroundStyle(CoastalTheme.text)
                            Spacer()
                            Button("Copiar SSE") {
                                copyToClipboard("\(localURL)/sse", label: "Endpoint SSE copiado!")
                            }
                            .controlSize(.mini)
                        }
                        .padding(8)
                        .background(CoastalTheme.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            } else if selectedGuide == 1 {
                // Local / stdio (Claude Desktop, Antigravity, Cursor, Gemini CLI)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Adicione este JSON ao arquivo de configuração MCP do seu cliente, como Claude Desktop, Codex, Antigravity ou Cursor (por exemplo, `claude_desktop_config.json` ou `mcp.json`).")
                        .anotaiFont(size: 12)
                        .foregroundStyle(CoastalTheme.bodyText)

                    let appPath = Bundle.main.executablePath ?? "/Applications/AnotAI.app/Contents/MacOS/AnotAI"
                    let stdioJSON = """
                    {
                      "mcpServers": {
                        "anotai": {
                          "command": "\(appPath)",
                          "args": ["--mcp"]
                        }
                      }
                    }
                    """

                    VStack(alignment: .trailing, spacing: 6) {
                        ScrollView(.horizontal) {
                            Text(stdioJSON)
                                .anotaiFont(size: 11, design: .monospaced)
                                .foregroundStyle(CoastalTheme.text)
                                .fixedSize()
                                .padding(10)
                        }
                        .background(CoastalTheme.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))

                        HStack {
                            Text("Ou conecte via SSE local: `\(localURL)/sse`")
                                .anotaiTextStyle(.caption2)
                                .foregroundStyle(CoastalTheme.faintText)
                            Spacer()
                            Button("Copiar Configuração JSON") {
                                copyToClipboard(stdioJSON, label: "Configuração JSON copiada!")
                            }
                            .controlSize(.small)
                        }
                    }
                }
            } else {
                // Ferramentas Disponíveis
                VStack(alignment: .leading, spacing: 8) {
                    Text("15 Ferramentas Prontas para Uso:")
                        .anotaiFont(size: 12, weight: .bold)
                        .foregroundStyle(CoastalTheme.text)

                    let toolList: [(String, String)] = [
                        ("list_meetings", "Lista reuniões com título, data, duração e categoria."),
                        ("get_meeting", "Obtém detalhes, notas, Resumo por IA e transcrição completa com falantes."),
                        ("search_meetings", "Busca rápida em títulos, anotações, resumos por IA e falas do áudio."),
                        ("create_meeting", "Cria uma nova reunião com anotações e modelo."),
                        ("update_notes", "Atualiza ou anexa anotações em Markdown."),
                        ("set_enhanced_notes", "Salva o Resumo por IA gerado pelo assistente."),
                        ("enhance_meeting", "Dispara o modelo de IA do AnotAI para gerar o Resumo por IA."),
                        ("delete_meeting", "Move a reunião para a Lixeira do macOS."),
                        ("list_categories", "Lista categorias de reuniões existentes."),
                        ("create_category", "Cria uma nova categoria."),
                        ("list_templates", "Lista os templates do Resumo por IA (Executivo, Standup, 1:1, etc.)."),
                        ("get_recording_status", "Verifica se o AnotAI está gravando agora e duração."),
                        ("start_recording", "Inicia uma nova gravação no aplicativo."),
                        ("stop_recording", "Para a gravação ativa e finaliza o Resumo por IA."),
                        ("get_live_transcript", "Lê o texto transcrito em tempo real durante a gravação.")
                    ]

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(toolList, id: \.0) { tool in
                            HStack(alignment: .top, spacing: 6) {
                                Text("`\(tool.0)`")
                                    .anotaiFont(size: 11, weight: .semibold, design: .monospaced)
                                    .foregroundStyle(CoastalTheme.accent)
                                    .frame(width: UIScale.dimension(150, scale: uiScale, min: 135, max: 245), alignment: .leading)
                                Text(tool.1)
                                    .anotaiTextStyle(.caption)
                                    .foregroundStyle(CoastalTheme.bodyText)
                            }
                        }
                    }
                }
            }

            if let toast = copiedToast {
                Text("✅ \(toast)")
                    .anotaiTextStyle(.caption, weight: .semibold)
                    .foregroundStyle(CoastalTheme.ok)
            }
        }
        .anotaiCard()
    }

    private func copyToClipboard(_ text: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        withAnimation(reduceMotion ? nil : WorkspaceMotion.content) {
            copiedToast = label
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation(reduceMotion ? nil : WorkspaceMotion.content) {
                if copiedToast == label {
                    copiedToast = nil
                }
            }
        }
    }
}
