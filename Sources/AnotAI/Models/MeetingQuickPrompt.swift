import Foundation

struct MeetingQuickPrompt: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var title: String
    var prompt: String

    static let lastFiveMinutes = MeetingQuickPrompt(
        id: "last-five-minutes",
        title: "O que aconteceu nos últimos 5 min?",
        prompt: "O que aconteceu nos últimos 5 min?"
    )

    static let defaults = [
        lastFiveMinutes,
        MeetingQuickPrompt(id: "action-plan", title: "Plano de ação",
                           prompt: "Liste todos os itens de ação, responsáveis e prazos combinados nesta reunião."),
        MeetingQuickPrompt(id: "follow-up-email", title: "E-mail de follow-up",
                           prompt: "Escreva um e-mail curto de follow-up resumindo os principais pontos e próximos passos.")
    ]

    static func load(from data: Data) -> [Self] {
        (try? JSONDecoder().decode([Self].self, from: data)) ?? defaults
    }

    func transcriptWindow(for meeting: Meeting, elapsed: TimeInterval) -> ClosedRange<TimeInterval>? {
        guard id == Self.lastFiveMinutes.id, prompt == Self.lastFiveMinutes.prompt else { return nil }
        let end = max(meeting.durationSeconds, meeting.transcript.lazy.map(\.end).max() ?? 0, elapsed)
        return max(0, end - 300)...end
    }
}
