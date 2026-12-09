import AppKit
import SwiftUI

/// A streamed reply, re-parsed on every change; blocks are cheap and replies are short.
struct MarkdownView: View {
    let text: String
    var midStream = false

    var body: some View {
        BlocksView(blocks: MarkdownBlock.parse(text, midStream: midStream))
            .textSelection(.enabled)
    }
}

private struct BlocksView: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                BlockView(block: block)
            }
        }
    }
}

private struct BlockView: View {
    let block: MarkdownBlock
    @Environment(\.theme) private var theme

    var body: some View {
        switch block {
        case .heading(let level, let text):
            // The top two levels print in the title's rust; smaller headings stay in plain ink.
            Text(MarkdownBlock.inline(text))
                .scaledFont(level <= 1 ? 18 : level == 2 ? 16 : 14, weight: level <= 2 ? .bold : .semibold)
                .foregroundStyle(level <= 2 ? AnyShapeStyle(theme.title) : AnyShapeStyle(theme.text))
                .padding(.top, 2)
        case .paragraph(let text):
            Text(MarkdownBlock.inline(text))
                .fixedSize(horizontal: false, vertical: true)
        case .bulletList(let items):
            ListView(items: items, marker: { _ in "•" })
        case .numberedList(let start, let items):
            ListView(items: items, marker: { "\(start + $0)." })
        case .code(let language, let text):
            CodeBlockView(language: language, text: text)
        case .quote(let blocks):
            BlocksView(blocks: blocks)
                .foregroundStyle(theme.textSecondary)
                .padding(.leading, 13)
                .overlay(alignment: .leading) { QuoteBar() }
        case .table(let table):
            TableView(table: table)
        case .rule:
            StripeRule(height: 4)
        }
    }
}

private struct ListView: View {
    let items: [MarkdownBlock.Item]
    let marker: (Int) -> String
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    if let checked = item.checked {
                        Image(systemName: checked ? "checkmark.square" : "square")
                            .foregroundStyle(theme.teal)
                    } else {
                        Text(marker(index))
                            .foregroundStyle(theme.accent)
                            .monospacedDigit()
                    }
                    BlocksView(blocks: item.blocks)
                }
            }
        }
    }
}

private struct CodeBlockView: View {
    let language: String?
    let text: String
    @State private var copied = false
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language?.isEmpty == false ? language! : "code")
                    .retroLabel(9.5)
                    .foregroundStyle(theme.accent)
                Spacer()
                Button(action: copy) {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(InkButtonStyle(size: 9.5, compact: true))
                .help("Copy code")
                .accessibilityLabel(copied ? "Code copied" : "Copy code")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            ScrollView(.horizontal, showsIndicators: false) {
                Text(text)
                    .scaledFont(12, design: .monospaced)
                    .foregroundStyle(theme.isDark ? theme.teal : theme.text)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
            }
            .modifier(EdgeFade())
        }
        // A typeset block: an inset well with a ruled edge.
        .background(theme.well, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

private struct TableView: View {
    let table: MarkdownBlock.Table
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                GridRow {
                    ForEach(Array(table.header.enumerated()), id: \.offset) { index, cell in
                        Text(MarkdownBlock.inline(cell))
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.accent)
                            .gridColumnAlignment(alignment(index))
                    }
                }
                Rectangle().fill(theme.border).frame(height: 1)
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(MarkdownBlock.inline(cell))
                        }
                    }
                }
            }
            .padding(10)
        }
        .modifier(EdgeFade())
        .background(theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        }
    }

    private func alignment(_ column: Int) -> HorizontalAlignment {
        guard table.alignments.indices.contains(column) else { return .leading }
        switch table.alignments[column] {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

/// The rule beside quoted text: in an answer's block quotes and under a question's attached text.
struct QuoteBar: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle().fill(theme.accent.opacity(0.7)).frame(width: 3)
            .accessibilityHidden(true)
    }
}

/// Word-level changes inline, so the reader sees what a rewrite touched. Both sides are read as
/// plain text, so a rewrite that comes back in markdown doesn't show its `**` and `#` as changes.
struct DiffView: View {
    let original: String
    let modified: String
    @Environment(\.theme) private var theme

    var body: some View {
        Text(attributed)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        let chunks = TextDiffEngine.diff(
            original: MarkdownStripper.plain(original), modified: MarkdownStripper.plain(modified))
        for chunk in chunks {
            switch chunk {
            case .equal(let text):
                result += AttributedString(text)
            case .inserted(let text):
                var part = AttributedString(text)
                part.backgroundColor = theme.teal.opacity(theme.isDark ? 0.24 : 0.16)
                // Underlined too, so an insertion reads without relying on colour.
                part.underlineStyle = .single
                result += part
            case .deleted(let text):
                var part = AttributedString(text)
                part.strikethroughStyle = .single
                part.foregroundColor = theme.accent.opacity(0.9)
                result += part
            }
        }
        return result
    }
}

/// Markdown syntax taken out, the words left: headings, emphasis, inline code, list and quote
/// markers, and links (`[text](url)` keeps the text).
nonisolated enum MarkdownStripper {
    private static let lineRules: [(NSRegularExpression, String)] = [
        // "## Heading" and its optional closing hashes.
        (#"^[ \t]{0,3}#{1,6}[ \t]+(.*?)(?:[ \t]+#+)?[ \t]*$"#, "$1"),
        // "> quoted"
        (#"^[ \t]{0,3}>[ \t]?"#, ""),
        // "- item", "* item", "+ item", "1. item", "1) item", with a task box if there is one.
        (#"^([ \t]*)(?:[-*+]|\d{1,9}[.)])[ \t]+(?:\[[ xX]\][ \t]+)?"#, "$1"),
    ].map { (try! NSRegularExpression(pattern: $0.0, options: [.anchorsMatchLines]), $0.1) }

    private static let inlineRules: [(NSRegularExpression, String)] = [
        // Images and links keep their text.
        (#"!\[([^\]]*)\]\([^)]*\)"#, "$1"),
        (#"\[([^\]]+)\]\([^)]*\)"#, "$1"),
        // Inline code.
        (#"`([^`\n]+)`"#, "$1"),
        // Strong, then strikethrough, then emphasis. Underscores inside words (snake_case) and a
        // lone "*" with spaces round it (2 * 3) are left alone.
        (#"\*\*(?=\S)(.+?)(?<=\S)\*\*"#, "$1"),
        (#"(?<![\w_])__(?=\S)(.+?)(?<=\S)__(?![\w_])"#, "$1"),
        (#"~~(?=\S)(.+?)(?<=\S)~~"#, "$1"),
        (#"(?<![\w*])\*(?=[^\s*])(.+?)(?<=[^\s*])\*(?![\w*])"#, "$1"),
        (#"(?<![\w_])_(?=[^\s_])(.+?)(?<=[^\s_])_(?![\w_])"#, "$1"),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    static func plain(_ markdown: String) -> String {
        var text = markdown
        for (rule, template) in lineRules + inlineRules {
            let range = NSRange(text.startIndex..., in: text)
            text = rule.stringByReplacingMatches(in: text, range: range, withTemplate: template)
        }
        return text
    }
}
