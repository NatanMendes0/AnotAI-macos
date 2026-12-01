import SwiftUI
import AppKit

struct MeetingChatState {
    var question = ""
    var thinking = false
    var error: String?
}

struct AskView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale
    @FocusState private var fieldFocused: Bool

    let meetingID: UUID
    @Binding var chat: MeetingChatState
    let isActive: Bool

    private let endOfConversation = "chat-end"

    private var canSend: Bool {
        settings.hasAIConfigured && store.canWrite && !chat.thinking
    }

    private var hasQuestion: Bool {
        !chat.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let messages = store.meeting(meetingID)?.chat ?? []

        VStack(spacing: 0) {
            conversation(messages)

            Divider()
            VStack(alignment: .leading, spacing: 9) {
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
                        "Pergunte sobre a reunião…",
                        text: $chat.question,
                        prompt: Text("Pergunte sobre a reunião…").foregroundStyle(CoastalTheme.faintText),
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
                        .disabled(!settings.hasAIConfigured || !store.canWrite)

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
                    .disabled(!isActive || !canSend || !hasQuestion)
                }
            }
            .padding(12)
            .background(CoastalTheme.surfaceSoft)
        }
        .onChange(of: isActive) { _, active in
            if !active { fieldFocused = false }
        }
    }

    private func conversation(_ messages: [ChatMessage]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if messages.isEmpty {
                        emptyState
                    }

                    ForEach(messages) { message in
                        ChatBubble(role: message.role, text: message.text)
                            .transition(reduceMotion || message.role != "assistant" ? .identity : WorkspaceMotion.assistantReplyTransition)
                    }

                    if chat.thinking {
                        HStack(spacing: 7) {
                            ProgressView().controlSize(.mini)
                            Text("Analisando reunião…")
                                .anotaiTextStyle(.caption)
                                .foregroundStyle(CoastalTheme.secondaryText)
                        }
                    }
                    if let error = chat.error {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }

                    Color.clear.frame(height: 1).id(endOfConversation)
                }
                .padding(14)
                .animation(reduceMotion || !isActive ? nil : WorkspaceMotion.assistantReply, value: messages.last?.id)
            }
            .defaultScrollAnchor(messages.isEmpty ? .top : .bottom)
            .onChange(of: messages.last?.id) { _, _ in
                scrollToLatest(using: proxy)
            }
            .onChange(of: chat.thinking) { _, _ in
                scrollToLatest(using: proxy)
            }
        }
    }

    private func scrollToLatest(using proxy: ScrollViewProxy) {
        withAnimation(reduceMotion || !isActive ? nil : WorkspaceMotion.content) {
            proxy.scrollTo(endOfConversation, anchor: .bottom)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .anotaiFont(size: 19)
                .foregroundStyle(CoastalTheme.accent)
                .accessibilityHidden(true)
            Text("Pergunte sobre esta reunião")
                .anotaiFont(size: 15, weight: .semibold)
                .foregroundStyle(CoastalTheme.text)
            Text(settings.hasAIConfigured
                 ? "Consulte decisões, próximos passos ou um ponto da conversa."
                 : "Configure um provedor de IA para usar as notas e a transcrição nas respostas.")
                .anotaiFont(size: 12.5)
                .foregroundStyle(CoastalTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(CoastalTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10))
    }

    private var suggestions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                suggestion("Plano de ação", prompt: "Liste todos os itens de ação, responsáveis e prazos combinados nesta reunião.")
                suggestion("E-mail de follow-up", prompt: "Escreva um e-mail curto de follow-up resumindo os principais pontos e próximos passos.")
            }

            VStack(alignment: .leading, spacing: 6) {
                suggestion("Plano de ação", prompt: "Liste todos os itens de ação, responsáveis e prazos combinados nesta reunião.")
                suggestion("E-mail de follow-up", prompt: "Escreva um e-mail curto de follow-up resumindo os principais pontos e próximos passos.")
            }
        }
        .disabled(!canSend)
    }

    private func suggestion(_ title: String, prompt: String) -> some View {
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
        let question = (custom ?? chat.question).trimmingCharacters(in: .whitespacesAndNewlines)
        guard isActive, canSend, !question.isEmpty,
              let meeting = store.meeting(meetingID), store.beginLibraryWork() else { return }

        if custom == nil { chat.question = "" }
        chat.error = nil
        chat.thinking = true
        store.appendChat(meetingID, message: ChatMessage(role: "user", text: question))

        Task {
            defer {
                chat.thinking = false
                store.endLibraryWork()
            }
            do {
                let answer = try await Enhancer(settings: settings).ask(
                    meeting: meeting,
                    history: meeting.chat,
                    question: question
                )
                store.appendChat(meetingID, message: ChatMessage(role: "assistant", text: answer))
            } catch {
                chat.error = error.localizedDescription
            }
        }
    }
}

struct ChatBubble: View {
    let role: String
    let text: String

    var body: some View {
        if role == "user" {
            HStack {
                Spacer(minLength: 24)
                Text(text)
                    .anotaiFont(size: 13)
                    .foregroundStyle(CoastalTheme.text)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(CoastalTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10))
                    .textSelection(.enabled)
            }
        } else {
            MarkdownView(markdown: text)
        }
    }
}
