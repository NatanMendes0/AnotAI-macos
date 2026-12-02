import SwiftUI

struct EnhancedNotesView: View {
    @EnvironmentObject private var store: MeetingStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.uiScale) private var uiScale
    let meetingID: UUID
    let enhancing: Bool
    let onEnhance: () -> Void
    var onSwitchToMinutesPrompt: (() -> Void)?
    let onCopy: (String) -> Void

    private var meeting: Meeting? { store.meeting(meetingID) }

    var body: some View {
        let markdown = meeting?.enhancedMD
        ZStack {
            content(markdown)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(CoastalTheme.surface)
        .animation(reduceMotion ? nil : WorkspaceMotion.minutesReveal, value: enhancing)
        .animation(reduceMotion ? nil : WorkspaceMotion.minutesReveal, value: markdown)
    }

    @ViewBuilder
    private func content(_ markdown: String?) -> some View {
        if enhancing {
            VStack(spacing: 12) {
                ProgressView()
                Text("Combinando suas anotações com a transcrição…")
                    .anotaiTextStyle(.body)
                    .foregroundStyle(CoastalTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
        } else if let md = markdown {
            let summary = md
                .replacingOccurrences(of: "TL;DR:", with: "## Resumo\n")
                .replacingOccurrences(of: "TL;DR", with: "Resumo")
                .replacingOccurrences(of: "TLDR", with: "Resumo")
            VStack(spacing: 0) {
                MeetingCopyAction(
                    instruction: "Copie o resumo em Markdown para compartilhar ou colar em outro aplicativo.",
                    title: "Copiar resumo",
                    copyHelp: "Copia o resumo em Markdown"
                ) {
                    onCopy(summary)
                }

                ScrollView {
                    MarkdownView(markdown: summary)
                        .padding([.horizontal, .bottom], 22)
                        .padding(.top, 14)
                        .frame(maxWidth: UIScale.dimension(780, scale: uiScale, min: 700, max: 1100), alignment: .leading)
                        .frame(maxWidth: .infinity)
                }
                .id(md)
            }
            .transition(WorkspaceMotion.minutesTransition)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .anotaiFont(size: 32)
                    .foregroundStyle(CoastalTheme.accent)
                Text("Transforme suas anotações em um Resumo por IA")
                    .anotaiTextStyle(.title3, weight: .semibold)
                    .foregroundStyle(CoastalTheme.text)
                Text("O AnotAI combina suas anotações com a transcrição para resumir os assuntos discutidos, as decisões e os próximos passos.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(CoastalTheme.secondaryText)
                    .anotaiFont(size: 13)

                HStack(spacing: 10) {
                    Button {
                        if settings.hasAIConfigured {
                            onEnhance()
                        } else {
                            UserDefaults.standard.set("ai", forKey: "settingsSelectedTab")
                            NSApp.activate(ignoringOtherApps: true)
                            openWindow(id: "settings")
                        }
                    } label: {
                        Label(settings.hasAIConfigured ? "Aprimorar com IA" : "Configurar IA", systemImage: "sparkles")
                    }
                    .buttonStyle(.anotaiPrimary)
                    .disabled(settings.hasAIConfigured && !(meeting?.hasTranscript ?? false) && (meeting?.notesMD.isEmpty ?? true))

                    if let onSwitchToMinutesPrompt {
                        Button("Usar outra IA", action: onSwitchToMinutesPrompt)
                            .buttonStyle(.anotaiPlain)
                            .anotaiFont(size: 12.5, weight: .medium)
                            .foregroundStyle(CoastalTheme.infoFg)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(CoastalTheme.infoBg, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CoastalTheme.infoBorder, lineWidth: 1))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
            .transition(.opacity)
        }
    }
}

/// Dependency-free Markdown renderer with headings, lists, checkboxes, quotes, and tables.
struct MarkdownView: View {
    let markdown: String
    @Environment(\.uiScale) private var uiScale

    enum Block: Equatable {
        case heading(Int, String)
        case bullet(String, checked: Bool?)
        case numbered(Int, String)
        case quote(String)
        case table([[String]])
        case rule
        case paragraph(String)
        case code(String, language: String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(Self.parse(markdown).enumerated()), id: \.offset) { _, block in
                render(block)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(CoastalTheme.bodyText)
        .textSelection(.enabled)
    }

    static func parse(_ markdown: String) -> [Block] {
        var blocks: [Block] = []
        let rawLines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var idx = 0
        while idx < rawLines.count {
            let line = rawLines[idx].trimmingCharacters(in: .whitespaces)
            idx += 1
            if line.isEmpty { continue }

            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                let fence = String(line.prefix(3))
                let language = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                while idx < rawLines.count {
                    let next = rawLines[idx]
                    idx += 1
                    if next.trimmingCharacters(in: .whitespaces).hasPrefix(fence) { break }
                    code.append(next)
                }
                blocks.append(.code(code.joined(separator: "\n"), language: language))
                continue
            }

            // Markdown table detection
            if line.hasPrefix("|") && line.hasSuffix("|") {
                var tableRows: [[String]] = []
                let firstCells = parseTableRow(line)
                if !firstCells.isEmpty { tableRows.append(firstCells) }
                while idx < rawLines.count {
                    let next = rawLines[idx].trimmingCharacters(in: .whitespaces)
                    if next.hasPrefix("|") && next.hasSuffix("|") {
                        idx += 1
                        if isSeparatorRow(next) { continue }
                        let cells = parseTableRow(next)
                        if !cells.isEmpty { tableRows.append(cells) }
                    } else {
                        break
                    }
                }
                if !tableRows.isEmpty {
                    blocks.append(.table(tableRows))
                    continue
                }
            }

            if line == "---" || line == "***" {
                blocks.append(.rule)
            } else if line.hasPrefix("### ") {
                blocks.append(.heading(3, localizedHeading(String(line.dropFirst(4)))))
            } else if line.hasPrefix("## ") {
                blocks.append(.heading(2, localizedHeading(String(line.dropFirst(3)))))
            } else if line.hasPrefix("# ") {
                blocks.append(.heading(1, localizedHeading(String(line.dropFirst(2)))))
            } else if line.hasPrefix("- [ ] ") || line.hasPrefix("* [ ] ") {
                blocks.append(.bullet(String(line.dropFirst(6)), checked: false))
            } else if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") || line.hasPrefix("* [x] ") {
                blocks.append(.bullet(String(line.dropFirst(6)), checked: true))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                blocks.append(.bullet(String(line.dropFirst(2)), checked: nil))
            } else if line.hasPrefix("> ") {
                blocks.append(.quote(String(line.dropFirst(2))))
            } else if let (n, rest) = MarkdownView.numberedPrefix(line) {
                blocks.append(.numbered(n, rest))
            } else {
                blocks.append(.paragraph(line))
            }
        }
        return blocks
    }

    private static func parseTableRow(_ line: String) -> [String] {
        let inner = line.dropFirst().dropLast()
        return inner.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isSeparatorRow(_ line: String) -> Bool {
        let cleaned = line.replacingOccurrences(of: "|", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty
    }

    private static func localizedHeading(_ text: String) -> String {
        switch text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "TL;DR", "TLDR": return "Resumo"
        default: return text
        }
    }

    @ViewBuilder
    private func render(_ block: Block) -> some View {
        switch block {
        case .heading(let level, let text):
            styled(text)
                .anotaiTextStyle(
                    level == 1 ? .title2 : level == 2 ? .title3 : .headline,
                    weight: level == 1 ? .bold : .semibold
                )
                .foregroundStyle(CoastalTheme.text)
                .padding(.top, level == 1 ? 2 : 8)
        case .bullet(let text, let checked):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let checked {
                    Image(systemName: checked ? "checkmark.square.fill" : "square")
                        .foregroundStyle(checked ? CoastalTheme.ok : CoastalTheme.accent)
                } else {
                    Text("•").foregroundStyle(CoastalTheme.accent)
                }
                styled(text)
            }
            .anotaiTextStyle(.body)
            .padding(.leading, 4)
        case .numbered(let n, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(n).")
                    .foregroundStyle(CoastalTheme.secondaryText)
                    .monospacedDigit()
                styled(text)
            }
            .anotaiTextStyle(.body)
            .padding(.leading, 4)
        case .quote(let text):
            styled(text)
                .foregroundStyle(CoastalTheme.secondaryText)
                .italic()
                .anotaiTextStyle(.body)
                .padding(.leading, 13)
                .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(CoastalTheme.accent.opacity(0.6))
                    .frame(width: 3)
                }
        case .table(let rows):
            ScrollView(.horizontal) {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.offset) { cIdx, cell in
                            styled(cell)
                                .anotaiFont(size: 12.5, weight: rIdx == 0 ? .semibold : .regular)
                                .foregroundStyle(rIdx == 0 ? CoastalTheme.text : CoastalTheme.bodyText)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: 155 * min(uiScale, 1.5), alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .overlay(alignment: .trailing) {
                                    if cIdx < row.count - 1 {
                                        Rectangle().fill(CoastalTheme.separator).frame(width: 1)
                                    }
                                }
                        }
                    }
                    .background(rIdx == 0 ? CoastalTheme.surfaceSoft : CoastalTheme.surface)
                    if rIdx < rows.count - 1 {
                        Rectangle().fill(CoastalTheme.separator).frame(height: 1)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CoastalTheme.separator, lineWidth: 1))
            }
            .accessibilityLabel("Tabela; role horizontalmente para ver todas as colunas")
        case .rule:
            Divider()
        case .paragraph(let text):
            styled(text)
                .anotaiTextStyle(.body)
        case .code(let code, let language):
            VStack(alignment: .leading, spacing: 8) {
                if !language.isEmpty {
                    Text(language).anotaiFont(size: 10.5, weight: .medium).foregroundStyle(CoastalTheme.secondaryText)
                }
                ScrollView(.horizontal) {
                    Text(code).font(.system(size: 12 * uiScale, design: .monospaced))
                        .fixedSize(horizontal: true, vertical: true).padding(.bottom, 2)
                }
            }
            .padding(12)
            .background(CoastalTheme.surfaceSoft, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    static func numberedPrefix(_ line: String) -> (Int, String)? {
        guard let dot = line.firstIndex(of: ".") else { return nil }
        let head = line[line.startIndex..<dot]
        guard !head.isEmpty, head.count <= 3, head.allSatisfy(\.isNumber), let n = Int(head) else { return nil }
        let afterDot = line.index(after: dot)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        let rest = line[line.index(after: afterDot)...].trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return nil }
        return (n, rest)
    }

    private func styled(_ text: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(text)
    }
}
