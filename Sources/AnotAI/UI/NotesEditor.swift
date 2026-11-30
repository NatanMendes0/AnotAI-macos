import SwiftUI

/// Shared rough notes, including the floating pad. The store publishes edits
/// immediately and debounces disk writes for every editor together.
struct NotesEditor: View {
    @EnvironmentObject private var store: MeetingStore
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
        ZStack(alignment: .topLeading) {
            TextEditor(text: text)
                .focused($isFocused)
                .font(.system(size: compact ? 13 : 14, weight: .regular))
                .lineSpacing(4)
                .foregroundStyle(CoastalTheme.text)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, compact ? 10 : 20)
                .padding(.vertical, compact ? 8 : 16)

            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .foregroundStyle(CoastalTheme.faintText)
                    .font(.system(size: compact ? 13 : 14))
                    .padding(.horizontal, compact ? 15 : 25)
                    .padding(.vertical, compact ? 16 : 24)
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
