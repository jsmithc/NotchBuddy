import AppKit
import SwiftUI

// MARK: - Lightweight Markdown parser for chat messages

struct ChatMarkdownSegment: Identifiable {
    let id: Int
    let content: Content

    enum Content {
        case text([ChatMarkdownBlock])
        case code(language: String?, code: String)
    }
}

enum ChatMarkdownBlock: Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case list(id: Int, items: [ChatMarkdownListItem])
    case quote(id: Int, text: String)
    case table(id: Int, headers: [String], rows: [[String]])
    case divider(id: Int)

    var id: Int {
        switch self {
        case .heading(let id, _, _),
             .paragraph(let id, _),
             .list(let id, _),
             .quote(let id, _),
             .table(let id, _, _),
             .divider(let id):
            return id
        }
    }
}

struct ChatMarkdownListItem: Identifiable {
    let id: Int
    let marker: String
    let text: String
    let indent: Int
}

enum ChatMarkdownParser {
    private struct Fence {
        let marker: Character
        let length: Int
        let language: String?
    }

    private struct ListItemMatch {
        let marker: String
        let text: String
        let indent: Int
    }

    private struct ParsedTable {
        let headers: [String]
        let rows: [[String]]
        let nextIndex: Int
    }

    /// Chat views re-render every message whenever the message list changes (each streamed
    /// token). Parsing is pure, so reuse results for text that has not changed instead of
    /// re-parsing the whole conversation on every token.
    private final class SegmentsBox { let segments: [ChatMarkdownSegment]; init(_ s: [ChatMarkdownSegment]) { segments = s } }
    nonisolated(unsafe) private static let parseCache: NSCache<NSString, SegmentsBox> = {
        let cache = NSCache<NSString, SegmentsBox>()
        cache.countLimit = 256
        return cache
    }()

    static func cachedParse(_ source: String) -> [ChatMarkdownSegment] {
        let key = source as NSString
        if let hit = parseCache.object(forKey: key) { return hit.segments }
        let segments = parse(source)
        parseCache.setObject(SegmentsBox(segments), forKey: key)
        return segments
    }

    static func parse(_ source: String) -> [ChatMarkdownSegment] {
        let normalized = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\t", with: "  ")
        let lines = normalized.components(separatedBy: "\n")

        var segments: [ChatMarkdownSegment] = []
        var pendingBlocks: [ChatMarkdownBlock] = []
        var nextID = 0

        func takeID() -> Int {
            nextID += 1
            return nextID
        }

        func flushPending() {
            guard !pendingBlocks.isEmpty else { return }
            segments.append(ChatMarkdownSegment(id: takeID(), content: .text(pendingBlocks)))
            pendingBlocks.removeAll(keepingCapacity: true)
        }

        var i = 0
        while i < lines.count {
            let raw = lines[i]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            if let fence = parseFence(trimmed) {
                flushPending()
                i += 1
                var codeLines: [String] = []
                while i < lines.count {
                    if isClosingFence(lines[i], fence: fence) {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                let code = codeLines.joined(separator: "\n").trimmingCharacters(in: .newlines)
                segments.append(ChatMarkdownSegment(id: takeID(), content: .code(language: fence.language, code: code)))
                continue
            }

            if isHorizontalRule(trimmed) {
                pendingBlocks.append(.divider(id: takeID()))
                i += 1
                continue
            }

            if let heading = parseHeading(raw) {
                pendingBlocks.append(.heading(id: takeID(), level: heading.level, text: heading.text))
                i += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteParts: [String] = []
                while i < lines.count {
                    let line = lines[i].trimmingCharacters(in: .whitespaces)
                    guard line.hasPrefix(">") else { break }
                    var text = String(line.dropFirst())
                    if text.hasPrefix(" ") { text.removeFirst() }
                    quoteParts.append(text.trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                let quote = quoteParts.filter { !$0.isEmpty }.joined(separator: " ")
                if !quote.isEmpty {
                    pendingBlocks.append(.quote(id: takeID(), text: quote))
                }
                continue
            }

            if let table = parseTable(lines: lines, start: i) {
                pendingBlocks.append(.table(id: takeID(), headers: table.headers, rows: table.rows))
                i = table.nextIndex
                continue
            }

            if parseListItem(raw) != nil {
                var items: [ChatMarkdownListItem] = []
                while i < lines.count {
                    let line = lines[i]
                    let text = line.trimmingCharacters(in: .whitespaces)
                    if text.isEmpty { break }
                    if parseFence(text) != nil || isHorizontalRule(text) || parseHeading(line) != nil || text.hasPrefix(">") { break }

                    if let match = parseListItem(line) {
                        items.append(ChatMarkdownListItem(id: takeID(), marker: match.marker, text: match.text, indent: match.indent))
                        i += 1
                    } else if let last = items.last, leadingSpaces(line) >= 2 {
                        let joined = last.text + " " + text
                        items[items.count - 1] = ChatMarkdownListItem(id: last.id, marker: last.marker, text: joined, indent: last.indent)
                        i += 1
                    } else {
                        break
                    }
                }
                if !items.isEmpty {
                    pendingBlocks.append(.list(id: takeID(), items: items))
                }
                continue
            }

            var paragraphLines: [String] = []
            while i < lines.count {
                let line = lines[i]
                let text = line.trimmingCharacters(in: .whitespaces)
                if text.isEmpty { break }
                if parseFence(text) != nil || isHorizontalRule(text) || parseHeading(line) != nil || text.hasPrefix(">") || parseListItem(line) != nil || parseTable(lines: lines, start: i) != nil {
                    break
                }
                paragraphLines.append(text)
                i += 1
            }
            if paragraphLines.isEmpty {
                pendingBlocks.append(.paragraph(id: takeID(), text: trimmed))
                i += 1
            } else {
                pendingBlocks.append(.paragraph(id: takeID(), text: paragraphLines.joined(separator: " ")))
            }
        }

        flushPending()
        return segments
    }

    private static func leadingSpaces(_ line: String) -> Int {
        line.prefix { $0 == " " }.count
    }

    private static func parseFence(_ trimmed: String) -> Fence? {
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        let length = trimmed.prefix { $0 == first }.count
        guard length >= 3 else { return nil }
        let rest = trimmed.dropFirst(length).trimmingCharacters(in: .whitespaces)
        if first == "`" && rest.contains("`") { return nil }
        let language = rest.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map(String.init)
        return Fence(marker: first, length: length, language: (language?.isEmpty ?? true) ? nil : language)
    }

    private static func isClosingFence(_ line: String, fence: Fence) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.first == fence.marker else { return false }
        let length = trimmed.prefix { $0 == fence.marker }.count
        guard length >= fence.length else { return false }
        return trimmed.dropFirst(length).trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let compact = trimmed.filter { $0 != " " }
        guard compact.count >= 3, let first = compact.first, first == "-" || first == "*" || first == "_" else { return false }
        return compact.allSatisfy { $0 == first }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var text = line.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("|") { text.removeFirst() }
        if text.hasSuffix("|") { text.removeLast() }
        return text.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isTableSeparatorCell(_ cell: String) -> Bool {
        let trimmed = cell.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-") else { return false }
        let stripped = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
        guard !stripped.isEmpty else { return false }
        return stripped.allSatisfy { $0 == "-" }
    }

    private static func parseTable(lines: [String], start: Int) -> ParsedTable? {
        guard start + 1 < lines.count else { return nil }
        let headerLine = lines[start].trimmingCharacters(in: .whitespaces)
        guard headerLine.contains("|") else { return nil }
        let headers = splitTableRow(headerLine)
        guard !headers.isEmpty, headers.count <= 8 else { return nil }

        let separatorLine = lines[start + 1].trimmingCharacters(in: .whitespaces)
        guard !separatorLine.isEmpty else { return nil }
        let separatorCells = splitTableRow(separatorLine)
        guard separatorCells.count == headers.count, separatorCells.allSatisfy(isTableSeparatorCell) else { return nil }

        var rows: [[String]] = []
        var idx = start + 2
        while idx < lines.count {
            let line = lines[idx].trimmingCharacters(in: .whitespaces)
            if line.isEmpty || !line.contains("|") { break }
            var cells = splitTableRow(line)
            if cells.count < headers.count {
                cells.append(contentsOf: Array(repeating: "", count: headers.count - cells.count))
            } else if cells.count > headers.count {
                cells = Array(cells.prefix(headers.count))
            }
            rows.append(cells)
            idx += 1
        }
        return ParsedTable(headers: headers, rows: rows, nextIndex: idx)
    }

    private static func parseHeading(_ raw: String) -> (level: Int, text: String)? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.first == "#" else { return nil }
        let hashes = trimmed.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = trimmed.dropFirst(hashes)
        guard rest.first == " " || rest.first == "\t" else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (min(hashes, 3), text)
    }

    private static func parseListItem(_ raw: String) -> ListItemMatch? {
        let indentSpaces = leadingSpaces(raw)
        let content = String(raw.dropFirst(indentSpaces))
        guard let first = content.first else { return nil }
        let indent = min(indentSpaces / 2, 4)

        if first == "-" || first == "*" || first == "+" {
            let rest = content.dropFirst()
            guard rest.first == " " || rest.first == "\t" else { return nil }
            let text = rest.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            return ListItemMatch(marker: "•", text: text, indent: indent)
        }

        if first.isNumber {
            let digits = content.prefix { $0.isNumber }
            guard digits.count <= 3 else { return nil }
            let rest = content.dropFirst(digits.count)
            guard let delimiter = rest.first, delimiter == "." || delimiter == ")", rest.dropFirst().first == " " else { return nil }
            let text = rest.dropFirst().trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            return ListItemMatch(marker: String(digits) + String(delimiter), text: text, indent: indent)
        }

        return nil
    }
}

// MARK: - Wrapping layout for tool chips

struct ChatFlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposedWidth = proposal.width ?? .infinity
        let maxWidth = proposedWidth.isFinite && proposedWidth > 0 ? proposedWidth : .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let itemWidth = maxWidth.isFinite ? min(size.width, maxWidth) : size.width
            if x > 0 && x + spacing + itemWidth > maxWidth {
                widestRow = max(widestRow, x)
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            if x > 0 { x += spacing }
            x += itemWidth
            rowHeight = max(rowHeight, size.height)
        }
        widestRow = max(widestRow, x)
        return CGSize(width: proposal.width ?? widestRow, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let itemWidth = maxWidth.isFinite ? min(size.width, maxWidth) : size.width
            if x > bounds.minX && x + spacing + itemWidth > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            if x > bounds.minX { x += spacing }
            subview.place(
                at: CGPoint(x: x, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: itemWidth, height: size.height)
            )
            x += itemWidth
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Tool event chips

struct ChatToolEventsView: View {
    let events: [ToolEvent]
    let tint: Color
    var isCompact: Bool = false

    var body: some View {
        ChatFlowLayout(spacing: 4) {
            ForEach(events) { event in
                HStack(spacing: 4) {
                    Image(systemName: iconName(event.toolName))
                        .font(.system(size: isCompact ? 7.5 : 8.5, weight: .semibold))
                    Text(kindLabel(event.toolName))
                        .font(.system(size: isCompact ? 8 : 8.5, weight: .bold))
                        .foregroundStyle(kindColor(event.toolName))
                    Text(event.summary)
                        .font(.system(size: isCompact ? 8.5 : 9, weight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Color.white.opacity(0.10), in: Capsule())
                .overlay(Capsule().stroke(event.succeeded ? tint.opacity(0.18) : Color.orange.opacity(0.28), lineWidth: 0.6))
                .foregroundStyle(event.succeeded ? tint : .orange)
                .help("\(event.toolName) — \(event.summary)")
            }
        }
    }

    private func kindLabel(_ toolName: String) -> String {
        if toolName.hasPrefix("mcp_") { return "MCP" }
        if toolName == "manage_automations" || toolName == "manage_reminders" || toolName == "manage_calendar" || toolName == "manage_app" || toolName == "design_buddy_style" { return "Skill" }
        return "Tool"
    }

    private func kindColor(_ toolName: String) -> Color {
        if toolName.hasPrefix("mcp_") { return .cyan }
        if toolName == "manage_automations" || toolName == "manage_reminders" || toolName == "manage_calendar" || toolName == "manage_app" || toolName == "design_buddy_style" { return .purple }
        return tint
    }

    private func iconName(_ toolName: String) -> String {
        if toolName.hasPrefix("mcp_") { return "puzzlepiece.extension" }
        switch toolName {
        case "web_search", "fetch_url": return "globe"
        case "capture_screen": return "display"
        case "run_shell": return "terminal.fill"
        case "edit_file", "write_file": return "pencil"
        case "read_file", "list_dir", "grep_search": return "doc.text.magnifyingglass"
        case "manage_automations": return "clock.badge.checkmark"
        case "manage_reminders": return "checklist"
        case "manage_calendar": return "calendar"
        case "manage_app": return "app.badge"
        case "run_chat_command": return "terminal"
        case "design_buddy_style": return "paintpalette.fill"
        case "get_calendar_events": return "calendar"
        case "list_reminders", "add_reminder": return "checklist"
        case "check_gmail": return "envelope.fill"
        case "save_gmail_draft": return "square.and.pencil"
        case "check_github": return "chevron.left.forwardslash.chevron.right"
        default: return "wrench.and.screwdriver.fill"
        }
    }
}

/// Live indicator shown in chat while Buddy is using a skill, MCP tool, or built-in tool.
struct ChatActiveToolStatusView: View {
    let kind: String?
    let status: String
    let tint: Color
    var isCompact: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 5) {
            ProgressView().controlSize(.mini).tint(tint)
            if let kind, !kind.isEmpty {
                Text(kind)
                    .font(.system(size: isCompact ? 8 : 8.5, weight: .bold))
                    .lineLimit(1)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(kindBackground(kind), in: Capsule())
                    .foregroundStyle(kindForeground(kind))
            }
            Text(status)
                .font(.system(size: isCompact ? 10 : 10.5))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(isCompact ? 1 : 2)
        }
    }

    private func kindBackground(_ kind: String) -> Color {
        if kind.hasPrefix("Skill") { return Color.purple.opacity(0.24) }
        if kind.hasPrefix("MCP") { return Color.cyan.opacity(0.20) }
        return Color.white.opacity(0.12)
    }

    private func kindForeground(_ kind: String) -> Color {
        if kind.hasPrefix("Skill") { return .purple }
        if kind.hasPrefix("MCP") { return .cyan }
        return .white.opacity(0.82)
    }
}

// MARK: - Rich chat message content

struct ChatMarkdownView: View {
    let text: String
    let isChatStyle: Bool
    var isCompact: Bool = false
    var tint: Color = .white

    private var bodySize: CGFloat { isCompact ? 10.5 : 11.5 }
    private var codeSize: CGFloat { isCompact ? 8.8 : 9.6 }

    var body: some View {
        let segments = ChatMarkdownParser.cachedParse(text)
        VStack(alignment: .leading, spacing: isCompact ? 4 : 6) {
            ForEach(segments) { segment in
                switch segment.content {
                case .text(let blocks):
                    textGroup(blocks)
                case .code(let language, let code):
                    codeBlock(language: language, code: code)
                }
            }
        }
        .textSelection(.enabled)
        .tint(tint)
    }

    @ViewBuilder
    private func textGroup(_ blocks: [ChatMarkdownBlock]) -> some View {
        let group = VStack(alignment: .leading, spacing: isCompact ? 4 : 5) {
            ForEach(blocks) { block in
                blockView(block)
            }
        }
        if isChatStyle {
            group
                .padding(.horizontal, isCompact ? 7 : 9)
                .padding(.vertical, isCompact ? 5 : 7)
                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.075), lineWidth: 0.7)
                )
                .padding(.leading, isCompact ? 2 : 4)
                .padding(.trailing, isCompact ? 0 : 10)
        } else {
            group
        }
    }

    private func codeBlock(language: String?, code: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let language, !language.isEmpty {
                Text(language.uppercased())
                    .font(.system(size: isCompact ? 7.2 : 8, weight: .bold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.48))
            }
            Text(code.isEmpty ? " " : code)
                .font(.system(size: codeSize, design: .monospaced))
                .lineSpacing(2)
                .foregroundStyle(.white.opacity(0.94))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, isCompact ? 7 : 8)
        .padding(.vertical, isCompact ? 5 : 6)
        .background(Color.black.opacity(0.34), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.7)
        )
        .padding(.leading, isChatStyle ? (isCompact ? 8 : 14) : 6)
        .padding(.trailing, isChatStyle ? (isCompact ? 4 : 10) : 4)
    }

    @ViewBuilder
    private func blockView(_ block: ChatMarkdownBlock) -> some View {
        switch block {
        case .heading(_, let level, let text):
            let size: CGFloat = {
                if isCompact {
                    return level == 1 ? 12 : (level == 2 ? 11.2 : 10.6)
                }
                return level == 1 ? 13.5 : (level == 2 ? 12.5 : 11.5)
            }()
            Text(inlineText(text, size: size, weight: .bold))
                .lineSpacing(1)
                .foregroundStyle(.white.opacity(0.97))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, level == 1 ? 1 : 0)

        case .paragraph(_, let text):
            Text(inlineText(text, size: bodySize))
                .lineSpacing(isCompact ? 2 : 3)
                .foregroundStyle(.white.opacity(0.90))
                .fixedSize(horizontal: false, vertical: true)

        case .list(_, let items):
            VStack(alignment: .leading, spacing: isCompact ? 3 : 3.5) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(item.marker)
                            .font(.system(
                                size: item.marker == "•" ? bodySize : bodySize - 0.6,
                                weight: item.marker == "•" ? .bold : .semibold,
                                design: item.marker == "•" ? .default : .monospaced
                            ))
                            .foregroundStyle(item.marker == "•" ? tint.opacity(0.95) : .white.opacity(0.55))
                            .frame(minWidth: isCompact ? 10 : 13, alignment: .leading)
                        Text(inlineText(item.text, size: bodySize))
                            .lineSpacing(isCompact ? 1.5 : 2.5)
                            .foregroundStyle(.white.opacity(0.90))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, CGFloat(item.indent) * (isCompact ? 6 : 9))
                }
            }

        case .quote(_, let text):
            Text(inlineText(text, size: bodySize - 0.4))
                .italic()
                .lineSpacing(2)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 8)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(tint.opacity(0.55))
                        .frame(width: 2)
                }

        case .table(_, let headers, let rows):
            tableView(headers: headers, rows: rows)

        case .divider:
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)
                .padding(.vertical, 1)
        }
    }

    private func tableView(headers: [String], rows: [[String]]) -> some View {
        let columnCount = max(headers.count, 1)
        let headerSize: CGFloat = isCompact ? 8.8 : 9.4
        let cellSize: CGFloat = isCompact ? 8.8 : 9.5
        return VStack(spacing: 0) {
            tableRow(headers, isHeader: true, columnCount: columnCount, fontSize: headerSize, weight: .semibold)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                Rectangle()
                    .fill(Color.white.opacity(0.075))
                    .frame(height: 0.6)
                tableRow(row, isHeader: false, columnCount: columnCount, fontSize: cellSize, weight: .regular)
                    .background(index % 2 == 1 ? Color.white.opacity(0.022) : Color.clear)
            }
        }
        .background(Color.black.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.09), lineWidth: 0.7)
        )
    }

    private func tableRow(_ cells: [String], isHeader: Bool, columnCount: Int, fontSize: CGFloat, weight: Font.Weight) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<columnCount, id: \.self) { column in
                let raw = column < cells.count ? cells[column] : ""
                Text(inlineText(raw, size: fontSize, weight: weight))
                    .lineSpacing(1.5)
                    .foregroundStyle(isHeader ? .white.opacity(0.88) : .white.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, isCompact ? 5 : 6)
                    .padding(.vertical, isCompact ? 4 : 5)
                if column < columnCount - 1 {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 0.6)
                }
            }
        }
        .background(isHeader ? Color.white.opacity(0.055) : Color.clear)
    }

    private final class AttributedBox { let value: AttributedString; init(_ v: AttributedString) { value = v } }
    nonisolated(unsafe) private static let inlineCache: NSCache<NSString, AttributedBox> = {
        let cache = NSCache<NSString, AttributedBox>()
        cache.countLimit = 1024
        return cache
    }()

    /// AttributedString(markdown:) is costly and was re-run for every block of every message
    /// on each streamed token. Cache by input; the output depends only on these arguments.
    private func inlineText(_ raw: String, size: CGFloat, weight: Font.Weight = .regular) -> AttributedString {
        let key = "\(size)|\(weight)|\(raw)" as NSString
        if let hit = Self.inlineCache.object(forKey: key) { return hit.value }
        let value = buildInlineText(raw, size: size, weight: weight)
        Self.inlineCache.setObject(AttributedBox(value), forKey: key)
        return value
    }

    private func buildInlineText(_ raw: String, size: CGFloat, weight: Font.Weight) -> AttributedString {
        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .inlineOnlyPreservingWhitespace
        options.failurePolicy = .returnPartiallyParsedIfPossible
        var attributed = (try? AttributedString(markdown: raw, options: options)) ?? AttributedString(raw)
        attributed.font = .system(size: size, weight: weight)

        let codeRanges = attributed.runs.compactMap { run -> Range<AttributedString.Index>? in
            guard let intent = run.inlinePresentationIntent, intent.contains(.code) else { return nil }
            return run.range
        }
        for range in codeRanges {
            attributed[range].font = .system(size: max(size - 0.7, 8), weight: .medium, design: .monospaced)
            attributed[range].backgroundColor = Color.white.opacity(0.11)
        }
        return attributed
    }
}
