import SwiftUI
import AppKit

struct AssistantChatView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var recorder: RecordingController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale
    @FocusState private var fieldFocused: Bool
    @ObservedObject var conversations: AssistantConversationStore
    @State private var historySearch = ""
    @State private var showingHistory = false
    @State private var renaming: AssistantConversation?
    @State private var renamedTitle = ""
    @State private var deleting: AssistantConversation?

    private var selected: AssistantConversation? { conversations.selectedConversation }
    private var canSend: Bool {
        settings.hasAIConfigured && store.canWrite && conversations.canWrite && !conversations.isResponding
    }
    private var question: Binding<String> {
        Binding(get: { selected?.draft ?? "" }, set: { value in
            if conversations.selectedID == nil { _ = conversations.newConversation() }
            conversations.updateDraft(value)
        })
    }
    private var readingWidth: CGFloat { UIScale.dimension(760, scale: uiScale, min: 680, max: 1080) }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= UIScale.dimension(900, scale: uiScale, min: 850, max: 1250)
            VStack(spacing: 0) {
                header(showingHistoryButton: !wide)
                Divider()
                if let error = conversations.storageError {
                    HStack(alignment: .top, spacing: 8) {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("Tentar novamente") { conversations.reload() }
                    }
                    .anotaiFont(size: 12)
                    .foregroundStyle(CoastalTheme.danger)
                    .padding(12)
                    .background(CoastalTheme.dangerSoft)
                }
                HStack(spacing: 0) {
                    if wide {
                        history.frame(width: UIScale.dimension(220, scale: uiScale, min: 205, max: 300))
                        Divider()
                    }
                    VStack(spacing: 0) {
                        conversation
                        Divider()
                        composer
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)
                }
            }
        }
        .alert("Renomear conversa", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Título", text: $renamedTitle)
            Button("Cancelar", role: .cancel) { renaming = nil }
            Button("Salvar") {
                if let renaming { conversations.rename(renaming.id, to: renamedTitle) }
                renaming = nil
            }
        }
        .alert("Excluir conversa?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Cancelar", role: .cancel) { deleting = nil }
            Button("Excluir", role: .destructive) {
                if let deleting { conversations.delete(deleting.id) }
                deleting = nil
            }
        } message: {
            Text("As mensagens de “\(deleting?.title ?? "")” serão removidas do histórico.")
        }
        .onAppear {
            if conversations.selectedID == nil { _ = conversations.newConversation() }
        }
    }

    private func header(showingHistoryButton: Bool) -> some View {
        HStack(spacing: 10) {
            if showingHistoryButton {
                Button { showingHistory.toggle() } label: {
                    Label("Histórico de conversas", systemImage: "sidebar.left").labelStyle(.iconOnly)
                }
                .help("Abrir histórico de conversas")
                .popover(isPresented: $showingHistory, arrowEdge: .bottom) {
                    history.frame(width: 300, height: 440)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Assistente geral").anotaiFont(size: 16, weight: .semibold).foregroundStyle(CoastalTheme.text)
                Text(selected?.title ?? "Suas reuniões, em uma conversa")
                    .anotaiFont(size: 11.5).foregroundStyle(CoastalTheme.secondaryText).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(action: newConversation) {
                Label("Nova conversa", systemImage: "square.and.pencil").anotaiFont(size: 12, weight: .medium)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .help("Nova conversa (⇧⌘N)")
            .disabled(!conversations.canWrite)
        }
        .padding(.horizontal, 16).padding(.vertical, 14).background(CoastalTheme.surface)
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Conversas").anotaiFont(size: 13, weight: .semibold).foregroundStyle(CoastalTheme.text)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Buscar conversas…", text: $historySearch)
                    .textFieldStyle(.plain).accessibilityLabel("Buscar no histórico de conversas")
            }
            .anotaiFont(size: 12).foregroundStyle(CoastalTheme.secondaryText).padding(8)
            .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(CoastalTheme.separator))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    let results = conversations.search(historySearch)
                    if results.isEmpty {
                        Text(historySearch.isEmpty ? "Suas conversas ficam salvas aqui." : "Nenhuma conversa encontrada.")
                            .anotaiFont(size: 12).foregroundStyle(CoastalTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
                    }
                    ForEach(results) { item in historyRow(item) }
                }
            }
            Text("Histórico salvo na sua biblioteca").anotaiFont(size: 10.5).foregroundStyle(CoastalTheme.faintText)
        }
        .padding(12).frame(maxHeight: .infinity, alignment: .top).background(CoastalTheme.surfaceSoft)
    }

    private func historyRow(_ item: AssistantConversation) -> some View {
        Button {
            conversations.select(item.id)
            showingHistory = false
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 5) {
                    Text(item.title).anotaiFont(size: 12, weight: .medium).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if conversations.isResponding(to: item.id) {
                        ProgressView().controlSize(.mini).accessibilityLabel("Resposta em andamento")
                    }
                }
                Text(item.preview).anotaiFont(size: 11).foregroundStyle(CoastalTheme.secondaryText).lineLimit(1)
                Text(item.updatedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .anotaiFont(size: 10).foregroundStyle(CoastalTheme.faintText)
            }
            .foregroundStyle(CoastalTheme.text).padding(.trailing, 22).padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(item.id == conversations.selectedID ? CoastalTheme.accentSoft : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
        }
        .buttonStyle(.anotaiPlain)
        .accessibilityAddTraits(item.id == conversations.selectedID ? .isSelected : [])
        .contextMenu {
            historyActions(item)
        }
        .overlay(alignment: .topTrailing) {
            Menu { historyActions(item) } label: {
                Image(systemName: "ellipsis").anotaiFont(size: 12)
            }
            .menuStyle(.borderlessButton).fixedSize()
            .help("Opções de \(item.title)")
            .accessibilityLabel("Opções da conversa \(item.title)")
            .padding(.top, 10).padding(.trailing, 8)
        }
    }

    @ViewBuilder
    private func historyActions(_ item: AssistantConversation) -> some View {
        Button("Renomear…") { renamedTitle = item.title; renaming = item }
        Button("Excluir conversa…", role: .destructive) { deleting = item }
            .disabled(conversations.isResponding(to: item.id))
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if selected?.messages.isEmpty != false { emptyState }
                    ForEach(selected?.messages ?? []) { message in
                        AssistantMessageRow(message: message)
                            .transition(reduceMotion || message.role != "assistant" ? .identity : WorkspaceMotion.assistantReplyTransition)
                            .id(message.id)
                    }
                    if conversations.isResponding {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(conversations.selectedID.flatMap { conversations.activeTools[$0] } == nil
                                 ? "Preparando resposta…" : "Consultando suas reuniões…")
                                .anotaiFont(size: 12).foregroundStyle(CoastalTheme.secondaryText)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if let error = selected?.responseError {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(CoastalTheme.danger)
                                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                            if selected?.messages.last?.role == "user" {
                                Button("Tentar novamente") { send(retry: true) }.disabled(!canSend)
                            }
                        }
                        .anotaiFont(size: 12)
                    }
                    Color.clear.frame(height: 1).id("assistant-end")
                }
                .padding(24).frame(maxWidth: readingWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .top)
                .animation(reduceMotion ? nil : WorkspaceMotion.assistantReply, value: selected?.messages.last?.id)
            }
            .defaultScrollAnchor(.top)
            .onAppear { scrollToLastMessage(proxy, animated: false) }
            .onChange(of: selected?.messages.last?.id) { _, _ in scrollToLastMessage(proxy, animated: true) }
            .onChange(of: conversations.isResponding) { _, responding in
                if responding { proxy.scrollTo("assistant-end", anchor: .bottom) }
            }
        }
        .id(conversations.selectedID).frame(maxWidth: .infinity, maxHeight: .infinity).background(CoastalTheme.surface)
    }

    private func scrollToLastMessage(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let id = selected?.messages.last?.id else { return }
        withAnimation(!animated || reduceMotion ? nil : WorkspaceMotion.content) { proxy.scrollTo(id, anchor: .top) }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            BrandIcon(size: 48)
            Text("O que vamos encontrar nas suas notas?")
                .anotaiFont(size: 24, weight: .semibold).foregroundStyle(CoastalTheme.text)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(settings.hasAIConfigured
                 ? "Consulte decisões, encontre pendências ou organize suas reuniões. Comece uma conversa e retome quando quiser."
                 : "Configure um provedor em Modelos de IA para conversar sobre suas notas e reuniões.")
                .anotaiFont(size: 13).foregroundStyle(CoastalTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if settings.hasAIConfigured {
                VStack(alignment: .leading, spacing: 8) {
                    suggestion("Resumir reuniões recentes", icon: "text.alignleft",
                               prompt: "Quais foram minhas reuniões mais recentes? Resuma os principais assuntos de cada uma.")
                    suggestion("Encontrar decisões e pendências", icon: "checklist",
                               prompt: "Busque nas minhas reuniões recentes as principais decisões e ações pendentes.")
                    suggestion("Organizar minhas categorias", icon: "folder",
                               prompt: "Liste minhas categorias e quantas reuniões há em cada uma.")
                }.padding(.top, 6)
            }
        }
        .padding(.vertical, 24).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func suggestion(_ title: String, icon: String, prompt: String) -> some View {
        Button { send(custom: prompt) } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(CoastalTheme.accent).frame(width: 18).accessibilityHidden(true)
                Text(title).foregroundStyle(CoastalTheme.text).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.left").foregroundStyle(CoastalTheme.faintText).accessibilityHidden(true)
            }
            .anotaiFont(size: 12).padding(12)
            .background(CoastalTheme.surfaceSoft, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(CoastalTheme.separator))
        }
        .buttonStyle(.anotaiPlain).disabled(!canSend)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !settings.hasAIConfigured {
                Button("Configurar IA…") {
                    UserDefaults.standard.set("ai", forKey: "settingsSelectedTab")
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "settings")
                }.buttonStyle(.anotaiLink)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Pergunte sobre suas notas e reuniões…", text: question, axis: .vertical)
                    .textFieldStyle(.plain).anotaiFont(size: 13).foregroundStyle(CoastalTheme.text).lineLimit(1...6)
                    .focused($fieldFocused).onSubmit { send() }
                    .disabled(!settings.hasAIConfigured || !store.canWrite || !conversations.canWrite)
                    .accessibilityLabel("Mensagem para o assistente geral")
                if conversations.isResponding {
                    Button { conversations.stopReply() } label: {
                        Image(systemName: "stop.fill").frame(width: 30, height: 30)
                    }.help("Interromper resposta").accessibilityLabel("Interromper resposta")
                } else {
                    Button { send() } label: {
                        Image(systemName: "arrow.up").anotaiFont(size: 13, weight: .semibold)
                            .foregroundStyle(CoastalTheme.btnInkFg).frame(width: 32, height: 32)
                            .background(CoastalTheme.btnInkBg, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.anotaiPlain).keyboardShortcut(.return, modifiers: .command)
                    .help("Enviar mensagem (⌘↩)").accessibilityLabel("Enviar mensagem")
                    .disabled(!canSend || question.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(12).background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(fieldFocused ? CoastalTheme.accent : CoastalTheme.border))
            HStack {
                Text(settings.activeProviderSummary).lineLimit(1)
                Spacer(minLength: 8)
                Text("⌘↩ para enviar").fixedSize()
            }.anotaiFont(size: 10.5).foregroundStyle(CoastalTheme.faintText)
        }
        .padding(.horizontal, 20).padding(.vertical, 14).frame(maxWidth: readingWidth)
        .frame(maxWidth: .infinity).background(CoastalTheme.surfaceSoft)
    }

    private func newConversation() {
        _ = conversations.newConversation()
        historySearch = ""
        showingHistory = false
        fieldFocused = true
    }

    private func send(custom: String? = nil, retry: Bool = false) {
        let text = retry ? selected?.messages.last?.text ?? "" : custom ?? question.wrappedValue
        guard canSend, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              store.beginLibraryWork() else { return }
        let started = conversations.send(text, retry: retry) { history, question, activity in
            defer { store.endLibraryWork() }
            let agent = MCPAssistant(store: store, settings: settings, recorder: recorder)
            return try await agent.ask(history: history, question: question, onToolActivity: activity)
        }
        if !started { store.endLibraryWork() }
    }
}

private struct AssistantMessageRow: View {
    let message: AssistantMessage

    var body: some View {
        VStack(alignment: message.role == "user" ? .trailing : .leading, spacing: 8) {
            HStack(spacing: 7) {
                if message.role == "user" { Spacer(minLength: 0) }
                Text(message.role == "user" ? "Você" : "AnotAI").anotaiFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(CoastalTheme.secondaryText)
                Text(message.date, format: .dateTime.hour().minute()).anotaiFont(size: 10.5).foregroundStyle(CoastalTheme.faintText)
                if message.role != "user" { Spacer(minLength: 0) }
            }
            if message.role == "user" {
                Text(message.text).anotaiFont(size: 13).foregroundStyle(CoastalTheme.text)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(12)
                    .background(CoastalTheme.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.leading, 32).frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                MarkdownView(markdown: message.text).frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(message.text, forType: .string)
                    } label: { Label("Copiar", systemImage: "doc.on.doc") }
                    .buttonStyle(.anotaiLink).help("Copiar resposta")
                    if !message.toolsUsed.isEmpty {
                        DisclosureGroup("\(message.toolsUsed.count) ferramentas utilizadas") {
                            Text(message.toolsUsed.joined(separator: " · "))
                                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }.anotaiFont(size: 10.5).foregroundStyle(CoastalTheme.secondaryText)
            }
        }.frame(maxWidth: .infinity)
    }
}
