import SwiftUI

/// Shared rough notes, including the floating pad. The store publishes edits
/// immediately and debounces disk writes for every editor together.
struct NotesEditor: View {
    @EnvironmentObject private var store: MeetingStore
    @Environment(\.uiScale) private var uiScale
    let meetingID: UUID
    var compact = false
    var focusOnAppear = false
    var placeholder = "Faça suas anotações rápidas aqui durante a reunião. Tópicos, palavras-chave, decisões...\nSuas anotações ajudam a orientar o Resumo por IA da reunião."
    @FocusState private var isFocused: Bool

    private var text: Binding<String> {
        Binding(
            get: { store.meeting(meetingID)?.notesMD ?? "" },
            set: { store.editNotes(meetingID, notes: $0) }
        )
    }

    var body: some View {
        let baseFontSize: CGFloat = compact ? 13 : 14
        let hPad = UIScale.dimension(compact ? 10 : 20, scale: uiScale, min: 8, max: 30)
        let vPad = UIScale.dimension(compact ? 8 : 16, scale: uiScale, min: 6, max: 24)
        ZStack(alignment: .topLeading) {
            TextEditor(text: text)
                .focused($isFocused)
                .anotaiFont(size: baseFontSize, weight: .regular)
                .lineSpacing(4 * CGFloat(uiScale))
                .foregroundStyle(CoastalTheme.text)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, hPad)
                .padding(.vertical, vPad)

            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .foregroundStyle(CoastalTheme.faintText)
                    .anotaiFont(size: baseFontSize)
                    .lineSpacing(4 * CGFloat(uiScale))
                    .padding(.horizontal, hPad + 5)
                    .padding(.vertical, vPad + 8)
                    .allowsHitTesting(false)
            }
        }
        .background(CoastalTheme.surface)
        .onAppear { if focusOnAppear { isFocused = true } }
        .onReceive(NotificationCenter.default.publisher(for: .flushMeetingNotes)) { _ in flushDraft() }
        .onDisappear(perform: flushDraft)
    }

    private func flushDraft() {
        store.flushNotes(for: meetingID)
    }
}
