import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct MeetingDetailView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var recorder: RecordingController
    @EnvironmentObject private var templateStore: TemplateStore

    let meetingID: UUID

    private enum LeftTab: String, CaseIterable {
        case notes = "Notas"
        case enhanced = "Ata com IA"
        case minutesPrompt = "Prompt para ata"
    }

    private enum InspectorTab: String, CaseIterable {
        case transcript = "Transcrição"
        case ask = "Perguntar à IA"
    }

    @State private var tab: LeftTab = .notes
    @State private var titleDraft = ""
    @State private var showInspector = true
    @State private var inspectorTab: InspectorTab = .transcript
    @State private var chat = MeetingChatState()
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    private var meeting: Meeting? { store.meeting(meetingID) }
    private var isEnhancing: Bool { recorder.enhancingMeetingID == meetingID }
    private var isRecordingThis: Bool { recorder.recordingMeetingID == meetingID }

    var body: some View {
        if let m = meeting {
            VStack(spacing: 12) {
                header(m)
                    .anotaiPanel()

                HSplitView {
                    leftPane(m)
                        .anotaiPanel()
                        .padding(.trailing, showInspector ? 5 : 0)
                        .frame(minWidth: 345, maxWidth: .infinity, maxHeight: .infinity)

                    if showInspector {
                        inspector(m)
                            .anotaiPanel()
                            .padding(.leading, 5)
                            .frame(minWidth: 278, idealWidth: 360, maxWidth: 640, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .onAppear {
                titleDraft = m.title
                tab = (m.enhancedMD != nil && !isRecordingThis) ? .enhanced : .notes
            }
            .onChange(of: m.title) { _, newTitle in
                if !titleFocused { titleDraft = newTitle }
            }
            .onChange(of: m.enhancedMD) { oldVal, newVal in
                if oldVal == nil && newVal != nil && tab == .notes && !isRecordingThis {
                    tab = .enhanced
                }
            }
            .confirmationDialog("Excluir “\(m.title)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Mover para o Lixo", role: .destructive) {
                    store.delete(m)
                    recorder.showToast("Reunião movida para o Lixo")
                }
                Button("Cancelar", role: .cancel) {}
            }
        }
    }

    // MARK: - Header

    private func header(_ m: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                headerTitle(m)
                Text("Feito por Natan Mendes 🤖")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(CoastalTheme.secondaryText)
                    .fixedSize()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(CoastalTheme.surfaceSoft, in: Capsule())
            }

            HStack(spacing: 8) {
                Picker("Categoria", selection: Binding<UUID?>(
                    get: { m.categoryID },
                    set: { store.moveMeeting(meetingID, to: $0) }
                )) {
                    Text("Sem categoria").tag(Optional<UUID>.none)
                    ForEach(store.categories) { category in
                        Text(category.name).tag(Optional(category.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 145)
                .help("Organizar reunião por categoria")

                Picker("Modelo de ata", selection: Binding(
                    get: { m.templateID },
                    set: { store.updateTemplate(meetingID, templateID: $0) }
                )) {
                    ForEach(MeetingTemplate.builtin + templateStore.customTemplates) { tpl in
                        Text(tpl.name).tag(tpl.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)
                .help("Modelo de ata")

                Spacer(minLength: 8)
                enhanceButton(m)
                inspectorToggle
                meetingMenu(m)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func headerTitle(_ m: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            TextField("Título da reunião", text: $titleDraft)
                .textFieldStyle(.plain)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(CoastalTheme.text)
                .focused($titleFocused)
                .onSubmit { commitTitle() }
                .onChange(of: titleFocused) { _, focused in
                    if !focused { commitTitle() }
                }
            HStack(spacing: 8) {
                Text(formattedDate(m.createdAt))
                if m.durationSeconds > 1 {
                    Text("· \(formatClock(m.durationSeconds))")
                }
                if !m.transcript.isEmpty {
                    Text("· \(m.transcript.count) trechos")
                }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(CoastalTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func enhanceButton(_ m: Meeting) -> some View {
        Button {
            Task {
                await recorder.enhance(meetingID: meetingID, automatic: false)
                if store.meeting(meetingID)?.enhancedMD != nil {
                    tab = .enhanced
                }
            }
        } label: {
            HStack(spacing: 5) {
                if isEnhancing {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "sparkles")
                }
                Text(isEnhancing ? "Aprimorando…" : (m.enhancedMD == nil ? "Aprimorar com IA" : "Reaprimorar"))
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(CoastalTheme.btnInkFg)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background(CoastalTheme.btnInkBg, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .disabled(isEnhancing || (!m.hasTranscript && m.notesMD.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
    }

    private var inspectorToggle: some View {
        Button {
            showInspector.toggle()
        } label: {
            Label(showInspector ? "Recolher painel lateral" : "Abrir painel lateral", systemImage: "sidebar.right")
                .labelStyle(.iconOnly)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(showInspector ? CoastalTheme.accent : CoastalTheme.text)
                .frame(width: 32, height: 30)
                .background(
                    showInspector ? CoastalTheme.accentSoft : CoastalTheme.surfaceSoft,
                    in: RoundedRectangle(cornerRadius: 7)
                )
        }
        .buttonStyle(.plain)
        .help(showInspector ? "Recolher transcrição e chat" : "Mostrar transcrição e chat")
    }

    private func meetingMenu(_ m: Meeting) -> some View {
        Menu {
            Button("Retranscrever do áudio") {
                recorder.retranscribe(meetingID: meetingID)
                recorder.showToast("Retranscrição iniciada…")
            }
            .disabled(recorder.isRecording)

            Button("Abrir pasta no Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([store.folder(for: m)])
            }

            Divider()

            Button("Excluir reunião", role: .destructive) {
                confirmDelete = true
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CoastalTheme.secondaryText)
                .frame(width: 28, height: 28)
                .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.separator, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Notes, minutes and export

    private func leftPane(_ m: Meeting) -> some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    leftTabs
                    Spacer(minLength: 6)
                    exportToolbar(m)
                }

                VStack(alignment: .leading, spacing: 6) {
                    leftTabs
                    exportToolbar(m)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(CoastalTheme.surfaceSoft)

            Rectangle().fill(CoastalTheme.separator).frame(height: 1)

            // Pane Body
            Group {
                switch tab {
                case .notes:
                    NotesEditor(meetingID: meetingID)
                case .enhanced:
                    EnhancedNotesView(
                        meetingID: meetingID,
                        enhancing: isEnhancing,
                        onEnhance: {
                            Task { await recorder.enhance(meetingID: meetingID, automatic: false) }
                        },
                        onSwitchToMinutesPrompt: { tab = .minutesPrompt }
                    )
                case .minutesPrompt:
                    MeetingMinutesPromptPane(meeting: m) { prompt in
                        copyString(prompt, toast: "Prompt copiado. Cole na IA de sua preferência com ⌘V.")
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CoastalTheme.surface)
        }
    }

    private var leftTabs: some View {
        HStack(spacing: 6) {
            ForEach(LeftTab.allCases, id: \.self) { t in
                Button {
                    tab = t
                } label: {
                    Text(t.rawValue)
                        .anotaiTab(isSelected: tab == t)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func exportToolbar(_ m: Meeting) -> some View {
        Menu {
            Button("Copiar Markdown para Obsidian") {
                copyString(Enhancer.buildObsidianMarkdown(meeting: m, includeTranscript: false), toast: "Markdown (Obsidian) copiado!")
            }
            Button("Copiar com transcrição") {
                copyString(Enhancer.buildObsidianMarkdown(meeting: m, includeTranscript: true), toast: "Notas + transcrição copiadas!")
            }
            Button("Salvar arquivo .md…") {
                exportMarkdown(m)
            }
        } label: {
            Label("Exportar", systemImage: "square.and.arrow.up")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CoastalTheme.text)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.separator, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Inspector

    private func inspector(_ m: Meeting) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(InspectorTab.allCases, id: \.self) { item in
                    Button {
                        inspectorTab = item
                    } label: {
                        Text(item.rawValue)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity)
                            .anotaiTab(isSelected: inspectorTab == item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(inspectorTab == item ? .isSelected : [])
                }
                if inspectorTab == .transcript && !recorder.isRecording && m.hasTranscript {
                    Button {
                        recorder.retranscribe(meetingID: meetingID)
                        recorder.showToast("Retranscrição local iniciada…")
                    } label: {
                        Label("Retranscrever", systemImage: "arrow.clockwise")
                            .labelStyle(.iconOnly)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(CoastalTheme.secondaryText)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Retranscrever")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(CoastalTheme.surfaceSoft)

            Divider()

            ZStack {
                TranscriptView(meetingID: meetingID)
                    .opacity(inspectorTab == .transcript ? 1 : 0)
                    .allowsHitTesting(inspectorTab == .transcript)
                    .accessibilityHidden(inspectorTab != .transcript)
                    .disabled(inspectorTab != .transcript)

                AskView(meetingID: meetingID, chat: $chat, isActive: inspectorTab == .ask)
                    .opacity(inspectorTab == .ask ? 1 : 0)
                    .allowsHitTesting(inspectorTab == .ask)
                    .accessibilityHidden(inspectorTab != .ask)
                    .disabled(inspectorTab != .ask)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Helpers

    private func commitTitle() {
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let m = meeting, !trimmed.isEmpty, trimmed != m.title else { return }
        store.updateTitle(meetingID, title: trimmed)
    }

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = "dd 'de' MMM, HH:mm"
        return f.string(from: date)
    }

    private func copyString(_ text: String, toast: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        recorder.showToast(toast)
    }

    private func exportMarkdown(_ m: Meeting) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        let safe = m.title.filter { $0.isLetter || $0.isNumber || " -_".contains($0) }.trimmingCharacters(in: .whitespaces)
        panel.nameFieldStringValue = "\(safe.isEmpty ? "Reuniao" : safe).md"
        if panel.runModal() == .OK, let url = panel.url {
            let md = Enhancer.buildObsidianMarkdown(meeting: m, includeTranscript: true)
            do {
                try md.write(to: url, atomically: true, encoding: .utf8)
                recorder.showToast("Exportado: \(url.lastPathComponent)")
            } catch {
                recorder.lastError = "Falha ao exportar: \(error.localizedDescription)"
            }
        }
    }
}

private struct MeetingMinutesPromptPane: View {
    let meeting: Meeting
    let onCopy: (String) -> Void

    var body: some View {
        let prompt = Enhancer.buildMeetingMinutesPrompt(meeting: meeting)
        VStack(alignment: .leading, spacing: 12) {
            Text("Copie as instruções da ata, as anotações e a transcrição disponível. Depois, cole o texto na IA de sua preferência.")
                .font(.system(size: 12.5))
                .foregroundStyle(CoastalTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: { onCopy(prompt) }) {
                Label("Copiar prompt e transcrição", systemImage: "doc.on.doc.fill")
            }
            .buttonStyle(AnotAIPrimaryButtonStyle())

            ScrollView {
                Text(prompt)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(CoastalTheme.bodyText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
            }
            .background(CoastalTheme.surfaceSoft, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CoastalTheme.separator, lineWidth: 1))
        }
        .padding(16)
    }
}
