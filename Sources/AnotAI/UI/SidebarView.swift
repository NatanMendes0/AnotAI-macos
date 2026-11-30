import SwiftUI
import AppKit

struct SidebarView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var recorder: RecordingController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale
    @Binding var selectedMeetingID: UUID?
    @Binding var showingAssistant: Bool
    @Binding var searchText: String
    let onOpenSetup: () -> Void

    @State private var confirmDelete: Meeting?
    @State private var confirmDeleteCategory: MeetingCategory?
    @State private var showNewCategory = false
    @State private var newCategoryName = ""
    @State private var categoryToRename: MeetingCategory?
    @State private var renamedCategoryName = ""
    @AppStorage("collapsedMeetingCategoryIDs") private var collapsedCategoryIDsRaw = ""

    var body: some View {
        VStack(spacing: 0) {
            Button {
                showingAssistant = false
                selectedMeetingID = nil
                searchText = ""
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "waveform")
                        .anotaiFont(size: 17)
                        .foregroundStyle(CoastalTheme.accent)
                        .accessibilityHidden(true)
                    Text("AnotAI")
                        .anotaiFont(size: 16, weight: .semibold)
                        .foregroundStyle(CoastalTheme.text)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 16)
            }
            .buttonStyle(.anotaiPlain)
            .help("Ir para a tela inicial")
            .accessibilityLabel("AnotAI — Tela inicial")

            // Primary action button + extra modes menu
            HStack(spacing: 6) {
                Button {
                    if recorder.isRecording {
                        Task { await recorder.stop() }
                    } else {
                        startMeeting()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: recorder.isRecording ? "stop.fill" : "plus")
                            .anotaiFont(size: 11, weight: .semibold)
                            .accessibilityHidden(true)
                        Text(recorder.isRecording ? "Parar gravação" : "Nova reunião")
                            .anotaiFont(size: 13, weight: .semibold)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(recorder.isRecording ? .white : CoastalTheme.btnInkFg)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        recorder.isRecording ? CoastalTheme.dangerAction : CoastalTheme.btnInkBg,
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                }
                .buttonStyle(.anotaiPlain)
                .disabled(recorder.isChangingCapture || (!recorder.isRecording && !store.canWrite))

                if !recorder.isRecording {
                    Menu {
                        Section("Gravar em categoria") {
                            Button("Sem categoria") { startMeeting() }
                            ForEach(store.categories) { category in
                                Button(category.name) { startMeeting(categoryID: category.id) }
                            }
                        }
                        .disabled(!canCreateMeeting)
                        Divider()
                        Button("Gravar somente microfone") {
                            startMeeting(captureSystemAudio: false)
                        }
                        .disabled(!canCreateMeeting)
                        Divider()
                        Button("Verificar permissões…", action: onOpenSetup)
                    } label: {
                        Image(systemName: "ellipsis")
                            .anotaiFont(size: 12, weight: .semibold)
                            .foregroundStyle(CoastalTheme.secondaryText)
                            .frame(
                                width: UIScale.dimension(30, scale: uiScale, min: 26, max: 44),
                                height: UIScale.dimension(32, scale: uiScale, min: 28, max: 46)
                            )
                            .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CoastalTheme.separator, lineWidth: 1))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    // Hover state on the presenter can dismiss an open submenu.
                    .buttonStyle(.plain)
                    .fixedSize()
                    .help("Opções de nova reunião")
                    .accessibilityLabel("Opções de nova reunião")
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            // Search box
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .anotaiFont(size: 12)
                    .foregroundStyle(CoastalTheme.faintText)
                TextField(
                    "Buscar reuniões…",
                    text: $searchText,
                    prompt: Text("Buscar reuniões…").foregroundStyle(CoastalTheme.faintText)
                )
                    .textFieldStyle(.plain)
                    .anotaiFont(size: 12.5)
                    .foregroundStyle(CoastalTheme.text)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .anotaiFont(size: 11)
                            .foregroundStyle(CoastalTheme.faintText)
                    }
                    .buttonStyle(.anotaiPlain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.separator, lineWidth: 1))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            Button {
                showingAssistant = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .anotaiFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(showingAssistant ? CoastalTheme.accent : CoastalTheme.secondaryText)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Assistente IA")
                            .anotaiFont(size: 12.5, weight: showingAssistant ? .semibold : .medium)
                            .foregroundStyle(showingAssistant ? CoastalTheme.accent : CoastalTheme.text)
                        Text("Consultar reuniões via MCP")
                            .anotaiFont(size: 10.5)
                            .foregroundStyle(CoastalTheme.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    showingAssistant ? CoastalTheme.selectionBg : CoastalTheme.surface,
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(showingAssistant ? CoastalTheme.infoBorder : CoastalTheme.separator, lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.anotaiPlain)
            .accessibilityAddTraits(showingAssistant ? .isSelected : [])
            .help("Abrir chat geral conectado às ferramentas MCP")
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            HStack {
                Text("CATEGORIAS")
                    .anotaiFont(size: 10.5, weight: .bold)
                    .foregroundStyle(CoastalTheme.faintText)
                Spacer()
                Button {
                    newCategoryName = ""
                    showNewCategory = true
                } label: {
                    Image(systemName: "plus")
                        .anotaiFont(size: 11, weight: .bold)
                        .foregroundStyle(CoastalTheme.secondaryText)
                        .frame(
                            width: UIScale.dimension(22, scale: uiScale, min: 20, max: 34),
                            height: UIScale.dimension(22, scale: uiScale, min: 20, max: 34)
                        )
                        .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(CoastalTheme.separator, lineWidth: 1))
                }
                .buttonStyle(.anotaiPlain)
                .help("Criar categoria")
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 4)

            // Meeting list
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if filtered.isEmpty {
                        Text(searchText.isEmpty ? "Nenhuma reunião ainda." : "Sem resultados.")
                            .anotaiTextStyle(.caption)
                            .foregroundStyle(CoastalTheme.faintText)
                            .padding(.horizontal, 14)
                            .padding(.top, 20)
                    }
                    categorySection(nil)
                    ForEach(store.categories) { category in
                        categorySection(category)
                    }
                }
                .padding(.bottom, 12)
            }

            Rectangle().fill(CoastalTheme.separator).frame(height: 1)

            // Footer: status + settings + quick theme toggle + quit
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill((settings.hasAIConfigured || settings.isSTTReady) ? CoastalTheme.ok : CoastalTheme.faintText)
                        .frame(width: 7, height: 7)
                    Text("\(settings.activeSTTSummary) · \(settings.activeProviderSummary)")
                        .anotaiFont(size: 11)
                        .foregroundStyle(CoastalTheme.secondaryText)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 2)

                HStack(spacing: 6) {
                    Button {
                        NSApp.activate(ignoringOtherApps: true)
                        openWindow(id: "settings")
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "gearshape")
                            Text("Configurações")
                        }
                        .anotaiFont(size: 12, weight: .medium)
                        .foregroundStyle(CoastalTheme.text)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.separator, lineWidth: 1))
                    }
                    .buttonStyle(.anotaiPlain)

                    Button {
                        let next: AppThemeMode = (settings.themeMode == .dark) ? .light : .dark
                        settings.themeMode = next
                        recorder.showToast(next == .dark ? "Tema escuro ativado" : "Tema claro ativado", duration: 1.8)
                    } label: {
                        Image(systemName: settings.themeMode == .dark ? "sun.max" : "moon")
                            .anotaiFont(size: 12)
                            .foregroundStyle(CoastalTheme.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.separator, lineWidth: 1))
                    }
                    .buttonStyle(.anotaiPlain)
                    .accessibilityLabel("Alternar tema claro ou escuro")
                    .help("Alternar tema claro/escuro")

                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Image(systemName: "power")
                            .anotaiFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(CoastalTheme.danger)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6.5)
                            .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(CoastalTheme.separator, lineWidth: 1))
                    }
                    .buttonStyle(.anotaiPlain)
                    .help("Encerrar o AnotAI completamente")
                }
            }
            .padding(10)
            .background(CoastalTheme.surfaceSoft)
        }
        .confirmationDialog(
            "Excluir “\(confirmDelete?.title ?? "")”?",
            isPresented: Binding(
                get: { confirmDelete != nil },
                set: { if !$0 { confirmDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Mover para o Lixo", role: .destructive) {
                if let target = confirmDelete {
                    if selectedMeetingID == target.id { selectedMeetingID = nil }
                    store.delete(target)
                    if selectedMeetingID == nil { selectedMeetingID = store.meetings.first?.id }
                    recorder.showToast("Reunião movida para o Lixo")
                }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .confirmationDialog(
            "Excluir a categoria “\(confirmDeleteCategory?.name ?? "")”?",
            isPresented: Binding(
                get: { confirmDeleteCategory != nil },
                set: { if !$0 { confirmDeleteCategory = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Excluir categoria", role: .destructive) {
                if let category = confirmDeleteCategory { store.deleteCategory(category.id) }
                confirmDeleteCategory = nil
            }
            Button("Cancelar", role: .cancel) { confirmDeleteCategory = nil }
        } message: {
            Text("As reuniões dessa categoria serão mantidas em “Sem categoria”.")
        }
        .alert("Nova categoria", isPresented: $showNewCategory) {
            TextField("Nome da categoria", text: $newCategoryName)
            Button("Criar") {
                _ = store.createCategory(name: newCategoryName)
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Crie categorias como Trabalho, Escola ou Projetos para organizar suas reuniões.")
        }
        .alert("Renomear categoria", isPresented: Binding(
            get: { categoryToRename != nil },
            set: { if !$0 { categoryToRename = nil } }
        )) {
            TextField("Nome da categoria", text: $renamedCategoryName)
            Button("Salvar") {
                if let categoryToRename {
                    _ = store.renameCategory(categoryToRename.id, name: renamedCategoryName)
                }
                categoryToRename = nil
            }
            Button("Cancelar", role: .cancel) { categoryToRename = nil }
        }
    }

    private var canCreateMeeting: Bool {
        store.canWrite && !recorder.isRecording && !recorder.isChangingCapture
    }

    private func startMeeting(captureSystemAudio: Bool? = nil, categoryID: UUID? = nil) {
        showingAssistant = false
        Task {
            await recorder.startNewMeeting(captureSystemAudio: captureSystemAudio, categoryID: categoryID)
            if let id = recorder.recordingMeetingID { selectedMeetingID = id }
        }
    }

    @ViewBuilder
    private func categorySection(_ category: MeetingCategory?) -> some View {
        let items = filtered.filter { $0.categoryID == category?.id }
        let categoryKey = category?.id.uuidString ?? "uncategorized"
        let isCollapsed = CollapsedCategoryPreferences.decode(collapsedCategoryIDsRaw).contains(categoryKey)
        let hasActiveRecording = SidebarRecordingIndicator.isCategoryRecording(
            categoryID: category?.id,
            recordingMeetingID: recorder.recordingMeetingID,
            isRecording: recorder.isRecording,
            meetings: store.meetings
        )
        if category == nil || !items.isEmpty || searchText.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Button {
                        withAnimation(reduceMotion ? nil : WorkspaceMotion.content) {
                            collapsedCategoryIDsRaw = CollapsedCategoryPreferences.toggle(
                                categoryKey,
                                in: collapsedCategoryIDsRaw
                            )
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                .anotaiFont(size: 9, weight: .bold)
                            Text(category?.name ?? "Sem categoria")
                                .anotaiFont(size: 11, weight: .semibold)
                                .textCase(.uppercase)
                                .lineLimit(1)
                            if hasActiveRecording {
                                Circle()
                                    .fill(CoastalTheme.danger)
                                    .frame(width: 7, height: 7)
                                    .accessibilityLabel("Gravando nesta categoria")
                            }
                        }
                        .foregroundStyle(CoastalTheme.faintText)
                    }
                    .buttonStyle(.anotaiPlain)
                    .help(isCollapsed ? "Expandir categoria" : "Recolher categoria")
                    .accessibilityLabel("\(isCollapsed ? "Expandir" : "Recolher") categoria \(category?.name ?? "Sem categoria")")
                    Spacer(minLength: 0)
                    Menu {
                        Button("gravar aqui") {
                            startMeeting(categoryID: category?.id)
                        }
                        .disabled(!canCreateMeeting)

                        if let category {
                            Divider()
                            Button("Renomear…") {
                                renamedCategoryName = category.name
                                categoryToRename = category
                            }
                            Button("Excluir categoria…", role: .destructive) {
                                confirmDeleteCategory = category
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .anotaiFont(size: 10, weight: .semibold)
                            .foregroundStyle(CoastalTheme.faintText)
                            .frame(
                                width: UIScale.dimension(18, scale: uiScale, min: 16, max: 30),
                                height: UIScale.dimension(20, scale: uiScale, min: 18, max: 32)
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .buttonStyle(.plain)
                    .fixedSize()
                    .help("Opções da categoria \(category?.name ?? "Sem categoria")")
                    .accessibilityLabel("Opções da categoria \(category?.name ?? "Sem categoria")")
                }
                .padding(.horizontal, 14)
                .padding(.top, 9)
                .padding(.bottom, 2)

                if !isCollapsed || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ForEach(items) { meeting in
                        meetingRow(meeting)
                    }
                }
            }
        }
    }

    private func meetingRow(_ meeting: Meeting) -> some View {
        SidebarRow(
            meeting: meeting,
            isSelected: !showingAssistant && selectedMeetingID == meeting.id,
            isRecording: recorder.recordingMeetingID == meeting.id && !recorder.isPaused
        ) {
            showingAssistant = false
            selectedMeetingID = meeting.id
        }
        .contextMenu {
            Button("Abrir pasta no Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([store.folder(for: meeting)])
            }
            Menu("Mover para categoria") {
                Button("Sem categoria") { store.moveMeeting(meeting.id, to: nil) }
                ForEach(store.categories) { category in
                    Button(category.name) { store.moveMeeting(meeting.id, to: category.id) }
                }
            }
            Divider()
            Button("Excluir reunião", role: .destructive) {
                confirmDelete = meeting
            }
        }
    }

    private var filtered: [Meeting] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.meetings }
        return store.meetings.filter { m in
            m.title.lowercased().contains(q)
                || (store.categories.first(where: { $0.id == m.categoryID })?.name.lowercased().contains(q) ?? false)
                || m.notesMD.lowercased().contains(q)
                || (m.enhancedMD?.lowercased().contains(q) ?? false)
                || m.transcript.contains { $0.text.lowercased().contains(q) }
        }
    }

}

enum SidebarRecordingIndicator {
    static func isCategoryRecording(
        categoryID: UUID?,
        recordingMeetingID: UUID?,
        isRecording: Bool,
        meetings: [Meeting]
    ) -> Bool {
        guard isRecording, let recordingMeetingID,
              let meeting = meetings.first(where: { $0.id == recordingMeetingID }) else {
            return false
        }
        return meeting.categoryID == categoryID
    }
}

private struct SidebarRow: View {
    let meeting: Meeting
    let isSelected: Bool
    let isRecording: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                if isRecording {
                    Circle().fill(CoastalTheme.danger).frame(width: 7, height: 7)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(meeting.title)
                        .anotaiFont(size: 13, weight: isSelected ? .semibold : .medium)
                        .foregroundStyle(CoastalTheme.text)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(timeLabel)
                        if meeting.durationSeconds > 5 {
                            Text("· \(formatClock(meeting.durationSeconds))")
                        }
                        if meeting.enhancedMD != nil {
                            Image(systemName: "sparkles")
                                .accessibilityLabel("Resumo por IA gerado")
                        }
                    }
                    .anotaiFont(size: 11)
                    .foregroundStyle(CoastalTheme.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                isSelected ? CoastalTheme.selectionBg : Color.clear,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? CoastalTheme.infoBorder : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.anotaiPlain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .padding(.horizontal, 8)
    }

    private var timeLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = Calendar.current.isDateInToday(meeting.createdAt) ? "HH:mm" : "dd/MM HH:mm"
        return f.string(from: meeting.createdAt)
    }
}
