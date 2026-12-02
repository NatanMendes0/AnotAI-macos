import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct MeetingDetailView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var recorder: RecordingController
    @EnvironmentObject private var templateStore: TemplateStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale

    let meetingID: UUID
    @Binding var showInspector: Bool
    @Binding var inspectorWidth: CGFloat?

    private enum LeftTab: String, CaseIterable {
        case notes = "Notas"
        case enhanced = "Resumo por IA"
        case minutesPrompt = "Prompt para Resumo por IA"
    }

    private enum InspectorTab: String, CaseIterable {
        case transcript = "Transcrição"
        case ask = "Perguntar à IA"
    }

    @State private var tab: LeftTab = .notes
    @State private var titleDraft = ""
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

                MeetingSplitView(inspectorIsOpen: showInspector, preferredInspectorWidth: $inspectorWidth) {
                    leftPane(m)
                        .anotaiPanel()
                } inspector: {
                    inspector(m)
                        .anotaiPanel()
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
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    headerTitle(m)
                    authorBadge
                }

                VStack(alignment: .leading, spacing: 8) {
                    headerTitle(m)
                    authorBadge
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 8) {
                    categoryPicker(m)
                    templatePicker(m)
                    Spacer(minLength: 8)
                    headerActions(m)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .bottom, spacing: 8) {
                        categoryPicker(m)
                        templatePicker(m)
                    }
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        headerActions(m)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var authorBadge: some View {
        Text("Feito por Natan Mendes 🤖")
            .anotaiFont(size: 11.5, weight: .medium)
            .foregroundStyle(CoastalTheme.secondaryText)
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(CoastalTheme.surfaceSoft, in: Capsule())
    }

    private func categoryPicker(_ m: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Categoria")
                .anotaiFont(size: 11, weight: .medium)
                .foregroundStyle(CoastalTheme.secondaryText)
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
            .help("Organizar reunião por categoria")
        }
        .frame(maxWidth: UIScale.dimension(145, scale: uiScale, min: 130, max: 240))
    }

    private func templatePicker(_ m: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Template do Resumo")
                .anotaiFont(size: 11, weight: .medium)
                .foregroundStyle(CoastalTheme.secondaryText)
            Picker("Template do Resumo", selection: Binding(
                get: { m.templateID },
                set: { store.updateTemplate(meetingID, templateID: $0) }
            )) {
                ForEach(MeetingTemplate.builtin + templateStore.customTemplates) { tpl in
                    Text(tpl.name).tag(tpl.id)
                }
            }
            .labelsHidden()
            .help("Template do Resumo")
        }
        .frame(maxWidth: UIScale.dimension(190, scale: uiScale, min: 170, max: 310))
    }

    private func headerActions(_ m: Meeting) -> some View {
        HStack(spacing: 8) {
            if !isRecordingThis {
                Button {
                    Task {
                        guard recorder.canResumeMeeting(meetingID) else { return }
                        await recorder.start(meetingID: meetingID)
                        if recorder.recordingMeetingID == meetingID { tab = .notes }
                    }
                } label: {
                    Label("Retomar gravação", systemImage: "record.circle")
                }
                .buttonStyle(.anotaiPrimary)
                .fixedSize()
                .disabled(!recorder.canResumeMeeting(meetingID))
            }
            enhanceButton(m)
            inspectorToggle
            meetingMenu(m)
        }
    }

    private func headerTitle(_ m: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            TextField("Título da reunião", text: $titleDraft)
                .textFieldStyle(.plain)
                .anotaiFont(size: 22, weight: .semibold)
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
            .anotaiFont(size: 11.5)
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
        }
        .buttonStyle(.anotaiPrimary)
        .fixedSize()
        .disabled(isEnhancing || (!m.hasTranscript && m.notesMD.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
    }

    private var inspectorToggle: some View {
        Button {
            showInspector.toggle()
        } label: {
            Label(showInspector ? "Recolher painel lateral" : "Abrir painel lateral", systemImage: "sidebar.right")
                .labelStyle(.iconOnly)
                .anotaiFont(size: 14, weight: .medium)
                .foregroundStyle(showInspector ? CoastalTheme.accent : CoastalTheme.text)
                .frame(
                    width: UIScale.dimension(32, scale: uiScale, min: 28, max: 48),
                    height: UIScale.dimension(30, scale: uiScale, min: 26, max: 46)
                )
                .background(
                    showInspector ? CoastalTheme.accentSoft : CoastalTheme.surfaceSoft,
                    in: RoundedRectangle(cornerRadius: 7)
                )
        }
        .buttonStyle(.anotaiPlain)
        .help(showInspector ? "Recolher transcrição e chat" : "Mostrar transcrição e chat")
        .animation(reduceMotion ? nil : WorkspaceMotion.content, value: showInspector)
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
                .anotaiFont(size: 13, weight: .semibold)
                .foregroundStyle(CoastalTheme.secondaryText)
                .frame(
                    width: UIScale.dimension(28, scale: uiScale, min: 26, max: 44),
                    height: UIScale.dimension(28, scale: uiScale, min: 26, max: 44)
                )
                .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.separator, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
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
            ZStack {
                switch tab {
                case .notes:
                    NotesEditor(meetingID: meetingID)
                        .transition(.opacity)
                case .enhanced:
                    EnhancedNotesView(
                        meetingID: meetingID,
                        enhancing: isEnhancing,
                        onEnhance: {
                            Task { await recorder.enhance(meetingID: meetingID, automatic: false) }
                        },
                        onSwitchToMinutesPrompt: { tab = .minutesPrompt },
                        onCopy: { copyString($0, toast: "Resumo copiado!") }
                    )
                    .transition(m.enhancedMD != nil && !isEnhancing ? WorkspaceMotion.minutesTransition : .opacity)
                case .minutesPrompt:
                    MeetingMinutesPromptPane(meeting: m) { prompt in
                        copyString(prompt, toast: "Prompt copiado. Cole na IA de sua preferência com ⌘V.")
                    }
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CoastalTheme.surface)
            .animation(
                reduceMotion ? nil : (tab == .enhanced && m.enhancedMD != nil && !isEnhancing
                    ? WorkspaceMotion.minutesReveal : WorkspaceMotion.content),
                value: tab
            )
        }
    }

    private var leftTabs: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                ForEach(LeftTab.allCases, id: \.self) { t in
                    leftTab(t)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    leftTab(.notes)
                    leftTab(.enhanced)
                }
                leftTab(.minutesPrompt)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .animation(reduceMotion ? nil : WorkspaceMotion.content, value: tab)
    }

    private func leftTab(_ item: LeftTab) -> some View {
        Button {
            tab = item
        } label: {
            Text(item.rawValue)
                .anotaiTab(isSelected: tab == item)
        }
        .buttonStyle(.anotaiPlain)
        .accessibilityAddTraits(tab == item ? .isSelected : [])
    }

    private func exportToolbar(_ m: Meeting) -> some View {
        Button {
            exportMarkdown(m)
        } label: {
            Label("Exportar", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.anotaiOutlinedAction)
        .help("Exportar reunião como Markdown (.md)")
        .fixedSize()
    }

    // MARK: - Inspector

    private func inspector(_ m: Meeting) -> some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    ForEach(InspectorTab.allCases, id: \.self) { item in
                        inspectorTabButton(item, fixedWidth: true)
                    }
                    retranscribeButton(m)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        inspectorTabButton(.transcript, fixedWidth: false)
                        retranscribeButton(m)
                    }
                    inspectorTabButton(.ask, fixedWidth: false)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CoastalTheme.surfaceSoft)
            .animation(reduceMotion ? nil : WorkspaceMotion.content, value: inspectorTab)

            Divider()

            ZStack {
                TranscriptView(meetingID: meetingID)
                    .opacity(inspectorTab == .transcript ? 1 : 0)
                    .allowsHitTesting(inspectorTab == .transcript)
                    .accessibilityHidden(inspectorTab != .transcript)
                    .disabled(inspectorTab != .transcript)

                AskView(meetingID: meetingID, chat: $chat, isActive: showInspector && inspectorTab == .ask)
                    .opacity(inspectorTab == .ask ? 1 : 0)
                    .allowsHitTesting(inspectorTab == .ask)
                    .accessibilityHidden(inspectorTab != .ask)
                    .disabled(inspectorTab != .ask)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduceMotion ? nil : WorkspaceMotion.content, value: inspectorTab)
        }
    }

    private func inspectorTabButton(_ item: InspectorTab, fixedWidth: Bool) -> some View {
        Button {
            inspectorTab = item
        } label: {
            Text(item.rawValue)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: fixedWidth, vertical: false)
                .frame(maxWidth: .infinity)
                .anotaiTab(isSelected: inspectorTab == item)
        }
        .buttonStyle(.anotaiPlain)
        .accessibilityAddTraits(inspectorTab == item ? .isSelected : [])
    }

    @ViewBuilder
    private func retranscribeButton(_ m: Meeting) -> some View {
        if !recorder.isRecording && m.hasTranscript {
            Button {
                recorder.retranscribe(meetingID: meetingID)
                recorder.showToast("Retranscrição local iniciada…")
            } label: {
                Label("Retranscrever", systemImage: "arrow.clockwise")
                    .labelStyle(.iconOnly)
                    .anotaiFont(size: 12, weight: .medium)
                    .foregroundStyle(CoastalTheme.secondaryText)
                    .frame(
                        width: UIScale.dimension(28, scale: uiScale, min: 26, max: 44),
                        height: UIScale.dimension(28, scale: uiScale, min: 26, max: 44)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.anotaiPlain)
            .help("Retranscrever")
            .opacity(inspectorTab == .transcript ? 1 : 0)
            .allowsHitTesting(inspectorTab == .transcript)
            .accessibilityHidden(inspectorTab != .transcript)
            .disabled(inspectorTab != .transcript)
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
        panel.allowedContentTypes = [UTType(filenameExtension: "md", conformingTo: .plainText) ?? .plainText]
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
        VStack(spacing: 0) {
            MeetingCopyAction(
                instruction: "Copie as instruções do Resumo por IA, as anotações e a transcrição disponível. Depois, cole o texto na IA de sua preferência.",
                title: "Prompt para resumir com IA externa",
                copyHelp: "Copia o prompt e a transcrição"
            ) {
                onCopy(prompt)
            }

            ScrollView {
                Text(prompt)
                    .anotaiFont(size: 12, design: .monospaced)
                    .foregroundStyle(CoastalTheme.bodyText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
            }
            .background(CoastalTheme.surfaceSoft, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CoastalTheme.separator, lineWidth: 1))
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
    }
}

struct MeetingCopyAction: View {
    let instruction: String
    let title: String
    let copyHelp: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(instruction)
                .anotaiFont(size: 12.5)
                .foregroundStyle(CoastalTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: action) {
                Label(title, systemImage: "doc.on.doc.fill")
            }
            .buttonStyle(.anotaiPrimary)
            .help(copyHelp)
            .accessibilityHint(copyHelp)

            Rectangle()
                .fill(CoastalTheme.separator)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
    }
}
