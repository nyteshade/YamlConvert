import Foundation
import AppKit

// MARK: - Token types

enum TokenType {
    case key
    case string
    case number
    case boolean
    case null
    case punctuation
    case comment
    case anchor
    case alias
    case tag
    case blockScalar

    var color: NSColor {
        switch self {
        case .key:          return .systemPink
        case .string:       return .systemGreen
        case .number:       return .systemOrange
        case .boolean:      return .systemPurple
        case .null:         return .systemGray
        case .punctuation:  return .secondaryLabelColor
        case .comment:      return .systemGray
        case .anchor:       return .systemYellow
        case .alias:        return .systemTeal
        case .tag:          return .systemIndigo
        case .blockScalar:  return .systemMint
        }
    }

    var fontTraits: NSFontTraitMask {
        switch self {
        case .key:     return .boldFontMask
        case .boolean: return .italicFontMask
        default:       return []
        }
    }
}

// MARK: - Token

private struct Token {
    let type: TokenType
    let range: NSRange
}

// MARK: - Highlighter

struct SyntaxHighlighter {

    static func highlight(
        _ text: String,
        format: DocumentFormat,
        fontSize: CGFloat = 14,
        fontName: String = "SF Mono"
    ) -> NSAttributedString {
        let tokens = format == .json ? JSONLexer.lex(text) : YAMLLexer.lex(text)
        let baseFont = NSFont(name: fontName, size: fontSize)
            ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)

        let result = NSMutableAttributedString(string: text)
        result.setAttributes(
            [.font: baseFont, .foregroundColor: NSColor.textColor],
            range: NSRange(location: 0, length: text.utf16.count)
        )

        for token in tokens {
            let range = token.range
            guard range.location + range.length <= text.utf16.count else { continue }

            var font = baseFont
            if token.type.fontTraits.contains(.boldFontMask) {
                font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
            }
            if token.type.fontTraits.contains(.italicFontMask) {
                font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
            }

            result.setAttributes(
                [.foregroundColor: token.type.color, .font: font],
                range: range
            )
        }

        return result
    }
}

// MARK: - Character helpers

private extension Character {
    var isIdentStart: Bool {
        ("a"..."z").contains(self) || ("A"..."Z").contains(self) || self == "_"
    }
    var isIdent: Bool {
        isIdentStart || ("0"..."9").contains(self) || self == "-"
    }
    var isNewline: Bool { self == "\n" || self == "\r" }
    var isBlank: Bool { self == " " || self == "\t" }
}

// ============================================================================
// MARK: - JSON Lexer
// ============================================================================

private enum JSONLexer {

    static func lex(_ text: String) -> [Token] {
        var tokens: [Token] = []
        let chars = Array(text)
        var i = 0
        let n = chars.count

        // State tracking: we need to know if the next string is a key.
        // In JSON, a string is a key if it appears directly before ':'
        // (with only whitespace between). This means after '{' or ','.
        // Track context: are we expecting a key next?
        var expectKey = false
        var braceDepth = 0
        var bracketDepth = 0

        while i < n {
            let ch = chars[i]

            // Whitespace
            if ch == " " || ch == "\n" || ch == "\r" || ch == "\t" {
                i += 1
                continue
            }

            // Punctuation
            if ch == "{" {
                tokens.append(Token(type: .punctuation, range: nsRange(i, 1)))
                braceDepth += 1
                expectKey = true
                i += 1
                continue
            }
            if ch == "}" {
                tokens.append(Token(type: .punctuation, range: nsRange(i, 1)))
                braceDepth -= 1
                expectKey = false
                i += 1
                continue
            }
            if ch == "[" {
                tokens.append(Token(type: .punctuation, range: nsRange(i, 1)))
                bracketDepth += 1
                expectKey = false
                i += 1
                continue
            }
            if ch == "]" {
                tokens.append(Token(type: .punctuation, range: nsRange(i, 1)))
                bracketDepth -= 1
                expectKey = false
                i += 1
                continue
            }
            if ch == "," {
                tokens.append(Token(type: .punctuation, range: nsRange(i, 1)))
                // After comma inside an object, expect a key
                expectKey = braceDepth > 0
                i += 1
                continue
            }
            if ch == ":" {
                tokens.append(Token(type: .punctuation, range: nsRange(i, 1)))
                expectKey = false  // next is a value
                i += 1
                continue
            }

            // String (could be key or value)
            if ch == "\"" {
                let start = i
                i += 1
                while i < n {
                    if chars[i] == "\\" { i += 2; continue }
                    if chars[i] == "\"" { i += 1; break }
                    i += 1
                }
                let tokenType: TokenType = expectKey ? .key : .string
                tokens.append(Token(type: tokenType, range: nsRange(start, i - start)))
                // After a value string, next could be , or } or ]
                // We don't know yet; expectKey stays as is until we see the next structural char
                continue
            }

            // Number
            if ch == "-" || (ch >= "0" && ch <= "9") {
                let start = i
                i += 1
                while i < n {
                    let c = chars[i]
                    if (c >= "0" && c <= "9") || c == "." || c == "e" || c == "E" || c == "+" || c == "-" {
                        i += 1
                    } else {
                        break
                    }
                }
                tokens.append(Token(type: .number, range: nsRange(start, i - start)))
                expectKey = false
                continue
            }

            // true
            if matchAt(chars, i, "true") && !isIdentAt(chars, i + 4, n) {
                tokens.append(Token(type: .boolean, range: nsRange(i, 4)))
                i += 4
                expectKey = false
                continue
            }

            // false
            if matchAt(chars, i, "false") && !isIdentAt(chars, i + 5, n) {
                tokens.append(Token(type: .boolean, range: nsRange(i, 5)))
                i += 5
                expectKey = false
                continue
            }

            // null
            if matchAt(chars, i, "null") && !isIdentAt(chars, i + 4, n) {
                tokens.append(Token(type: .null, range: nsRange(i, 4)))
                i += 4
                expectKey = false
                continue
            }

            i += 1
        }

        return tokens
    }
}

// ============================================================================
// MARK: - YAML Lexer
// ============================================================================

/// Context-aware YAML lexer that tracks indentation and block/flow state
private enum YAMLLexer {

    // YAML document-level state
    private struct LineInfo {
        let start: Int           // character offset of line start
        let length: Int          // length including newline
        let indent: Int          // number of leading spaces
        let text: String         // line content (without trailing newline)
        let trimmed: String      // trimmed content
        let isEmpty: Bool        // true if only whitespace
        let isComment: Bool      // starts with #
    }

    static func lex(_ text: String) -> [Token] {
        var tokens: [Token] = []

        // Step 1: Split into lines and gather line info
        let lines = splitLines(text)
        let infos = buildLineInfos(lines)

        // Step 2: Determine indentation-based context for each line
        // Track the indentation stack to know if we're in a mapping or sequence
        let contexts = buildContexts(infos)

        // Step 3: Tokenize each line with context
        for (idx, lineInfo) in infos.enumerated() {
            if lineInfo.isEmpty || lineInfo.isComment {
                if lineInfo.isComment {
                    let hashPos = lineInfo.text.distance(
                        from: lineInfo.text.startIndex,
                        to: lineInfo.text.firstIndex(of: "#") ?? lineInfo.text.startIndex
                    )
                    tokens.append(Token(
                        type: .comment,
                        range: NSRange(location: lineInfo.start + hashPos,
                                       length: lineInfo.length - hashPos - 1)
                    ))
                }
                continue
            }

            let context = contexts[idx]
            let base = lineInfo.start
            let indent = lineInfo.indent
            let text = lineInfo.text
            let chars = Array(text)

            // Tokenize with awareness of whether we're at a key position
            tokenizeYAMLLine(
                chars: chars,
                base: base,
                indent: indent,
                context: context,
                into: &tokens
            )
        }

        return tokens
    }

    // Context for a line
    private enum LineContext {
        case blockKey        // This line starts with a block mapping key
        case blockValue      // This line has a value at the current indent
        case sequenceItem    // This line starts with "- " (list item)
        case flowMapping     // Inside flow { ... }
        case flowSequence    // Inside flow [ ... ]
    }

    // MARK: - Line splitting & analysis

    private static func splitLines(_ text: String) -> [String] {
        // Split but keep empty trailing lines
        var lines = text.components(separatedBy: "\n")
        // Restore trailing newline if present (components drops last empty)
        if text.hasSuffix("\n") {
            lines.append("")
        }
        return lines
    }

    private static func buildLineInfos(_ lines: [String]) -> [LineInfo] {
        var offset = 0
        var infos: [LineInfo] = []

        for line in lines {
            let lineLen = line.count
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " }).count
            let isEmpty = trimmed.isEmpty
            // Also count \r as empty
            let isReallyEmpty = isEmpty || line.allSatisfy({ $0 == "\r" || $0 == " " || $0 == "\t" })
            let isComment = trimmed.hasPrefix("#") && !trimmed.isEmpty

            infos.append(LineInfo(
                start: offset,
                length: lineLen + 1,  // +1 for newline
                indent: indent,
                text: line,
                trimmed: trimmed,
                isEmpty: isReallyEmpty,
                isComment: isComment
            ))
            offset += lineLen + 1
        }
        return infos
    }

    /// Determine the context for each line based on indentation
    private static func buildContexts(_ infos: [LineInfo]) -> [LineContext] {
        var contexts = [LineContext](repeating: .blockKey, count: infos.count)
        var indentStack: [(indent: Int, context: LineContext)] = [(0, .blockKey)]

        for (idx, info) in infos.enumerated() {
            if info.isEmpty || info.isComment {
                contexts[idx] = .blockKey // irrelevant but harmless
                continue
            }

            let trimmed = info.trimmed

            // Pop any deeper contexts from the stack
            while let top = indentStack.last, info.indent < top.indent {
                indentStack.removeLast()
            }

            // Determine line type by looking at first non-space characters
            if trimmed.hasPrefix("- ") || trimmed == "-" {
                // Sequence item
                contexts[idx] = .sequenceItem
                // Push or update sequence context
                if let top = indentStack.last, top.indent == info.indent, top.context == .sequenceItem {
                    // Already in sequence at this indent
                } else {
                    indentStack.append((info.indent, .sequenceItem))
                }
            } else if trimmed.hasPrefix("{") || trimmed.contains(": {") || trimmed.hasPrefix("[") {
                // Flow style start
                contexts[idx] = .blockKey  // could be a key with flow value
            } else if trimmed.contains(":") {
                // Find first colon that's a mapping colon
                let colonPos = findFirstMappingColon(in: trimmed)
                if colonPos >= 0 {
                    contexts[idx] = .blockKey
                    // Check what comes after the colon
                    let afterColon = String(trimmed[trimmed.index(trimmed.startIndex,
                                            offsetBy: colonPos + 1)...]).trimmingCharacters(in: .whitespaces)
                    if afterColon.isEmpty || afterColon.hasPrefix("#") {
                        // Empty value means child mapping/sequence follows
                        indentStack.append((info.indent + 2, .blockValue))
                    }
                } else {
                    contexts[idx] = .blockValue
                }
            } else {
                // Plain value line (no colon at this level)
                contexts[idx] = .blockValue
            }
        }

        return contexts
    }

    // MARK: - Line tokenization

    private static func tokenizeYAMLLine(
        chars: [Character],
        base: Int,
        indent: Int,
        context: LineContext,
        into tokens: inout [Token]
    ) {
        let n = chars.count
        var i = indent  // start after indentation

        // Handle sequence dash first
        if context == .sequenceItem {
            // Look for "- " and highlight dash as punctuation
            while i < n && chars[i] == " " { i += 1 }
            if i < n && chars[i] == "-" {
                tokens.append(Token(type: .punctuation, range: nsRange(base + i, 1)))
                i += 1
                // Skip space after dash
                if i < n && chars[i] == " " { i += 1 }
            }
        }

        // --- Find key:value separator ---
        // Search for a colon that acts as a mapping key separator
        let keyEnd: Int? = findKeyColonEnd(chars: chars, start: i)

        if let keyEnd = keyEnd, keyEnd > i {
            // We have a key: highlight it
            tokens.append(Token(type: .key, range: nsRange(base + i, keyEnd - i)))
            // Highlight the colon
            tokens.append(Token(type: .punctuation, range: nsRange(base + keyEnd, 1)))

            // After colon, tokenize the value part
            var vi = keyEnd + 1
            // Skip exactly one space (YAML requires space after colon)
            if vi < n && chars[vi] == " " { vi += 1 }
            tokenizeValue(chars: chars, base: base, start: vi, into: &tokens)
            return
        }

        // No key found — tokenize as a plain value
        tokenizeValue(chars: chars, base: base, start: i, into: &tokens)
    }

    /// Find the end position (before colon) of the first mapping key
    private static func findKeyColonEnd(chars: [Character], start: Int) -> Int? {
        let n = chars.count
        var i = start
        var inSQ = false
        var inDQ = false

        while i < n {
            let ch = chars[i]

            // Toggle quote states
            if ch == "'" && !inDQ {
                inSQ.toggle()
                i += 1
                if inSQ && i < n && chars[i] == "'" { i += 1 }  // escaped quote
                continue
            }
            if ch == "\"" && !inSQ {
                inDQ.toggle()
                i += 1
                continue
            }
            if inDQ && ch == "\\" { i += 2; continue }

            // Colon outside quotes = mapping separator
            if ch == ":" && !inSQ && !inDQ {
                // Must be at end of line or followed by space
                if i == n - 1 || chars[i + 1] == " " || chars[i + 1] == "\t" || chars[i + 1] == "\r" {
                    return i
                }
                // Also check: followed by newline is not possible here since chars are one line
            }

            i += 1
        }
        return nil
    }

    /// Tokenize the value portion of a line
    private static func tokenizeValue(
        chars: [Character],
        base: Int,
        start: Int,
        into tokens: inout [Token]
    ) {
        let n = chars.count
        var i = start

        while i < n {
            let ch = chars[i]

            // Skip whitespace
            if ch == " " || ch == "\t" || ch == "\r" {
                i += 1
                continue
            }

            // Inline comment
            if ch == "#" {
                tokens.append(Token(type: .comment, range: nsRange(base + i, n - i)))
                return
            }

            // Flow punctuation
            if ch == "{" || ch == "}" || ch == "[" || ch == "]" || ch == "," {
                tokens.append(Token(type: .punctuation, range: nsRange(base + i, 1)))
                i += 1
                continue
            }

            // Anchor &foo
            if ch == "&" {
                let startPos = i
                i += 1
                while i < n && chars[i].isIdent { i += 1 }
                tokens.append(Token(type: .anchor, range: nsRange(base + startPos, i - startPos)))
                continue
            }

            // Alias *foo
            if ch == "*" && i + 1 < n && chars[i + 1].isIdentStart {
                let startPos = i
                i += 1
                while i < n && chars[i].isIdent { i += 1 }
                tokens.append(Token(type: .alias, range: nsRange(base + startPos, i - startPos)))
                continue
            }

            // Tag !foo
            if ch == "!" {
                let startPos = i
                i += 1
                while i < n && !chars[i].isWhitespace && chars[i] != ":" && chars[i] != "," && chars[i] != "#" {
                    i += 1
                }
                tokens.append(Token(type: .tag, range: nsRange(base + startPos, i - startPos)))
                continue
            }

            // Block scalar | or >
            if ch == "|" || ch == ">" {
                let startPos = i
                i += 1
                while i < n && (chars[i] == "+" || chars[i] == "-" || chars[i].isNumber) { i += 1 }
                tokens.append(Token(type: .blockScalar, range: nsRange(base + startPos, i - startPos)))
                continue
            }

            // Single-quoted string
            if ch == "'" {
                let startPos = i
                i += 1
                while i < n {
                    if chars[i] == "'" && (i + 1 >= n || chars[i + 1] != "'") {
                        i += 1; break
                    }
                    if chars[i] == "'" { i += 2; continue }
                    i += 1
                }
                tokens.append(Token(type: .string, range: nsRange(base + startPos, i - startPos)))
                continue
            }

            // Double-quoted string
            if ch == "\"" {
                let startPos = i
                i += 1
                while i < n {
                    if chars[i] == "\\" { i += 2; continue }
                    if chars[i] == "\"" { i += 1; break }
                    i += 1
                }
                tokens.append(Token(type: .string, range: nsRange(base + startPos, i - startPos)))
                continue
            }

            // Boolean
            if matchAt(chars, i, "true") && isValueEndAt(chars, i + 4, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 4)))
                i += 4; continue
            }
            if matchAt(chars, i, "false") && isValueEndAt(chars, i + 5, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 5)))
                i += 5; continue
            }
            if matchAt(chars, i, "True") && isValueEndAt(chars, i + 4, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 4)))
                i += 4; continue
            }
            if matchAt(chars, i, "False") && isValueEndAt(chars, i + 5, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 5)))
                i += 5; continue
            }
            if matchAtLower(chars, i, "yes") && isValueEndAt(chars, i + 3, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 3)))
                i += 3; continue
            }
            if matchAtLower(chars, i, "no") && isValueEndAt(chars, i + 2, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 2)))
                i += 2; continue
            }
            if matchAtLower(chars, i, "on") && isValueEndAt(chars, i + 2, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 2)))
                i += 2; continue
            }
            if matchAtLower(chars, i, "off") && isValueEndAt(chars, i + 3, n) {
                tokens.append(Token(type: .boolean, range: nsRange(base + i, 3)))
                i += 3; continue
            }

            // Null
            if matchAtLower(chars, i, "null") && isValueEndAt(chars, i + 4, n) {
                tokens.append(Token(type: .null, range: nsRange(base + i, 4)))
                i += 4; continue
            }
            if ch == "~" && isValueEndAt(chars, i + 1, n) {
                tokens.append(Token(type: .null, range: nsRange(base + i, 1)))
                i += 1; continue
            }

            // Number
            if ch.isNumber || (ch == "-" && i + 1 < n && (chars[i + 1].isNumber || chars[i + 1] == ".")) {
                let startPos = i
                if ch == "-" { i += 1 }
                while i < n && (chars[i].isNumber || chars[i] == "." ||
                                chars[i] == "e" || chars[i] == "E" ||
                                chars[i] == "+" || chars[i] == "-") {
                    if (chars[i] == "+" || chars[i] == "-") &&
                        i > startPos + 1 && chars[i - 1].lowercased() != "e" {
                        break
                    }
                    i += 1
                }
                tokens.append(Token(type: .number, range: nsRange(base + startPos, i - startPos)))
                continue
            }

            // Plain text (remainder of line) — skip it
            break
        }
    }

    // MARK: - Helpers

    /// Find the first colon that acts as a mapping key separator in the trimmed line
    private static func findFirstMappingColon(in trimmed: String) -> Int {
        let chars = Array(trimmed)
        var inSQ = false, inDQ = false
        for i in 0..<chars.count {
            let ch = chars[i]
            if ch == "'" && !inDQ { inSQ.toggle(); continue }
            if ch == "\"" && !inSQ { inDQ.toggle(); continue }
            if inDQ && ch == "\\" { continue }  // skip next char handled separately
            if ch == ":" && !inSQ && !inDQ {
                return i
            }
        }
        return -1
    }
}

// MARK: - Shared helpers

private func nsRange(_ location: Int, _ length: Int) -> NSRange {
    NSRange(location: location, length: length)
}

private func matchAt(_ chars: [Character], _ i: Int, _ s: String) -> Bool {
    let n = chars.count
    let sChars = Array(s)
    guard i + sChars.count <= n else { return false }
    for j in 0..<sChars.count {
        if chars[i + j] != sChars[j] { return false }
    }
    return true
}

private func matchAtLower(_ chars: [Character], _ i: Int, _ s: String) -> Bool {
    let n = chars.count
    let sChars = Array(s)
    guard i + sChars.count <= n else { return false }
    for j in 0..<sChars.count {
        if chars[i + j].lowercased() != sChars[j].lowercased() { return false }
    }
    return true
}

private func isIdentAt(_ chars: [Character], _ i: Int, _ n: Int) -> Bool {
    guard i < n else { return false }
    return chars[i].isIdent
}

private func isValueEndAt(_ chars: [Character], _ i: Int, _ n: Int) -> Bool {
    if i >= n { return true }
    let ch = chars[i]
    return ch.isWhitespace || ch == "," || ch == "]" || ch == "}" || ch == "#"
}
