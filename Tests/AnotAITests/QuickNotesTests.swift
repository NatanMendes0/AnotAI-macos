import Foundation
import Testing
@testable import AnotAI

@Suite @MainActor struct QuickNotesTests {
    private func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("anotai-quick-notes-\(UUID().uuidString)")
    }

    private func savedMeeting(_ meeting: Meeting, in store: MeetingStore) throws -> Meeting {
        let url = store.folder(for: meeting).appendingPathComponent("meeting.json")
        return try JSONDecoder.anotai.decode(Meeting.self, from: Data(contentsOf: url))
    }

    @Test func editorsAndMCPShareTheLatestNotesDuringTranscription() throws {
        let root = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MeetingStore(baseDir: root)
        let meeting = store.createMeeting(title: "Anotações compartilhadas")

        store.editNotes(meeting.id, notes: "Primeiro ponto")
        #expect(store.meeting(meeting.id)?.notesMD == "Primeiro ponto")
        store.appendSegments(meeting.id, segments: [.init(speaker: .me, start: 0, end: 1, text: "Um detalhe.")])
        #expect(try savedMeeting(meeting, in: store).notesMD == "Primeiro ponto")

        store.editNotes(meeting.id, notes: "Primeiro ponto\nSegundo ponto")
        let current = try #require(store.meeting(meeting.id))
        store.updateNotes(meeting.id, notes: current.notesMD + "\nAdicionado pelo MCP")
        #expect(store.meeting(meeting.id)?.notesMD == "Primeiro ponto\nSegundo ponto\nAdicionado pelo MCP")
        let saved = try savedMeeting(meeting, in: store)
        #expect(saved.notesMD == store.meeting(meeting.id)?.notesMD)
        #expect(saved.transcript.count == 1)
    }

    @Test func closingFlushesTheLastKeystrokeToJSONAndMarkdown() throws {
        let root = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MeetingStore(baseDir: root)
        let meeting = store.createMeeting(title: "Último caractere")
        store.editNotes(meeting.id, notes: "Concluído!")
        store.flushNotes(for: meeting.id)
        #expect(try savedMeeting(meeting, in: store).notesMD == "Concluído!")
        #expect(try String(contentsOf: store.folder(for: meeting).appendingPathComponent("notes.md"), encoding: .utf8) == "Concluído!")

        store.editNotes(meeting.id, notes: "Concluído! Mais uma observação.")
        store.close()
        let reloaded = MeetingStore(baseDir: root)
        #expect(reloaded.meeting(meeting.id)?.notesMD == "Concluído! Mais uma observação.")
    }

    @Test func autosavePersistsLatestEditAndRetainsOtherMeetingData() async throws {
        let root = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MeetingStore(baseDir: root)
        let meeting = store.createMeeting(title: "Salvamento automático")
        store.appendSegments(meeting.id, segments: [.init(speaker: .them, start: 1, end: 2, text: "Decisão.")])
        store.editNotes(meeting.id, notes: "Rascunho")
        store.editNotes(meeting.id, notes: "Rascunho atualizado")
        try await Task.sleep(nanoseconds: 900_000_000)
        let saved = try savedMeeting(meeting, in: store)
        #expect(saved.notesMD == "Rascunho atualizado")
        #expect(saved.transcript.first?.text == "Decisão.")
    }

    @Test func pendingNotesDoNotLeakAcrossLibrariesWithTheSameMeetingID() async throws {
        let root = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source")
        let destination = root.appendingPathComponent("destination")
        let store = MeetingStore(baseDir: source)
        let meeting = store.createMeeting(title: "Mesma identificação")
        var other = meeting
        other.notesMD = "Notas da biblioteca de destino"
        let targetFolder = destination.appendingPathComponent("meetings").appendingPathComponent(other.folderName)
        try FileManager.default.createDirectory(at: targetFolder, withIntermediateDirectories: true)
        try JSONEncoder.anotai.encode(other).write(to: targetFolder.appendingPathComponent("meeting.json"))

        store.editNotes(meeting.id, notes: "Notas da biblioteca de origem")
        store.open(LibraryLocation(root: destination))
        try await Task.sleep(nanoseconds: 900_000_000)
        #expect(store.meeting(meeting.id)?.notesMD == "Notas da biblioteca de destino")
        let oldData = try Data(contentsOf: source.appendingPathComponent("meetings").appendingPathComponent(meeting.folderName).appendingPathComponent("meeting.json"))
        #expect(try JSONDecoder.anotai.decode(Meeting.self, from: oldData).notesMD == "Notas da biblioteca de origem")
        #expect(try savedMeeting(other, in: store).notesMD == "Notas da biblioteca de destino")
    }
}

@Suite struct FloatingRecordingLayoutTests {
    @Test func notesOpenBelowTopPinAndAboveBottomPin() {
        let screen = CGRect(x: 0, y: 30, width: 1280, height: 740)
        let top = CGRect(origin: .init(x: 1028, y: 700), size: FloatingRecordingLayout.controlsSize)
        let bottom = CGRect(origin: .init(x: 20, y: 40), size: FloatingRecordingLayout.controlsSize)
        let below = FloatingRecordingLayout.notesFrame(beside: top, size: .init(width: 360, height: 300), within: screen)
        let above = FloatingRecordingLayout.notesFrame(beside: bottom, size: .init(width: 360, height: 300), within: screen)
        #expect(screen.contains(below))
        #expect(screen.contains(above))
        #expect(below.maxY < top.minY)
        #expect(above.minY > bottom.maxY)
    }

    @Test func restoredPinFromDisconnectedDisplayReturnsToVisibleScreen() {
        let screen = CGRect(x: 0, y: 24, width: 1440, height: 850)
        let restored = CGRect(origin: .init(x: 3200, y: -400), size: FloatingRecordingLayout.controlsSize)
        let clamped = FloatingRecordingLayout.clamp(restored, within: screen)
        #expect(screen.contains(clamped))
        #expect(clamped.size == restored.size)
    }

    @Test func notesFitScreensWithNegativeCoordinatesAndLargeSavedSizes() {
        let screen = CGRect(x: -1440, y: 0, width: 1440, height: 900)
        let pin = CGRect(origin: .init(x: -1420, y: 820), size: FloatingRecordingLayout.controlsSize)
        let notes = FloatingRecordingLayout.notesFrame(beside: pin, size: .init(width: 1800, height: 1000), within: screen)
        #expect(screen.contains(notes))
        #expect(notes.width == 1440)
        #expect(notes.height == 900)
    }
}
