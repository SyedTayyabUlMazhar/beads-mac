//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

/// Issue text rendered as the Markdown people write in it: headings, bullet lists, fenced
/// code, inline emphasis and code, and links, including bare URLs.
///
/// SwiftUI's own Markdown support is inline only: it parses headings but draws them as
/// plain text, so the block structure is handled here and each block's inline content is
/// left to Foundation.
struct MarkdownText: View {
    let source: String
    var font: Font = .callout

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(MarkdownBlock.parse(source).enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(MarkdownBlock.inline(text))
                .font(Self.headingFont(level))
                .padding(.top, 4)
        case .paragraph(let text):
            Text(MarkdownBlock.inline(text)).font(font)
        case .code(let text):
            Text(text)
                .font(.system(.callout, design: .monospaced))
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        }
    }

    private static func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title3.weight(.semibold)
        case 2: .headline
        default: .subheadline.weight(.semibold)
        }
    }
}

enum MarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case code(String)

    static func parse(_ source: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var code: [String]?

        func flush() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: "\n")))
            paragraph = []
        }

        for raw in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if var lines = code {
                if trimmed.hasPrefix("```") {
                    blocks.append(.code(lines.joined(separator: "\n")))
                    code = nil
                } else {
                    lines.append(line)
                    code = lines
                }
                continue
            }
            if trimmed.hasPrefix("```") {
                flush()
                code = []
            } else if trimmed.isEmpty {
                flush()
            } else if let heading = heading(trimmed) {
                flush()
                blocks.append(heading)
            } else {
                paragraph.append(bulleted(line))
            }
        }
        /* An unclosed fence still shows its contents rather than dropping them. */
        if let code { blocks.append(.code(code.joined(separator: "\n"))) }
        flush()
        return blocks
    }

    /// `#` to `######` followed by a space, as CommonMark has it; `#tag` stays text.
    private static func heading(_ line: String) -> MarkdownBlock? {
        let hashes = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        guard rest.isEmpty || rest.first == " " else { return nil }
        return .heading(level: hashes, text: rest.trimmingCharacters(in: .whitespaces))
    }

    /// Inline-only parsing leaves `- item` as typed, so list markers become bullets here,
    /// keeping their indentation.
    private static func bulleted(_ line: String) -> String {
        let indent = line.prefix(while: { $0 == " " || $0 == "\t" })
        let rest = line.dropFirst(indent.count)
        for marker in ["- ", "* ", "+ "] where rest.hasPrefix(marker) {
            return indent + "• " + rest.dropFirst(marker.count)
        }
        return line
    }

    /// Inline Markdown, with any URL not already inside a Markdown link made clickable too.
    static func inline(_ text: String) -> AttributedString {
        var result = (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
        linkBareURLs(in: &result)
        return result
    }

    private static let detector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue)

    private static func linkBareURLs(in string: inout AttributedString) {
        guard let detector else { return }
        let plain = String(string.characters)
        let matches = detector.matches(in: plain, range: NSRange(plain.startIndex..., in: plain))
        for match in matches {
            guard let url = match.url, let range = Range(match.range, in: string) else { continue }
            if string[range].runs.contains(where: { $0.link != nil }) { continue }
            string[range].link = url
        }
    }
}
