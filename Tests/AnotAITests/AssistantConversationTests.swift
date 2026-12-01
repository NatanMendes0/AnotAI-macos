import Foundation
import Testing
@testable import AnotAI

@Suite(.serialized) @MainActor struct AssistantConversationTests {
    private func temporaryLibrary() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("anotai-chat-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func finish(_ store: AssistantConversationStore, id: UUID) async {
        for _ in 0..<200 where store.isResponding(to: id) { await Task.yield() }
        #expect(!store.isResponding(to: id))
    }

    @Test func savesMessagesDraftsAndSelectionAcrossRestarts() async throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AssistantConversationStore(libraryRoot: root)
        let first = try #require(store.newConversation())
        let started = store.send("Quais são as decisões?", using: { history, question, activity in
            #expect(history.isEmpty)
            #expect(question == "Quais são as decisões?")
            activity("search_meetings")
            return ("## Decisões\n- Revisar o plano.", ["search_meetings"])
        })
        #expect(started)
        await finish(store, id: first)
        store.updateDraft("E os próximos passos?")
        let second = try #require(store.newConversation())
        #expect(second != first)
        store.updateDraft("Outro assunto")
        store.select(first)
        let reopened = AssistantConversationStore(libraryRoot: root)
        #expect(reopened.selectedID == first)
        #expect(reopened.conversations.count == 2)
        #expect(reopened.selectedConversation?.title == "Quais são as decisões?")
        #expect(reopened.selectedConversation?.draft == "E os próximos passos?")
        #expect(reopened.selectedConversation?.messages.map(\.role) == ["user", "assistant"])
        #expect(reopened.selectedConversation?.messages.last?.toolsUsed == ["search_meetings"])
        #expect(reopened.conversation(second)?.draft == "Outro assunto")
    }

    @Test func lateRepliesStayInTheirOriginalConversations() async throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AssistantConversationStore(libraryRoot: root)
        var continuations: [String: CheckedContinuation<AssistantConversationStore.Reply, Never>] = [:]
        let responder: AssistantConversationStore.Responder = { _, question, _ in
            await withCheckedContinuation { continuations[question] = $0 }
        }
        let first = try #require(store.newConversation())
        #expect(store.send("Primeira pergunta", using: responder))
        let second = try #require(store.newConversation())
        #expect(store.send("Segunda pergunta", using: responder))
        for _ in 0..<200 where continuations.count < 2 { await Task.yield() }
        #expect(continuations.count == 2)
        store.select(first)
        continuations["Segunda pergunta"]?.resume(returning: ("Resposta dois", []))
        await finish(store, id: second)
        continuations["Primeira pergunta"]?.resume(returning: ("Resposta um", []))
        await finish(store, id: first)
        #expect(store.conversation(first)?.messages.last?.text == "Resposta um")
        #expect(store.conversation(second)?.messages.last?.text == "Resposta dois")
        #expect(store.selectedID == first)
    }

    @Test func retryUsesTheExistingQuestionAndOnlyThatConversationsHistory() async throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AssistantConversationStore(libraryRoot: root)
        let first = try #require(store.newConversation())
        #expect(store.send("Pergunta", using: { _, _, _ in throw EnhanceError.emptyResponse }))
        await finish(store, id: first)
        #expect(store.selectedConversation?.responseError != nil)
        let retried = store.send("Pergunta", retry: true, using: { history, _, _ in
            #expect(history.isEmpty)
            return ("Resposta recuperada", [])
        })
        #expect(retried)
        await finish(store, id: first)
        #expect(store.selectedConversation?.responseError == nil)
        #expect(store.selectedConversation?.messages.count == 2)
        let continued = store.send("Continuação", using: { history, _, _ in
            #expect(history.map(\.text) == ["Pergunta", "Resposta recuperada"])
            return ("Segunda resposta", [])
        })
        #expect(continued)
        await finish(store, id: first)
        let second = try #require(store.newConversation())
        let independent = store.send("Independente", using: { history, _, _ in
            #expect(history.isEmpty)
            return ("Sem contexto da primeira", [])
        })
        #expect(independent)
        await finish(store, id: second)
    }

    @Test func cancellingDiscardsEvenAReplyThatIgnoresCancellation() async throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AssistantConversationStore(libraryRoot: root)
        var continuation: CheckedContinuation<AssistantConversationStore.Reply, Never>?
        let id = try #require(store.newConversation())
        #expect(store.send("Pare", using: { _, _, _ in
            await withCheckedContinuation { continuation = $0 }
        }))
        for _ in 0..<200 where continuation == nil { await Task.yield() }
        store.stopReply()
        continuation?.resume(returning: ("Não deve aparecer", []))
        await finish(store, id: id)
        #expect(store.selectedConversation?.messages.map(\.role) == ["user"])
        #expect(store.selectedConversation?.responseError?.contains("interrompida") == true)
        #expect(store.selectedConversation?.awaitingResponse == false)
    }

    @Test func searchRenameAndDeletePreserveOtherDrafts() throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AssistantConversationStore(libraryRoot: root)
        let first = try #require(store.newConversation())
        #expect(store.newConversation() == first)
        store.rename(first, to: "Decisões do mês")
        store.updateDraft("Não perder")
        let second = try #require(store.newConversation())
        store.updateDraft("Outro rascunho")
        #expect(store.search("decisoes").map(\.id) == [first])
        store.delete(first)
        #expect(store.selectedID == second)
        let reopened = AssistantConversationStore(libraryRoot: root)
        #expect(reopened.conversations.count == 1)
        #expect(reopened.selectedConversation?.draft == "Outro rascunho")
    }

    @Test func corruptedArchiveIsPreservedAndCannotBeOverwritten() throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent(AssistantConversationArchive.filename)
        let invalid = Data("{invalid history".utf8)
        try invalid.write(to: url)
        let store = AssistantConversationStore(libraryRoot: root)
        #expect(!store.canWrite)
        #expect(store.storageError != nil)
        #expect(store.newConversation() == nil)
        #expect(!store.flush())
        #expect(try Data(contentsOf: url) == invalid)
        try JSONEncoder.anotai.encode(AssistantConversationArchive()).write(to: url)
        store.reload()
        #expect(store.canWrite)
        #expect(store.storageError == nil)
    }

    @Test func unfinishedReplyCanBeRecoveredAfterRestart() throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        var conversation = AssistantConversation()
        conversation.messages = [AssistantMessage(role: "user", text: "O que ficou pendente?")]
        conversation.awaitingResponse = true
        let archive = AssistantConversationArchive(selectedID: conversation.id, conversations: [conversation])
        try JSONEncoder.anotai.encode(archive).write(to: root.appendingPathComponent(AssistantConversationArchive.filename))
        let store = AssistantConversationStore(libraryRoot: root)
        #expect(!store.isResponding)
        #expect(store.selectedConversation?.awaitingResponse == false)
        #expect(store.selectedConversation?.messages.count == 1)
        #expect(store.selectedConversation?.responseError?.contains("interrompida") == true)
    }

    @Test func switchingLibrariesDoesNotMixConversations() throws {
        let firstRoot = try temporaryLibrary()
        let secondRoot = try temporaryLibrary()
        defer {
            try? FileManager.default.removeItem(at: firstRoot)
            try? FileManager.default.removeItem(at: secondRoot)
        }
        let store = AssistantConversationStore(libraryRoot: firstRoot)
        let first = try #require(store.newConversation())
        store.updateDraft("Primeira biblioteca")
        store.openLibrary(secondRoot)
        #expect(store.conversations.isEmpty)
        _ = store.newConversation()
        store.updateDraft("Segunda biblioteca")
        store.openLibrary(firstRoot)
        #expect(store.selectedID == first)
        #expect(store.selectedConversation?.draft == "Primeira biblioteca")
    }

    @Test func libraryMigrationMergesHistoryAndArchivesConflictingVersions() throws {
        let root = try temporaryLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let prefs = LibraryPreferences(directory: root.appendingPathComponent("Preferences"))
        let first = LibraryLocation(root: root.appendingPathComponent("First"))
        let second = LibraryLocation(root: root.appendingPathComponent("Second"))
        try LibraryMigration.activate(first, copying: nil, preferences: prefs)
        let history = AssistantConversationStore(libraryRoot: first.root)
        let shared = try #require(history.newConversation())
        history.updateDraft("Versão original")
        try LibraryMigration.activate(second, copying: LibrarySource(root: first.root), preferences: prefs)
        let newer = AssistantConversationStore(libraryRoot: second.root)
        newer.updateDraft("Versão atualizada")
        _ = newer.newConversation()
        newer.updateDraft("Outra conversa")
        try LibraryMigration.activate(first, copying: LibrarySource(root: second.root), preferences: prefs)
        let migrated = AssistantConversationStore(libraryRoot: first.root)
        #expect(migrated.conversations.count == 2)
        #expect(migrated.conversation(shared)?.draft == "Versão atualizada")
        let backupRoot = first.root.appendingPathComponent("Backups de migração")
        let backup = try #require(FileManager.default.contentsOfDirectory(at: backupRoot, includingPropertiesForKeys: nil).first)
        let original = try AssistantConversationArchive.read(from: backup.appendingPathComponent(AssistantConversationArchive.filename))
        #expect(original.conversations.first?.draft == "Versão original")
    }
}

@Suite struct AssistantMarkdownTests {
    @Test func codeFencesPreserveWhitespaceInsteadOfBecomingListsOrHeadings() {
        let parsed = MarkdownView.parse("## Resumo\n```swift\n    let value = 1\n- literal\n# literal\n```\n> Fonte\n")
        #expect(parsed == [.heading(2, "Resumo"), .code("    let value = 1\n- literal\n# literal", language: "swift"), .quote("Fonte")])
    }

    @Test func tablesAndActionsHaveStableBlocksAcrossRenders() {
        let markdown = "| Ação | Prazo |\n| --- | --- |\n| Revisar | Sexta |\n- [x] Concluído\n1. Próximo passo"
        let expected: [MarkdownView.Block] = [.table([["Ação", "Prazo"], ["Revisar", "Sexta"]]),
                                             .bullet("Concluído", checked: true), .numbered(1, "Próximo passo")]
        #expect(MarkdownView.parse(markdown) == expected)
    }
}
