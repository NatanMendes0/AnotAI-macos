import CoreFoundation
import Darwin
import Foundation

struct LibraryLocation: Equatable, Sendable {
    let root: URL

    init(root: URL) {
        self.root = Self.canonicalDirectory(root)
    }

    static func canonicalDirectory(_ url: URL) -> URL {
        URL(fileURLWithPath: url.standardizedFileURL.resolvingSymlinksInPath().path, isDirectory: true)
    }

    var meetings: URL { root.appendingPathComponent("meetings", isDirectory: true) }
    var categories: URL { root.appendingPathComponent("categories.json") }
    var marker: URL { root.appendingPathComponent(".anotai-library") }

    static let local = LibraryLocation(root: MeetingStore.defaultBaseDir().appendingPathComponent("Library", isDirectory: true))

    static var iCloudDrive: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    static func custom(in folder: URL) -> LibraryLocation {
        LibraryLocation(root: folder.appendingPathComponent("AnotAI", isDirectory: true))
    }

    static func suggested(iCloudDrive: URL = iCloudDrive) -> LibraryLocation {
        let fm = FileManager.default
        guard (try? iCloudDrive.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return .local }
        let probe = iCloudDrive.appendingPathComponent(".anotai-write-test-\(UUID().uuidString)")
        do {
            try Data().write(to: probe, options: .withoutOverwriting)
            try fm.removeItem(at: probe)
            return .custom(in: iCloudDrive)
        } catch {
            return .local
        }
    }

    var displayPath: String {
        let cloud = Self.iCloudDrive.standardizedFileURL.resolvingSymlinksInPath().path
        let path = meetings.path
        if path.hasPrefix(cloud + "/") { return "iCloud Drive" + path.dropFirst(cloud.count) }
        return (path as NSString).abbreviatingWithTildeInPath
    }

    func checkAvailable() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: marker.path),
              (try? meetings.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])).map({
                  $0.isDirectory == true && $0.isSymbolicLink != true
              }) == true,
              fm.isWritableFile(atPath: root.path), fm.isWritableFile(atPath: meetings.path) else {
            throw LibraryError.unavailable(displayPath)
        }
        _ = try fm.contentsOfDirectory(atPath: meetings.path)
    }
}

struct LibrarySource: Sendable {
    let root: URL
    let meetings: URL

    init(root: URL) {
        self.root = LibraryLocation.canonicalDirectory(root)
        self.meetings = LibraryLocation.canonicalDirectory(self.root.appendingPathComponent("meetings", isDirectory: true))
    }

    var categories: URL { root.appendingPathComponent("categories.json") }

    static func legacyMuesli() -> LibrarySource? {
        let support = MeetingStore.defaultBaseDir().deletingLastPathComponent()
        let defaultRoot = support.appendingPathComponent("Muesli", isDirectory: true)
        let storedPath = CFPreferencesCopyAppValue("storageBookmark" as CFString, "app.muesli.Muesli" as CFString) as? String
        let root = storedPath.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true) : nil } ?? defaultRoot
        let source = LibrarySource(root: root)
        let fm = FileManager.default
        let configuredMeetings = root.appendingPathComponent("meetings")
        guard fm.fileExists(atPath: source.meetings.path)
                || (try? fm.destinationOfSymbolicLink(atPath: configuredMeetings.path)) != nil
                || fm.fileExists(atPath: source.categories.path)
                || storedPath?.hasPrefix("/") == true else { return nil }
        return source
    }
}

enum LibraryError: LocalizedError {
    case unavailable(String)
    case occupied(String)
    case invalid(String)
    case needsDownload(String)
    case changed
    case busy
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .unavailable(let path): return "A pasta está indisponível ou sem permissão de gravação: \(path)."
        case .occupied(let path): return "Já existe uma pasta com outros arquivos em \(path). Escolha outra pasta."
        case .invalid(let path): return "Não foi possível ler o histórico com segurança em \(path)."
        case .needsDownload(let path): return "Baixe este item no Finder antes de copiar o histórico: \(path)."
        case .changed: return "Os arquivos da biblioteca mudaram durante a cópia. Tente novamente."
        case .busy: return "Aguarde o fim da gravação ou da operação em andamento e tente novamente."
        case .notConfigured: return "Abra o AnotAI para escolher a pasta de gravações."
        }
    }
}

struct LibraryPreferences: Sendable {
    let directory: URL

    init(directory: URL = MeetingStore.defaultBaseDir()) {
        self.directory = directory
    }

    private var file: URL { directory.appendingPathComponent("LibraryLocation.json") }

    func read() throws -> LibraryLocation? {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
        let path = try JSONDecoder().decode(String.self, from: data)
        guard path.hasPrefix("/") else { throw LibraryError.invalid(file.path) }
        return LibraryLocation(root: URL(fileURLWithPath: path, isDirectory: true))
    }

    func save(_ location: LibraryLocation) throws {
        try JSONEncoder().encode(location.root.path).write(to: file, options: .atomic)
    }

    func lock(exclusive: Bool) throws -> FileHandle {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("Library.lock").path
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard flock(descriptor, (exclusive ? LOCK_EX : LOCK_SH) | LOCK_NB) == 0 else {
            try? handle.close()
            throw LibraryError.busy
        }
        return handle
    }
}

/// Stages an entire destination beside its final path so publication is a single rename.
enum LibraryMigration {
    private struct Entry: Equatable {
        let url: URL
        let size: Int?
        let modified: Date?
        let inode: UInt64?
    }

    private struct MeetingFiles: Equatable {
        let folder: URL
        let entries: [String: Entry]
    }

    private struct Snapshot: Equatable {
        var meetings: [UUID: MeetingFiles] = [:]
        var categories: [UUID: MeetingCategory] = [:]
        var assistantData: Data?
    }

    static func activate(_ destination: LibraryLocation, copying source: LibrarySource?,
                         preferences: LibraryPreferences = LibraryPreferences()) throws {
        let fm = FileManager.default
        let lock = try preferences.lock(exclusive: true)
        defer { try? lock.close() }

        if let source, source.root == destination.root {
            try destination.checkAvailable()
            try preferences.save(destination)
            return
        }
        if let source, overlaps(destination.root, source.root) || overlaps(destination.root, source.meetings) {
            throw LibraryError.invalid(destination.displayPath)
        }

        let parent = destination.root.deletingLastPathComponent()
        guard (try? parent.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            throw LibraryError.unavailable(destination.displayPath)
        }
        let exists = fm.fileExists(atPath: destination.root.path)
        if exists {
            guard fm.fileExists(atPath: destination.marker.path) else { throw LibraryError.occupied(destination.root.path) }
            try destination.checkAvailable()
            if source == nil {
                try preferences.save(destination)
                return
            }
        }

        let original = try source.map(snapshot)
        let existingSource = LibrarySource(root: destination.root)
        let existing = try exists ? snapshot(existingSource) : Snapshot()
        let stageURL = parent.appendingPathComponent(".anotai-copy-\(UUID().uuidString)", isDirectory: true)
        let stage = LibraryLocation(root: stageURL)
        var canRemoveStage = true
        defer { if canRemoveStage { try? fm.removeItem(at: stageURL) } }
        if exists {
            try fm.copyItem(at: destination.root, to: stage.root)
        } else {
            try fm.createDirectory(at: stage.meetings, withIntermediateDirectories: true)
            try Data().write(to: stage.marker)
        }

        if let source, let original {
            try merge(original, source: source, existing: existing, in: stage)
            let currentDestination = try exists ? snapshot(existingSource) : Snapshot()
            guard try snapshot(source) == original, currentDestination == existing else { throw LibraryError.changed }
        }

        try stage.checkAvailable()
        _ = try snapshot(LibrarySource(root: stage.root))
        try rename(stage.root, destination.root, flags: exists ? RENAME_SWAP : RENAME_EXCL)
        do {
            try destination.checkAvailable()
            try preferences.save(destination)
        } catch {
            do {
                let rollbackSource = exists ? stage.root : destination.root
                let rollbackTarget = exists ? destination.root : stage.root
                try rename(rollbackSource, rollbackTarget, flags: exists ? RENAME_SWAP : RENAME_EXCL)
            } catch {
                // Leave both copies on disk if the volume failed during rollback.
                canRemoveStage = false
            }
            throw error
        }
    }

    private static func overlaps(_ first: URL, _ second: URL) -> Bool {
        first.path == second.path || first.path.hasPrefix(second.path + "/") || second.path.hasPrefix(first.path + "/")
    }

    private static func rename(_ source: URL, _ destination: URL, flags: Int32) throws {
        guard renamex_np(source.path, destination.path, UInt32(flags)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private static let properties: Set<URLResourceKey> = [
        .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
        .contentModificationDateKey, .ubiquitousItemDownloadingStatusKey
    ]

    private static func checkedProperties(_ url: URL) throws -> URLResourceValues {
        let values = try url.resourceValues(forKeys: properties)
        if url.lastPathComponent.hasSuffix(".icloud") || values.ubiquitousItemDownloadingStatus == .notDownloaded {
            throw LibraryError.needsDownload(url.path)
        }
        guard values.isSymbolicLink != true,
              values.isDirectory == true || values.isRegularFile == true else { throw LibraryError.invalid(url.path) }
        return values
    }

    private static func snapshot(_ source: LibrarySource) throws -> Snapshot {
        let fm = FileManager.default
        let items = try fm.contentsOfDirectory(at: source.meetings, includingPropertiesForKeys: Array(properties))
        var result = Snapshot()
        for folder in items where folder.lastPathComponent != ".DS_Store" {
            let values = try checkedProperties(folder)
            guard values.isDirectory == true else { continue }
            let entries = try entries(in: folder)
            let metadata = folder.appendingPathComponent("meeting.json")
            guard entries["meeting.json"] != nil else { throw LibraryError.invalid(metadata.path) }
            let meeting = try JSONDecoder.anotai.decode(Meeting.self, from: Data(contentsOf: metadata))
            guard result.meetings[meeting.id] == nil else { throw LibraryError.invalid(metadata.path) }
            result.meetings[meeting.id] = MeetingFiles(folder: folder, entries: entries)
        }

        let categoryPlaceholder = source.root.appendingPathComponent(".categories.json.icloud")
        if fm.fileExists(atPath: categoryPlaceholder.path) { throw LibraryError.needsDownload(categoryPlaceholder.path) }
        if fm.fileExists(atPath: source.categories.path) {
            _ = try checkedProperties(source.categories)
            let categories = try JSONDecoder().decode([MeetingCategory].self, from: Data(contentsOf: source.categories))
            for category in categories {
                guard result.categories.updateValue(category, forKey: category.id) == nil else {
                    throw LibraryError.invalid(source.categories.path)
                }
            }
        }
        let assistant = source.root.appendingPathComponent(AssistantConversationArchive.filename)
        let assistantPlaceholder = source.root.appendingPathComponent(".\(AssistantConversationArchive.filename).icloud")
        if fm.fileExists(atPath: assistantPlaceholder.path) { throw LibraryError.needsDownload(assistantPlaceholder.path) }
        if fm.fileExists(atPath: assistant.path) {
            _ = try checkedProperties(assistant)
            _ = try AssistantConversationArchive.read(from: assistant)
            result.assistantData = try Data(contentsOf: assistant)
        }
        return result
    }

    private static func entries(in folder: URL) throws -> [String: Entry] {
        let fm = FileManager.default
        var failure: Error?
        guard let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: Array(properties), errorHandler: { _, error in
            failure = error
            return false
        }) else { throw LibraryError.invalid(folder.path) }

        var result: [String: Entry] = [:]
        for case let url as URL in enumerator where url.lastPathComponent != ".DS_Store" {
            let values = try checkedProperties(url)
            let name = String(url.path.dropFirst(folder.path.count + 1))
            let attributes = try fm.attributesOfItem(atPath: url.path)
            result[name] = Entry(url: url, size: values.fileSize, modified: values.contentModificationDate,
                                 inode: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value)
        }
        if let failure { throw failure }
        return result
    }

    private static func merge(_ original: Snapshot, source: LibrarySource, existing: Snapshot,
                              in stage: LibraryLocation) throws {
        let fm = FileManager.default
        let backup = stage.root.appendingPathComponent("Backups de migração", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)

        for (id, incoming) in original.meetings.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            var target = stage.meetings.appendingPathComponent(incoming.folder.lastPathComponent, isDirectory: true)
            if let previous = existing.meetings[id] {
                if contentsEqual(incoming, previous) { continue }
                target = stage.meetings.appendingPathComponent(previous.folder.lastPathComponent, isDirectory: true)
                let backupMeetings = backup.appendingPathComponent("meetings", isDirectory: true)
                try fm.createDirectory(at: backupMeetings, withIntermediateDirectories: true)
                try fm.moveItem(at: target, to: backupMeetings.appendingPathComponent(target.lastPathComponent))
            } else if fm.fileExists(atPath: target.path) {
                target = stage.meetings.appendingPathComponent(id.uuidString, isDirectory: true)
                guard !fm.fileExists(atPath: target.path) else { throw LibraryError.invalid(target.path) }
            }
            try fm.copyItem(at: incoming.folder, to: target)
        }

        let categories = existing.categories.merging(original.categories, uniquingKeysWith: { _, incoming in incoming })
        if original.categories.contains(where: { id, category in existing.categories[id].map { $0 != category } ?? false }) {
            try fm.createDirectory(at: backup, withIntermediateDirectories: true)
            try fm.copyItem(at: stage.categories, to: backup.appendingPathComponent("categories.json"))
        }
        if categories != existing.categories {
            let ordered = categories.values.sorted { $0.id.uuidString < $1.id.uuidString }
            try JSONEncoder().encode(ordered).write(to: stage.categories, options: .atomic)
        }

        let welcomeMarker = source.root.appendingPathComponent(".welcomed")
        if let incoming = original.assistantData, incoming != existing.assistantData {
            let target = stage.root.appendingPathComponent(AssistantConversationArchive.filename)
            if existing.assistantData != nil {
                try fm.createDirectory(at: backup, withIntermediateDirectories: true)
                try fm.copyItem(at: target, to: backup.appendingPathComponent(AssistantConversationArchive.filename))
                var archive = try JSONDecoder.anotai.decode(AssistantConversationArchive.self, from: incoming)
                let previous = try AssistantConversationArchive.read(from: target)
                let incomingIDs = Set(archive.conversations.map(\.id))
                archive.conversations += previous.conversations.filter { !incomingIDs.contains($0.id) }
                try JSONEncoder.anotai.encode(archive).write(to: target, options: .atomic)
            } else {
                try incoming.write(to: target, options: .atomic)
            }
        }
        let stageWelcome = stage.root.appendingPathComponent(".welcomed")
        if fm.fileExists(atPath: welcomeMarker.path), !fm.fileExists(atPath: stageWelcome.path) {
            try Data().write(to: stageWelcome)
        }
    }

    private static func contentsEqual(_ lhs: MeetingFiles, _ rhs: MeetingFiles) -> Bool {
        guard lhs.entries.keys == rhs.entries.keys else { return false }
        return lhs.entries.allSatisfy { key, entry in
            guard let other = rhs.entries[key] else { return false }
            return FileManager.default.contentsEqual(atPath: entry.url.path, andPath: other.url.path)
        }
    }
}
