import Foundation
import SwiftUI

struct AssistantConversation: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = "Nova conversa"
    var createdAt = Date()
    var updatedAt = Date()
    var messages: [AssistantMessage] = []
    var draft = ""
    var awaitingResponse = false
    var responseError: String?

    var preview: String {
        guard let text = messages.last?.text else { return "Comece uma conversa sobre suas reuniões" }
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let line = lines.first { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("```") }
            ?? lines.first(where: { !$0.isEmpty }) ?? ""
        let plain = line.trimmingCharacters(in: CharacterSet(charactersIn: "#>*- []"))
            .replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        return String(plain.prefix(160))
    }
}

struct AssistantConversationArchive: Codable, Equatable {
    static let filename = "assistant-conversations.json"
    var version = 1
    var selectedID: UUID?
    var conversations: [AssistantConversation] = []

    static func read(from url: URL) throws -> Self {
        let archive = try JSONDecoder.anotai.decode(Self.self, from: Data(contentsOf: url))
        guard archive.version == 1,
              Set(archive.conversations.map(\.id)).count == archive.conversations.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return archive
    }
}

/// Each reply captures its conversation ID. Switching screens or starting another
/// conversation never redirects an in-flight response into the selected chat.
@MainActor
final class AssistantConversationStore: ObservableObject {
    typealias Reply = (answer: String, toolsUsed: [String])
    typealias Responder = @MainActor ([AssistantMessage], String, @escaping @MainActor (String) -> Void) async throws -> Reply

    @Published private(set) var archive = AssistantConversationArchive()
    @Published private(set) var activeTools: [UUID: String] = [:]
    @Published private(set) var storageError: String?
    private(set) var storageURL: URL?
    private var loadFailed = false
    private var replies: [UUID: Task<Void, Never>] = [:]

    var conversations: [AssistantConversation] {
        archive.conversations.sorted { $0.updatedAt > $1.updatedAt }
    }
    var selectedID: UUID? { archive.selectedID }
    var selectedConversation: AssistantConversation? { conversation(selectedID) }
    var canWrite: Bool { storageURL != nil && !loadFailed }
    var isResponding: Bool { selectedID.map { replies[$0] != nil } ?? false }

    init(libraryRoot: URL? = nil) {
        if let libraryRoot { openLibrary(libraryRoot) }
    }

    func conversation(_ id: UUID?) -> AssistantConversation? {
        archive.conversations.first { $0.id == id }
    }

    func reload() {
        guard let root = storageURL?.deletingLastPathComponent() else { return }
        if !loadFailed {
            flush()
            return
        }
        storageURL = nil
        openLibrary(root)
    }

    func isResponding(to id: UUID) -> Bool { replies[id] != nil }

    func openLibrary(_ root: URL?) {
        let nextURL = root?.appendingPathComponent(AssistantConversationArchive.filename)
        guard nextURL != storageURL else { return }
        flush()
        // LibraryController prevents changes while a reply holds a library lease.
        for reply in replies.values { reply.cancel() }
        replies = [:]
        activeTools = [:]
        storageURL = nextURL
        archive = AssistantConversationArchive()
        storageError = nil
        loadFailed = false
        guard let nextURL else { return }
        do {
            if FileManager.default.fileExists(atPath: nextURL.path) {
                archive = try AssistantConversationArchive.read(from: nextURL)
            } else if FileManager.default.fileExists(atPath: nextURL.deletingLastPathComponent()
                .appendingPathComponent(".\(AssistantConversationArchive.filename).icloud").path) {
                throw CocoaError(.fileReadNoSuchFile)
            }
            for index in archive.conversations.indices where archive.conversations[index].awaitingResponse {
                archive.conversations[index].awaitingResponse = false
                archive.conversations[index].responseError = "A resposta foi interrompida ao fechar o app. Você pode tentar novamente."
            }
            if conversation(selectedID) == nil { archive.selectedID = conversations.first?.id }
            flush()
        } catch {
            loadFailed = true
            storageError = "Não foi possível abrir o histórico. O arquivo foi preservado. \(error.localizedDescription)"
        }
    }

    @discardableResult
    func newConversation() -> UUID? {
        guard canWrite else { return nil }
        if let empty = conversations.first(where: {
            $0.title == "Nova conversa" && $0.messages.isEmpty && $0.draft.isEmpty && !isResponding(to: $0.id)
        }) {
            select(empty.id)
            return empty.id
        }
        let conversation = AssistantConversation()
        archive.conversations.append(conversation)
        archive.selectedID = conversation.id
        flush()
        return conversation.id
    }

    func select(_ id: UUID) {
        guard conversation(id) != nil else { return }
        archive.selectedID = id
        flush()
    }

    func updateDraft(_ value: String) {
        guard canWrite, let index = selectedIndex else { return }
        archive.conversations[index].draft = value
        flush()
    }

    func rename(_ id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canWrite, !trimmed.isEmpty, let index = index(for: id) else { return }
        archive.conversations[index].title = String(trimmed.prefix(100))
        flush()
    }

    func delete(_ id: UUID) {
        guard canWrite, !isResponding(to: id) else { return }
        archive.conversations.removeAll { $0.id == id }
        if selectedID == id { archive.selectedID = conversations.first?.id }
        flush()
    }

    func search(_ query: String) -> [AssistantConversation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return conversations }
        return conversations.filter { conversation in
            conversation.title.localizedStandardContains(trimmed)
                || conversation.messages.contains { $0.text.localizedStandardContains(trimmed) }
        }
    }

    /// Persist the question before doing any network work. Retrying reuses that
    /// question instead of adding duplicate user messages to the history.
    @discardableResult
    func send(_ question: String, retry: Bool = false, using responder: @escaping Responder) -> Bool {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canWrite, !question.isEmpty else { return false }
        if selectedID == nil { _ = newConversation() }
        guard let index = selectedIndex, let id = selectedID, !isResponding(to: id) else { return false }
        var history = archive.conversations[index].messages
        if retry {
            guard history.last?.role == "user", history.last?.text == question else { return false }
            history.removeLast()
        } else {
            if history.isEmpty && archive.conversations[index].title == "Nova conversa" {
                archive.conversations[index].title = Self.title(for: question)
            }
            archive.conversations[index].messages.append(AssistantMessage(role: "user", text: question))
            archive.conversations[index].draft = ""
        }
        archive.conversations[index].awaitingResponse = true
        archive.conversations[index].responseError = nil
        archive.conversations[index].updatedAt = Date()
        guard flush() else {
            archive.conversations[index].awaitingResponse = false
            archive.conversations[index].responseError = "A pergunta não foi enviada porque o histórico não pôde ser salvo."
            return false
        }
        let destination = storageURL
        replies[id] = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.storageURL == destination {
                    self.replies[id] = nil
                    self.activeTools[id] = nil
                    self.objectWillChange.send()
                }
            }
            do {
                let result = try await responder(history, question) { [weak self] tool in
                    guard let self, self.storageURL == destination else { return }
                    self.activeTools[id] = tool
                }
                try Task.checkCancellation()
                guard self.storageURL == destination, let index = self.index(for: id) else { return }
                self.archive.conversations[index].messages.append(
                    AssistantMessage(role: "assistant", text: result.answer, toolsUsed: result.toolsUsed)
                )
                self.archive.conversations[index].awaitingResponse = false
                self.archive.conversations[index].updatedAt = Date()
                self.flush()
            } catch {
                guard self.storageURL == destination, let index = self.index(for: id) else { return }
                self.archive.conversations[index].awaitingResponse = false
                self.archive.conversations[index].responseError = Task.isCancelled
                    ? "Resposta interrompida. As ações já executadas foram mantidas."
                    : error.localizedDescription
                self.flush()
            }
        }
        return true
    }

    func stopReply() {
        guard let selectedID else { return }
        replies[selectedID]?.cancel()
    }

    @discardableResult
    func flush() -> Bool {
        guard let storageURL, !loadFailed else { return false }
        do {
            try JSONEncoder.anotai.encode(archive).write(to: storageURL, options: .atomic)
            storageError = nil
            return true
        } catch {
            storageError = "Não foi possível salvar o histórico. \(error.localizedDescription)"
            return false
        }
    }

    static func title(for question: String) -> String {
        let singleLine = question.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return singleLine.count > 60 ? String(singleLine.prefix(57)) + "…" : singleLine
    }

    private var selectedIndex: Int? { selectedID.flatMap { index(for: $0) } }
    private func index(for id: UUID) -> Int? { archive.conversations.firstIndex { $0.id == id } }
}
