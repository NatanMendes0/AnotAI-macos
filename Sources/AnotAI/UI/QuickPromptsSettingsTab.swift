import SwiftUI

struct QuickPromptsSettingsTab: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var draft: MeetingQuickPrompt?
    @State private var promptToDelete: MeetingQuickPrompt?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Prompts rápidos")
                .anotaiTextStyle(.title3, weight: .bold)
                .foregroundStyle(CoastalTheme.text)
            Text("Crie atalhos para as perguntas que você costuma fazer na aba Perguntar à IA.")
                .anotaiTextStyle(.body)
                .foregroundStyle(CoastalTheme.secondaryText)

            Button {
                draft = MeetingQuickPrompt(title: "", prompt: "")
            } label: {
                Label("Novo prompt", systemImage: "plus")
            }
            .buttonStyle(.anotaiPrimary)

            ForEach(settings.meetingQuickPrompts) { prompt in
                VStack(alignment: .leading, spacing: 8) {
                    Text(prompt.title)
                        .anotaiTextStyle(.headline)
                        .foregroundStyle(CoastalTheme.text)
                    Text(prompt.prompt)
                        .anotaiTextStyle(.body)
                        .foregroundStyle(CoastalTheme.secondaryText)
                    HStack {
                        Button("Editar") { draft = prompt }
                            .accessibilityLabel("Editar \(prompt.title)")
                        Button("Excluir", role: .destructive) { promptToDelete = prompt }
                            .accessibilityLabel("Excluir \(prompt.title)")
                    }
                    .buttonStyle(.anotaiStandard)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .anotaiCard()
            }

            if settings.meetingQuickPrompts.isEmpty {
                Text("Nenhum prompt rápido salvo.")
                    .anotaiTextStyle(.body)
                    .foregroundStyle(CoastalTheme.secondaryText)
            }
        }
        .sheet(item: $draft) { prompt in
            QuickPromptEditor(prompt: prompt, onSave: save)
        }
        .confirmationDialog(
            "Excluir prompt rápido?",
            isPresented: Binding(
                get: { promptToDelete != nil },
                set: { if !$0 { promptToDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: promptToDelete
        ) { prompt in
            Button("Excluir", role: .destructive) {
                settings.meetingQuickPrompts.removeAll { $0.id == prompt.id }
            }
        } message: { prompt in
            Text(prompt.title)
        }
    }

    private func save(_ prompt: MeetingQuickPrompt) {
        var prompts = settings.meetingQuickPrompts
        if let index = prompts.firstIndex(where: { $0.id == prompt.id }) {
            prompts[index] = prompt
        } else {
            prompts.append(prompt)
        }
        settings.meetingQuickPrompts = prompts
    }
}

private struct QuickPromptEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.uiScale) private var uiScale
    @State var prompt: MeetingQuickPrompt
    let onSave: (MeetingQuickPrompt) -> Void

    private var title: String { prompt.title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var question: String { prompt.prompt.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Prompt rápido")
                .anotaiTextStyle(.title3, weight: .bold)

            VStack(alignment: .leading, spacing: 5) {
                Text("Nome do atalho").anotaiTextStyle(.headline)
                TextField("Nome do atalho", text: $prompt.title)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .anotaiTextStyle(.body)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Pergunta para a IA").anotaiTextStyle(.headline)
                TextField("Pergunta para a IA", text: $prompt.prompt, axis: .vertical)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .anotaiTextStyle(.body)
                    .lineLimit(3...6)
            }

            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Salvar") {
                    var saved = prompt
                    saved.title = title
                    saved.prompt = question
                    onSave(saved)
                    dismiss()
                }
                .buttonStyle(.anotaiPrimary)
                .keyboardShortcut(.defaultAction)
                .disabled(title.isEmpty || question.isEmpty)
            }
        }
        .padding(22)
        .frame(width: UIScale.dimension(460, scale: uiScale, min: 420, max: 700))
        .background(CoastalTheme.background)
    }
}
