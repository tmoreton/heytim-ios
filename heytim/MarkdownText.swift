import SwiftUI

/// Renders assistant responses with block-level markdown (headings, paragraphs,
/// bullets, fenced code blocks) and inline bold/italic/code/links via
/// AttributedString. Good enough for chat output without pulling in a library.
struct MarkdownText: View {
    let text: String
    var baseFont: Font = .system(size: 17, design: .serif)
    var color: Color = Theme.textPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(parse(text).enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func view(for block: MDBlock) -> some View {
        switch block {
        case .heading(let level, let content):
            Text(inline(content))
                .font(.system(size: headingSize(level), weight: .bold, design: .serif))
                .foregroundColor(color)
                .fixedSize(horizontal: false, vertical: true)

        case .paragraph(let content):
            Text(inline(content))
                .font(baseFont)
                .foregroundColor(color)
                .fixedSize(horizontal: false, vertical: true)

        case .bullet(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .font(baseFont)
                            .foregroundColor(color)
                        Text(inline(item))
                            .font(baseFont)
                            .foregroundColor(color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

        case .numbered(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(idx + 1).")
                            .font(baseFont)
                            .foregroundColor(color)
                            .monospacedDigit()
                        Text(inline(item))
                            .font(baseFont)
                            .foregroundColor(color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

        case .code(let content, let lang):
            VStack(alignment: .leading, spacing: 4) {
                if let lang, !lang.isEmpty {
                    Text(lang)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                }
                Text(content)
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundColor(color)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.black.opacity(0.05))
                    )
            }
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 26
        case 2: return 22
        case 3: return 19
        default: return 18
        }
    }

    /// Inline-markdown via AttributedString. Falls back to plain text on parse failure.
    private func inline(_ s: String) -> AttributedString {
        (try? AttributedString(
            markdown: s,
            options: .init(
                allowsExtendedAttributes: true,
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        )) ?? AttributedString(s)
    }
}

// MARK: - Block parser

enum MDBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullet([String])
    case numbered([String])
    case code(String, lang: String?)
}

private func parse(_ source: String) -> [MDBlock] {
    var blocks: [MDBlock] = []
    let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

    var i = 0
    while i < lines.count {
        let line = lines[i]
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        // Fenced code block: ```lang ... ```
        if trimmed.hasPrefix("```") {
            let lang = String(trimmed.dropFirst(3))
                .trimmingCharacters(in: .whitespaces)
            var body: [String] = []
            i += 1
            while i < lines.count {
                let ln = lines[i]
                if ln.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    i += 1
                    break
                }
                body.append(ln)
                i += 1
            }
            blocks.append(.code(body.joined(separator: "\n"), lang: lang.isEmpty ? nil : lang))
            continue
        }

        // Heading
        if let headingLevel = leadingHashCount(in: trimmed) {
            let content = String(trimmed.dropFirst(headingLevel))
                .trimmingCharacters(in: .whitespaces)
            blocks.append(.heading(level: headingLevel, text: content))
            i += 1
            continue
        }

        // Blank line
        if trimmed.isEmpty {
            i += 1
            continue
        }

        // Bullet list
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            var items: [String] = []
            while i < lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("- ") { items.append(String(t.dropFirst(2))) }
                else if t.hasPrefix("* ") { items.append(String(t.dropFirst(2))) }
                else { break }
                i += 1
            }
            blocks.append(.bullet(items))
            continue
        }

        // Numbered list (1. 2. ...)
        if let _ = trimmed.range(of: #"^\d+\.\s"#, options: .regularExpression) {
            var items: [String] = []
            while i < lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if let range = t.range(of: #"^\d+\.\s"#, options: .regularExpression) {
                    items.append(String(t[range.upperBound...]))
                } else {
                    break
                }
                i += 1
            }
            blocks.append(.numbered(items))
            continue
        }

        // Paragraph — consume contiguous non-blank lines
        var paragraphLines: [String] = []
        while i < lines.count {
            let t = lines[i].trimmingCharacters(in: .whitespaces)
            if t.isEmpty { break }
            if t.hasPrefix("#") { break }
            if t.hasPrefix("```") { break }
            if t.hasPrefix("- ") || t.hasPrefix("* ") { break }
            if t.range(of: #"^\d+\.\s"#, options: .regularExpression) != nil { break }
            paragraphLines.append(lines[i])
            i += 1
        }
        if !paragraphLines.isEmpty {
            blocks.append(.paragraph(paragraphLines.joined(separator: " ")))
        }
    }
    return blocks
}

private func leadingHashCount(in s: String) -> Int? {
    var count = 0
    for ch in s {
        if ch == "#" { count += 1 }
        else { break }
    }
    guard count >= 1, count <= 6 else { return nil }
    let rest = s.dropFirst(count)
    guard rest.first == " " else { return nil }
    return count
}
