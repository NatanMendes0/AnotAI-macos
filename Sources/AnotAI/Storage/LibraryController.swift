import SwiftUI

extension Notification.Name {
    static let flushMeetingNotes = Notification.Name("AnotAI.flushMeetingNotes")
}

@MainActor
final class LibraryController: ObservableObject {
    @Published private(set) var location: LibraryLocation?
    @Published private(set) var needsOnboarding = false
    @Published private(set) var accessError: String?

    private let store: MeetingStore
    private let recorder: RecordingController
    private let preferences: LibraryPreferences

    init(store: MeetingStore, recorder: RecordingController, preferences: LibraryPreferences = LibraryPreferences()) {
        self.store = store
        self.recorder = recorder
        self.preferences = preferences
        refresh()
    }

    func refresh() {
        guard !store.isChanging, !recorder.hasLibraryWork, store.libraryWorkCount == 0 else { return }
        do {
            location = try preferences.read()
            needsOnboarding = location == nil
            if let location {
                try location.checkAvailable()
                if !store.isAvailable || store.baseDir != location.root {
                    store.open(location)
                } else {
                    store.reload()
                }
            } else {
                store.close()
            }
            accessError = nil
        } catch {
            store.close()
            accessError = error.localizedDescription
        }
    }

    func change(to destination: LibraryLocation, copying source: LibrarySource?) async throws {
        guard !store.isChanging, !recorder.hasLibraryWork, store.libraryWorkCount == 0 else { throw LibraryError.busy }
        NotificationCenter.default.post(name: .flushMeetingNotes, object: nil)
        store.setChanging(true)
        defer { store.setChanging(false) }

        let preferences = self.preferences
        try await Task.detached(priority: .userInitiated) {
            try LibraryMigration.activate(destination, copying: source, preferences: preferences)
        }.value

        store.setChanging(false)
        store.open(destination, seedWelcome: true)
        location = destination
        accessError = nil
        needsOnboarding = false
    }
}
