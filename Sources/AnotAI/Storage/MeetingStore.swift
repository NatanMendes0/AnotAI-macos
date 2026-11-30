import Foundation
import SwiftUI

/// Owns every meeting on disk. Layout:
///
///     <library>/
///       categories.json            meeting groups
///       meetings/<folder>/
///         meeting.json             source of truth
///         notes.md                 mirror of your rough notes
///         transcript.md            mirror of the transcript
///         enhanced.md              mirror of the AI-enhanced notes
///         mic.wav / system.wav     full-session audio (16 kHz mono)
///
/// The .md/.wav mirrors exist so your data is useful without AnotAI.
@MainActor
final class MeetingStore: ObservableObject {
    @Published private(set) var meetings: [Meeting] = []
    @Published private(set) var categories: [MeetingCategory] = []

    @Published private(set) var baseDir: URL
    @Published private(set) var isAvailable: Bool
    @Published private(set) var isChanging = false
    @Published private(set) var libraryWorkCount = 0
    private var notesSaveTasks: [UUID: Task<Void, Never>] = [:]

    var meetingsDir: URL {
        baseDir.appendingPathComponent("meetings", isDirectory: true).resolvingSymlinksInPath()
    }

    var canWrite: Bool { isAvailable && !isChanging }

    init(baseDir: URL? = nil, openImmediately: Bool = true) {
        self.baseDir = baseDir ?? LibraryLocation.local.root
        isAvailable = openImmediately
        if openImmediately {
            try? FileManager.default.createDirectory(at: meetingsDir, withIntermediateDirectories: true)
            reload()
            seedWelcomeIfFirstRun()
        }
    }

    deinit {
        for task in notesSaveTasks.values { task.cancel() }
    }

    func open(_ location: LibraryLocation, seedWelcome: Bool = false) {
        flushNotes()
        baseDir = location.root
        isAvailable = true
        reload()
        if seedWelcome { seedWelcomeIfFirstRun() }
    }

    func close() {
        flushNotes()
        isAvailable = false
        meetings = []
        categories = []
    }

    func setChanging(_ changing: Bool) {
        if changing { flushNotes() }
        isChanging = changing
    }

    func beginLibraryWork() -> Bool {
        guard canWrite else { return false }
        libraryWorkCount += 1
        return true
    }

    func endLibraryWork() {
        libraryWorkCount -= 1
    }

    nonisolated static func defaultBaseDir() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return appSupport.appendingPathComponent("AnotAI", isDirectory: true)
    }

    func meeting(_ id: UUID?) -> Meeting? {
        guard let id else { return nil }
        return meetings.first { $0.id == id }
    }

    func folder(for meeting: Meeting) -> URL {
        meetingsDir.appendingPathComponent(meeting.folderName, isDirectory: true)
    }

    // MARK: - Loading

    /// Re-read meetings from disk. The storage directory may be an iCloud-backed
    /// symlink, so reload whenever the app becomes active as well as on launch.
    func reload() {
        guard isAvailable else { return }
        flushNotes()
        loadCategories()
        load()
    }

    private func load() {
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(
            at: meetingsDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        var loaded: [Meeting] = []
        for folder in folders {
            guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let json = folder.appendingPathComponent("meeting.json")
            guard let data = try? Data(contentsOf: json) else { continue }
            do {
                var m = try JSONDecoder.anotai.decode(Meeting.self, from: data)
                // The on-disk directory, rather than JSON, is authoritative. It
                // lets imported/iCloud-synced meetings keep working after moves.
                m.folderName = folder.lastPathComponent
                loaded.append(m)
            } catch {
                NSLog("AnotAI: could not decode meeting.json in %@: %@", folder.lastPathComponent, String(describing: error))
            }
        }
        meetings = loaded.sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - Mutations

    @discardableResult
    func createMeeting(title: String? = nil, templateID: String = "auto", categoryID: UUID? = nil) -> Meeting {
        let id = UUID()
        let now = Date()
        let meeting = Meeting(
            id: id,
            title: title ?? Meeting.defaultTitle(for: now),
            createdAt: now,
            templateID: templateID,
            folderName: Meeting.makeFolderName(for: now, id: id),
            categoryID: categories.contains(where: { $0.id == categoryID }) ? categoryID : nil
        )
        meetings.insert(meeting, at: 0)
        persist(meeting)
        return meeting
    }

    @discardableResult
    func createCategory(name: String) -> MeetingCategory? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !categories.contains(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame })
        else { return nil }
        let category = MeetingCategory(name: trimmed)
        categories.append(category)
        sortCategories()
        persistCategories()
        return category
    }

    func renameCategory(_ id: UUID, name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !categories.contains(where: { $0.id != id && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }),
              let index = categories.firstIndex(where: { $0.id == id })
        else { return false }
        categories[index].name = trimmed
        sortCategories()
        persistCategories()
        return true
    }

    func deleteCategory(_ id: UUID) {
        guard categories.contains(where: { $0.id == id }) else { return }
        categories.removeAll { $0.id == id }
        persistCategories()
        for var meeting in meetings where meeting.categoryID == id {
            meeting.categoryID = nil
            update(meeting)
        }
    }

    func moveMeeting(_ meetingID: UUID, to categoryID: UUID?) {
        guard var meeting = meeting(meetingID) else { return }
        meeting.categoryID = categoryID.flatMap { id in categories.contains(where: { $0.id == id }) ? id : nil }
        update(meeting)
    }

    func update(_ meeting: Meeting) {
        guard let idx = meetings.firstIndex(where: { $0.id == meeting.id }) else { return }
        meetings[idx] = meeting
        persist(meeting)
    }

    func updateNotes(_ id: UUID, notes: String) {
        guard canWrite, var m = meeting(id), m.notesMD != notes else { return }
        m.notesMD = notes
        update(m)
    }

    /// All editors share the current text immediately; only disk writes are
    /// debounced, so the floating pad and main window cannot overwrite drafts.
    func editNotes(_ id: UUID, notes: String) {
        guard canWrite, let index = meetings.firstIndex(where: { $0.id == id }),
              meetings[index].notesMD != notes else { return }
        meetings[index].notesMD = notes
        notesSaveTasks[id]?.cancel()
        let library = baseDir
        notesSaveTasks[id] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self, self.baseDir == library else { return }
            self.flushNotes(for: id)
        }
    }

    func flushNotes(for meetingID: UUID? = nil) {
        let ids = meetingID.map { [$0] } ?? Array(notesSaveTasks.keys)
        for id in ids {
            guard let task = notesSaveTasks.removeValue(forKey: id) else { continue }
            task.cancel()
            if canWrite, let meeting = meeting(id) { persist(meeting) }
        }
    }

    func updateTitle(_ id: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var m = meeting(id), !trimmed.isEmpty else { return }
        m.title = trimmed
        m.isManualTitle = true
        update(m)
    }

    func setAutoTitle(_ id: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var m = meeting(id), !m.isManualTitle, !trimmed.isEmpty else { return }
        m.title = trimmed
        update(m)
    }

    func updateTemplate(_ id: UUID, templateID: String) {
        guard var m = meeting(id) else { return }
        m.templateID = templateID
        update(m)
    }

    func setEnhanced(_ id: UUID, markdown: String) {
        guard var m = meeting(id) else { return }
        m.enhancedMD = markdown
        // Lift a "# Title" first line into the meeting title if the user never renamed it.
        if !m.isManualTitle && m.isDefaultTitle,
           let first = markdown.split(separator: "\n").first,
           first.hasPrefix("# ") {
            let lifted = first.dropFirst(2).trimmingCharacters(in: .whitespaces)
            if !lifted.isEmpty { m.title = lifted }
        }
        update(m)
    }

    func setDuration(_ id: UUID, seconds: Double) {
        guard var m = meeting(id) else { return }
        m.durationSeconds = seconds
        update(m)
    }

    func appendSegments(_ id: UUID, segments: [TranscriptSegment]) {
        guard var m = meeting(id), !segments.isEmpty else { return }
        m.transcript.append(contentsOf: segments)
        m.transcript.sort { $0.start < $1.start }
        update(m)
    }

    func clearTranscript(_ id: UUID) {
        guard var m = meeting(id) else { return }
        m.transcript = []
        update(m)
    }

    func appendChat(_ id: UUID, message: ChatMessage) {
        guard var m = meeting(id) else { return }
        m.chat.append(message)
        update(m)
    }

    func delete(_ meeting: Meeting) {
        notesSaveTasks.removeValue(forKey: meeting.id)?.cancel()
        meetings.removeAll { $0.id == meeting.id }
        let folder = folder(for: meeting)
        try? FileManager.default.trashItem(at: folder, resultingItemURL: nil)
    }

    // MARK: - Persistence

    private func persist(_ meeting: Meeting) {
        notesSaveTasks.removeValue(forKey: meeting.id)?.cancel()
        let folder = folder(for: meeting)
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder.anotai.encode(meeting) {
            try? data.write(to: folder.appendingPathComponent("meeting.json"), options: .atomic)
        }
        // Plain-file mirrors.
        try? meeting.notesMD.write(to: folder.appendingPathComponent("notes.md"), atomically: true, encoding: .utf8)
        if let enhanced = meeting.enhancedMD {
            try? enhanced.write(to: folder.appendingPathComponent("enhanced.md"), atomically: true, encoding: .utf8)
        }
        if meeting.hasTranscript {
            let md = MeetingStore.transcriptMarkdown(meeting)
            try? md.write(to: folder.appendingPathComponent("transcript.md"), atomically: true, encoding: .utf8)
        }
    }

    private var categoriesURL: URL {
        baseDir.appendingPathComponent("categories.json")
    }

    private func loadCategories() {
        guard let data = try? Data(contentsOf: categoriesURL),
              let decoded = try? JSONDecoder().decode([MeetingCategory].self, from: data) else {
            categories = []
            return
        }
        categories = decoded
        sortCategories()
    }

    private func sortCategories() {
        categories.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func persistCategories() {
        do {
            try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(categories)
            try data.write(to: categoriesURL, options: .atomic)
        } catch {
            NSLog("AnotAI: could not persist categories: %@", String(describing: error))
        }
    }

    nonisolated static func transcriptMarkdown(_ meeting: Meeting) -> String {
        var out = "# Transcript — \(meeting.title)\n\n"
        for group in meeting.transcript.coalesced() {
            out += "**[\(formatClock(group.start))] \(group.speaker.label):** \(group.text)\n\n"
        }
        return out
    }

    // MARK: - Welcome meeting

    private func seedWelcomeIfFirstRun() {
        let flag = baseDir.appendingPathComponent(".welcomed")
        guard !FileManager.default.fileExists(atPath: flag.path), meetings.isEmpty else { return }
        var m = createMeeting(title: "Boas-vindas ao AnotAI 🎙️")
        m.notesMD = WelcomeContent.notes
        m.transcript = WelcomeContent.transcript
        m.enhancedMD = WelcomeContent.enhanced
        m.durationSeconds = 94
        update(m)
        try? Data().write(to: flag)
    }
}

enum WelcomeContent {
    static let notes = """
    - AnotAI = anotador de reuniões de código aberto
    - escreva anotações rápidas durante a chamada; fragmentos servem
    - o Whisper roda localmente no Mac → a transcrição pode ser feita no próprio Mac
    - selecione ✨ Aprimorar depois → Groq, Gemini, OpenAI, Claude ou Ollama combinam anotações e transcrição
    """

    static let transcript: [TranscriptSegment] = [
        .init(speaker: .them, start: 2, end: 8, text: "A ideia central é simples: você faz anotações rápidas enquanto conversa e o aplicativo registra quem disse cada coisa."),
        .init(speaker: .me, start: 9, end: 14, text: "Certo — meu microfone é identificado como Eu, e as outras pessoas chegam pelo áudio do sistema como Outros."),
        .init(speaker: .them, start: 15, end: 24, text: "Você pode transcrever com o Whisper no Mac ou configurar um provedor de transcrição na nuvem."),
        .init(speaker: .me, start: 25, end: 33, text: "Quando a chamada acaba, seleciono Aprimorar, e meus fragmentos viram uma nota completa com base na transcrição."),
        .init(speaker: .them, start: 34, end: 41, text: "Exatamente. Itens de ação, decisões e questões em aberto são extraídos automaticamente. Suas anotações definem a ênfase."),
    ]

    static let enhanced = """
    # Boas-vindas ao AnotAI

    ## Resumo
    O AnotAI é um anotador de reuniões de código aberto e local. Ele captura seu microfone e o áudio do sistema do Mac sem adicionar um bot à chamada, transcreve com Whisper local ou com o provedor configurado e transforma suas anotações rápidas em uma nota organizada com IA.

    ## Como uma reunião funciona
    - Selecione **Iniciar reunião** antes ou durante uma chamada — funciona com Zoom, Meet, Teams ou qualquer aplicativo que produza áudio.
    - Escreva fragmentos em **Anotações** enquanto conversa. Não é necessário escrever de forma elaborada.
    - Acompanhe a aba **Transcrição**: *Eu* representa seu microfone e *Outros* representa o áudio da chamada.

    ## Depois da chamada
    - Selecione **✨ Aprimorar** para reescrever suas anotações usando a transcrição como fonte.
    - Use **Perguntar** para consultar a reunião, por exemplo: "o que decidimos sobre preços?".

    ## Itens de ação
    - [ ] Se quiser transcrever o áudio, escolha um mecanismo em **Configurações → Transcrição**
    - [ ] Configure chaves do **Groq** (gratuito), **Gemini**, **OpenAI**, **Claude** ou **Ollama** em **Configurações → Modelos de IA**
    - [ ] Use a aba **Prompt para Resumo por IA** para copiar o prompt, as anotações e a transcrição e colar na IA de sua preferência

    ## Questões em aberto
    - Qual será sua primeira reunião gravada?
    """
}

extension JSONEncoder {
    static var anotai: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}

extension JSONDecoder {
    static var anotai: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
