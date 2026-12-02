import Foundation
import Testing
@testable import AnotAI

@Suite struct MeetingQuickPromptTests {
    @Test func defaultsApplyOnlyWhenThereIsNoSavedList() throws {
        #expect(MeetingQuickPrompt.load(from: Data()) == MeetingQuickPrompt.defaults)
        #expect(MeetingQuickPrompt.defaults.first?.title == "O que aconteceu nos últimos 5 min?")
        let savedEmpty = try JSONEncoder().encode([MeetingQuickPrompt]())
        #expect(MeetingQuickPrompt.load(from: savedEmpty).isEmpty)
    }

    @Test @MainActor func editedAndCustomPromptsPersistWithoutRestoringDeletedDefaults() throws {
        let suite = "AnotAI.QuickPromptTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(quickPromptsDefaults: defaults)
        #expect(settings.meetingQuickPrompts == MeetingQuickPrompt.defaults)

        var renamed = MeetingQuickPrompt.lastFiveMinutes
        renamed.title = "Últimos minutos"
        let custom = MeetingQuickPrompt(title: "Decisões", prompt: "Quais decisões foram tomadas?")
        let saved = [renamed, custom]
        settings.meetingQuickPrompts = saved

        let reloaded = AppSettings(quickPromptsDefaults: defaults)
        #expect(reloaded.meetingQuickPrompts == saved)

        reloaded.meetingQuickPrompts = []
        #expect(AppSettings(quickPromptsDefaults: defaults).meetingQuickPrompts.isEmpty)
    }

    @Test func recentPromptUsesRecordedTimeIncludingLiveCapture() {
        var meeting = Meeting(title: "Reunião", durationSeconds: 240, folderName: "test")
        let prompt = MeetingQuickPrompt.lastFiveMinutes
        #expect(prompt.transcriptWindow(for: meeting, elapsed: 0) == 0...240)
        #expect(prompt.transcriptWindow(for: meeting, elapsed: 480) == 180...480)

        meeting.transcript = [.init(speaker: .me, start: 470, end: 482, text: "Decisão")]
        #expect(prompt.transcriptWindow(for: meeting, elapsed: 480) == 182...482)

        var edited = prompt
        edited.prompt = "Quais decisões foram tomadas na reunião toda?"
        #expect(edited.transcriptWindow(for: meeting, elapsed: 480) == nil)
    }
}
