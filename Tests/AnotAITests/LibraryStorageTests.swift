import Foundation
import Testing
@testable import AnotAI

@Suite struct LibraryStorageTests {
    private struct Fixture {
        let root: URL
        let preferences: LibraryPreferences

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            preferences = LibraryPreferences(directory: root.appendingPathComponent("Preferences", isDirectory: true))
        }

        func library(_ name: String) -> LibraryLocation {
            LibraryLocation(root: root.appendingPathComponent(name, isDirectory: true))
        }

        func cleanup() { try? FileManager.default.removeItem(at: root) }
    }

    private func write(_ meeting: Meeting, into meetings: URL, sample: Int16 = 500) throws -> URL {
        let folder = meetings.appendingPathComponent(meeting.folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder.anotai.encode(meeting).write(to: folder.appendingPathComponent("meeting.json"), options: .atomic)
        try Data(meeting.notesMD.utf8).write(to: folder.appendingPathComponent("notes.md"))
        try Data((meeting.enhancedMD ?? "").utf8).write(to: folder.appendingPathComponent("enhanced.md"))
        try Data(meeting.transcript.map(\.text).joined().utf8).write(to: folder.appendingPathComponent("transcript.md"))
        try WavWriter.write(samples: [sample], to: folder.appendingPathComponent("mic.wav"))
        try WavWriter.write(samples: [-sample], to: folder.appendingPathComponent("system.wav"))
        return folder
    }

    @Test func defaultUsesWritableICloudDriveAndFallsBackForMissingDrive() throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let cloud = f.root.appendingPathComponent("CloudDocs", isDirectory: true)
        #expect(LibraryLocation.suggested(iCloudDrive: cloud) == .local)
        try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
        #expect(LibraryLocation.suggested(iCloudDrive: cloud) == .custom(in: cloud))
        #expect(try FileManager.default.contentsOfDirectory(atPath: cloud.path).isEmpty)
    }

    @Test func importsLegacySymlinkAndAudioWithoutChangingSource() throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let legacy = f.library("Muesli")
        let cloud = f.root.appendingPathComponent("Muesli_Recordings", isDirectory: true)
        try FileManager.default.createDirectory(at: legacy.root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: legacy.meetings, withDestinationURL: cloud)
        let category = MeetingCategory(name: "Projetos")
        let categoryData = try JSONEncoder().encode([category])
        try categoryData.write(to: legacy.categories)

        let meeting = Meeting(title: "Histórico", notesMD: "Rascunho", enhancedMD: "Resumo por IA",
                              transcript: [TranscriptSegment(speaker: .me, start: 0, end: 1, text: "Olá")],
                              folderName: "primeira", categoryID: category.id)
        let oldFolder = try write(meeting, into: cloud)
        let destination = f.library("AnotAI")
        #expect(try f.preferences.read() == nil)
        try LibraryMigration.activate(destination, copying: LibrarySource(root: legacy.root), preferences: f.preferences)
        #expect(try f.preferences.read() == destination)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: legacy.meetings.path) == cloud.path)
        #expect(try Data(contentsOf: legacy.categories) == categoryData)
        #expect(try JSONDecoder().decode([MeetingCategory].self, from: Data(contentsOf: destination.categories)) == [category])

        let copied = destination.meetings.appendingPathComponent(meeting.folderName)
        for name in ["meeting.json", "notes.md", "enhanced.md", "transcript.md", "mic.wav", "system.wav"] {
            #expect(try Data(contentsOf: copied.appendingPathComponent(name)) == Data(contentsOf: oldFolder.appendingPathComponent(name)))
        }
    }

    @Test func switchesBackAndArchivesDifferentVersionsWithoutDuplicates() throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let first = f.library("First")
        let second = f.library("Second")
        try LibraryMigration.activate(first, copying: nil, preferences: f.preferences)
        var category = MeetingCategory(name: "Original")
        try JSONEncoder().encode([category]).write(to: first.categories)
        var meeting = Meeting(title: "Origem", notesMD: "primeira versão", folderName: "shared", categoryID: category.id)
        let oldFolder = try write(meeting, into: first.meetings)
        try LibraryMigration.activate(second, copying: LibrarySource(root: first.root), preferences: f.preferences)
        meeting.notesMD = "versão mais recente"
        let updatedFolder = try write(meeting, into: second.meetings, sample: 900)
        category.name = "Versão mais recente"
        try JSONEncoder().encode([category]).write(to: second.categories)
        let unique = Meeting(title: "Só na primeira", folderName: "unique")
        _ = try write(unique, into: first.meetings)

        try LibraryMigration.activate(first, copying: LibrarySource(root: second.root), preferences: f.preferences)
        let archive = first.root.appendingPathComponent("Backups de migração")
        let backups = try FileManager.default.contentsOfDirectory(at: archive, includingPropertiesForKeys: nil)
        #expect(backups.count == 1)
        let backup = try #require(backups.first)
        let archivedFolder = backup.appendingPathComponent("meetings/shared")
        #expect(try String(contentsOf: oldFolder.appendingPathComponent("notes.md"), encoding: .utf8) == meeting.notesMD)
        #expect(try String(contentsOf: archivedFolder.appendingPathComponent("notes.md"), encoding: .utf8) == "primeira versão")
        #expect(try Data(contentsOf: oldFolder.appendingPathComponent("mic.wav")) == Data(contentsOf: updatedFolder.appendingPathComponent("mic.wav")))
        #expect(try JSONDecoder().decode([MeetingCategory].self, from: Data(contentsOf: first.categories)) == [category])
        #expect(try JSONDecoder().decode([MeetingCategory].self, from: Data(contentsOf: backup.appendingPathComponent("categories.json"))).first?.name == "Original")
        #expect(try FileManager.default.contentsOfDirectory(atPath: first.meetings.path).sorted() == ["shared", "unique"])

        try LibraryMigration.activate(first, copying: LibrarySource(root: second.root), preferences: f.preferences)
        #expect(try FileManager.default.contentsOfDirectory(atPath: archive.path).count == 1)
        #expect(try f.preferences.read() == first)
    }

    @Test func unavailableCloudFileAndBlockedDestinationsLeaveLibraryActive() throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let first = f.library("First")
        let second = f.library("Second")
        try LibraryMigration.activate(first, copying: nil, preferences: f.preferences)
        let folder = try write(Meeting(title: "Incompleta", folderName: "partial"), into: first.meetings)
        let placeholder = folder.appendingPathComponent(".clip.wav.icloud")
        try Data().write(to: placeholder)
        var needsDownload = false
        do {
            try LibraryMigration.activate(second, copying: LibrarySource(root: first.root), preferences: f.preferences)
        } catch LibraryError.needsDownload(let path) {
            needsDownload = URL(fileURLWithPath: path).lastPathComponent == placeholder.lastPathComponent
        }
        #expect(needsDownload)
        #expect(!FileManager.default.fileExists(atPath: second.root.path))

        try Data().write(to: second.root)
        #expect(throws: LibraryError.self) {
            try LibraryMigration.activate(second, copying: nil, preferences: f.preferences)
        }
        #expect(try f.preferences.read() == first)
        #expect(try Data(contentsOf: second.root).isEmpty)
    }

    @Test func unsuccessfulPreferenceCommitRollsBackDestination() throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let first = f.library("First")
        let second = f.library("Second")
        try LibraryMigration.activate(first, copying: nil, preferences: f.preferences)
        try LibraryMigration.activate(second, copying: nil, preferences: f.preferences)
        let incoming = Meeting(title: "Origem", folderName: "copy")
        _ = try write(incoming, into: first.meetings)
        let existing = Meeting(title: "Destino", folderName: "existing")
        _ = try write(existing, into: second.meetings)
        let preferenceFile = f.preferences.directory.appendingPathComponent("LibraryLocation.json")
        try FileManager.default.removeItem(at: preferenceFile)
        try FileManager.default.createDirectory(at: preferenceFile, withIntermediateDirectories: true)

        #expect(throws: (any Error).self) {
            try LibraryMigration.activate(second, copying: LibrarySource(root: first.root), preferences: f.preferences)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: first.meetings.path) == ["copy"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: second.meetings.path) == ["existing"])
    }

    @Test func locksOutAnotherMigrationWhileHeadlessClientIsUsingLibrary() throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let readLock = try f.preferences.lock(exclusive: false)
        defer { try? readLock.close() }
        let destination = f.library("Blocked")
        #expect(throws: LibraryError.self) {
            try LibraryMigration.activate(destination, copying: nil, preferences: f.preferences)
        }
        #expect(try f.preferences.read() == nil)
        #expect(!FileManager.default.fileExists(atPath: destination.root.path))
    }

    @MainActor
    @Test func recordingSessionWritesWavInTheNewlyConfirmedLibrary() throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let first = f.library("First")
        let second = f.library("Second")
        try LibraryMigration.activate(first, copying: nil, preferences: f.preferences)
        let store = MeetingStore(openImmediately: false)
        store.open(first)
        try LibraryMigration.activate(second, copying: LibrarySource(root: first.root), preferences: f.preferences)
        let confirmed = try f.preferences.read()
        store.open(try #require(confirmed))

        let meeting = store.createMeeting(title: "Áudio de teste")
        let session = try RecordingSession(meetingID: meeting.id, folder: store.folder(for: meeting),
                                           chunkSeconds: 20, captureSystem: false)
        let capture = UUID()
        session.acceptSamples(from: capture)
        session.appendMic(Array(repeating: 0, count: 1600), captureID: capture)
        #expect(session.finish() == 0.1)

        let wav = second.meetings.appendingPathComponent(meeting.folderName).appendingPathComponent("mic.wav")
        #expect(try Data(contentsOf: wav).count == 44 + 1600 * 2)
        #expect(try FileManager.default.contentsOfDirectory(atPath: first.meetings.path).isEmpty)
    }

    @MainActor
    @Test func headlessMCPReadsTheCommittedLocationOnEveryRequest() async throws {
        let f = try Fixture()
        defer { f.cleanup() }
        let first = f.library("First")
        let second = f.library("Second")
        try LibraryMigration.activate(first, copying: nil, preferences: f.preferences)
        _ = try write(Meeting(title: "Faixa um", folderName: "first"), into: first.meetings)

        let service = MCPService(headlessWith: AppSettings(), preferences: f.preferences)
        let request = JSONRPCRequest(id: .int(1), method: "tools/call",
                                     params: ["name": "list_meetings", "arguments": [:]])
        let before = try #require(await service.handle(request: request))
        #expect(String(decoding: try JSONEncoder().encode(before), as: UTF8.self).contains("Faixa um"))

        try LibraryMigration.activate(second, copying: LibrarySource(root: first.root), preferences: f.preferences)
        _ = try write(Meeting(title: "Faixa dois", folderName: "second"), into: second.meetings)
        let after = try #require(await service.handle(request: request))
        #expect(String(decoding: try JSONEncoder().encode(after), as: UTF8.self).contains("Faixa dois"))
        #expect(service.store.baseDir == second.root)
        #expect(MCPStdioTransport.isAnotAIServer(Data("{\"bundle_id\":\"com.natanmendes.anotai\"}".utf8)))
        #expect(!MCPStdioTransport.isAnotAIServer(Data("{\"app\":\"Muesli\",\"status\":\"ok\"}".utf8)))
    }
}
