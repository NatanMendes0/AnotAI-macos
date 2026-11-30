import SwiftUI
import AppKit

struct GeneralAssistantState {
    var messages: [AssistantMessage] = []
    var question = ""
    var thinking = false
    var activeTool: String?
    var error: String?
}

struct AssistantChatView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var recorder: RecordingController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale
    @FocusState private var fieldFocused: Bool

    @Binding var state: GeneralAssistantState
    private let endID = "general-assistant-end"

    private var canSend: Bool {
        settings.hasAIConfigured && !state.thinking
    }

    private var hasQuestion: Bool {
        !state.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            conversation
            Divider()
            composer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .anotaiFont(size: 16, weight: .semibold)
                .foregroundStyle(CoastalTheme.accent)
                .frame(
                    width: UIScale.dimension(32, scale: uiScale, min: 28, max: 50),
                    height: UIScale.dimension(32, scale: uiScale, min: 28, max: 50)
                )
                .background(CoastalTheme.accentSoft, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Assistente Geral (MCP)")
                    .anotaiFont(size: 16, weight: .semibold)
                    .foregroundStyle(CoastalTheme.text)
                Text("Consulte ou atualize qualquer reunião usando \(settings.activeProviderSummary) + ferramentas MCP")
                    .anotaiFont(size: 11.5)
                    .foregroundStyle(CoastalTheme.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if !state.messages.isEmpty {
                Button("Limpar") {
                    state.messages = []
                    state.error = nil
                }
                .buttonStyle(.anotaiStandard)
                .controlSize(.small)
                .disabled(state.thinking)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(CoastalTheme.surface)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if state.messages.isEmpty {
                        emptyState
                    }

                    ForEach(state.messages) { msg in
                        VStack(alignment: .leading, spacing: 5) {
                            if msg.role == "assistant", !msg.toolsUsed.isEmpty {
                                Label(
                                    "Consultou MCP: \(msg.toolsUsed.joined(separator: ", "))",
                                    systemImage: "wrench.and.screwdriver"
                                )
                                .anotaiFont(size: 10.5, weight: .medium)
                                .foregroundStyle(CoastalTheme.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(CoastalTheme.accentSoft, in: RoundedRectangle(cornerRadius: 6))
                            }
                            ChatBubble(role: msg.role, text: msg.text)
                        }
                    }

                    if state.thinking {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.mini)
                            Text(state.activeTool.map { "Executando `\($0)` via MCP…" } ?? "Consultando reuniões…")
                                .anotaiTextStyle(.caption)
                                .foregroundStyle(CoastalTheme.secondaryText)
                        }
                    }

                    if let error = state.error {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }

                    Color.clear.frame(height: 1).id(endID)
                }
                .padding(18)
            }
            .defaultScrollAnchor(state.messages.isEmpty ? .top : .bottom)
            .onChange(of: state.messages.last?.id) { _, _ in
                scrollToLatest(using: proxy)
            }
            .onChange(of: state.thinking) { _, _ in
                scrollToLatest(using: proxy)
            }
        }
    }

    private func scrollToLatest(using proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : WorkspaceMotion.content) {
            proxy.scrollTo(endID, anchor: .bottom)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .anotaiFont(size: 21)
                .foregroundStyle(CoastalTheme.accent)
                .accessibilityHidden(true)
            Text("Converse com todo o seu histórico de reuniões")
                .anotaiFont(size: 16, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)
            Text(settings.hasAIConfigured
                 ? "O assistente consulta as ferramentas MCP do AnotAI em tempo real usando o provedor de IA configurado por você (leitura e escrita)."
                 : "Configure um provedor de IA em Configurações → Modelos de IA para conversar com suas reuniões.")
                .anotaiFont(size: 13)
                .foregroundStyle(CoastalTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(CoastalTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10))
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if settings.hasAIConfigured {
                suggestions
            } else {
                Button("Configurar IA…") {
                    UserDefaults.standard.set("ai", forKey: "settingsSelectedTab")
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "settings")
                }
                .buttonStyle(.anotaiLink)
            }

            HStack(alignment: .bottom, spacing: 9) {
                TextField(
                    "Pergunte sobre suas reuniões ou peça uma ação no MCP…",
                    text: $state.question,
                    prompt: Text("Pergunte sobre suas reuniões ou peça uma ação no MCP…").foregroundStyle(CoastalTheme.faintText),
                    axis: .vertical
                )
                    .textFieldStyle(.plain)
                    .anotaiFont(size: 13)
                    .foregroundStyle(CoastalTheme.text)
                    .lineLimit(1...4)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(fieldFocused ? CoastalTheme.accent : CoastalTheme.border, lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                    .focused($fieldFocused)
                    .onSubmit { send() }
                    .disabled(!settings.hasAIConfigured)

                Button {
                    send()
                } label: {
                    Label("Enviar pergunta", systemImage: "arrow.up")
                        .labelStyle(.iconOnly)
                        .anotaiFont(size: 13, weight: .semibold)
                        .foregroundStyle(CoastalTheme.btnInkFg)
                        .frame(
                            width: UIScale.dimension(34, scale: uiScale, min: 30, max: 52),
                            height: UIScale.dimension(34, scale: uiScale, min: 30, max: 52)
                        )
                        .background(CoastalTheme.btnInkBg, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.anotaiPlain)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Enviar pergunta (⌘↩)")
                .disabled(!canSend || !hasQuestion)
            }
        }
        .padding(14)
        .background(CoastalTheme.surfaceSoft)
    }

    private var suggestions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                suggestionChip("Últimas 13 reuniões", prompt: "Quais foram as minhas últimas 13 reuniões e sobre o que elas foram?")
                suggestionChip("Decisões e pendências", prompt: "Busque nas minhas reuniões recentes as principais decisões e ações pendentes.")
                suggestionChip("Listar categorias", prompt: "Liste minhas categorias de reuniões e quantas reuniões há em cada uma.")
                suggestionChip("Status da gravação", prompt: "Qual é o status atual da gravação no AnotAI?")
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    suggestionChip("Últimas 13 reuniões", prompt: "Quais foram as minhas últimas 13 reuniões e sobre o que elas foram?")
                    suggestionChip("Decisões e pendências", prompt: "Busque nas minhas reuniões recentes as principais decisões e ações pendentes.")
                }
                HStack(spacing: 6) {
                    suggestionChip("Listar categorias", prompt: "Liste minhas categorias de reuniões e quantas reuniões há em cada uma.")
                    suggestionChip("Status da gravação", prompt: "Qual é o status atual da gravação no AnotAI?")
                }
            }
        }
        .disabled(!canSend)
    }

    private func suggestionChip(_ title: String, prompt: String) -> some View {
        Button {
            send(custom: prompt)
        } label: {
            Text(title)
                .anotaiFont(size: 11, weight: .medium)
                .foregroundStyle(CoastalTheme.secondaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(CoastalTheme.separator, lineWidth: 1)
                        .allowsHitTesting(false)
                }
        }
        .buttonStyle(.anotaiPlain)
    }

    private func send(custom: String? = nil) {
        let question = (custom ?? state.question).trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend, !question.isEmpty else { return }

        if custom == nil { state.question = "" }
        state.error = nil
        state.thinking = true
        state.activeTool = nil
        let historySnapshot = state.messages
        state.messages.append(AssistantMessage(role: "user", text: question))

        Task {
            defer {
                state.thinking = false
                state.activeTool = nil
            }
            do {
                let agent = MCPAssistant(store: store, settings: settings, recorder: recorder)
                let result = try await agent.ask(history: historySnapshot, question: question) { toolName in
                    state.activeTool = toolName
                }
                state.messages.append(
                    AssistantMessage(role: "assistant", text: result.answer, toolsUsed: result.toolsUsed)
                )
            } catch {
                state.error = error.localizedDescription
            }
        }
    }
}
