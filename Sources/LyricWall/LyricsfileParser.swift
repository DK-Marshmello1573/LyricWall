import Foundation

enum LyricsParser {
    // MARK: - LRCLIB Lyricsfile YAML Parser

    private struct RawWord {
        var text: String = ""
        var startMs: Double?
        var endMs: Double?
    }

    private struct RawLine {
        var text: String = ""
        var startMs: Double?
        var endMs: Double?
        var words: [RawWord] = []
    }

    static func parseLyricsfileYAML(_ yaml: String, fallbackDuration: TimeInterval) -> (lines: [LyricLine], hasWordSync: Bool)? {
        let rawLines = yaml.components(separatedBy: .newlines)
        var parsedLines: [RawLine] = []
        var currentLine: RawLine?
        var currentWord: RawWord?
        var inMetadataSection = false
        var inLinesSection = false
        var inWordsSection = false
        var linesIndent = -1
        var wordsKeyIndent = -1
        var wordsItemIndent = -1
        var offsetMs: Double = 0

        func flushWord() {
            if let word = currentWord, !word.text.isEmpty || word.startMs != nil {
                currentLine?.words.append(word)
            }
            currentWord = nil
        }

        func flushLine() {
            flushWord()
            if let line = currentLine {
                parsedLines.append(line)
            }
            currentLine = nil
        }

        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed == "---" || trimmed == "..." {
                continue
            }

            let indent = leadingSpaces(rawLine)
            let isSequenceItem = (trimmed == "-" || trimmed.hasPrefix("- "))

            // Top-level mapping keys (indent == 0 AND NOT a sequence item `- ...`!).
            // Note: Rust serde_yaml emits sequence items under `lines:` at indent 0 (`- text: ...`).
            if indent == 0 && !isSequenceItem {
                if trimmed == "lines:" || trimmed.hasPrefix("lines:") {
                    flushLine()
                    inMetadataSection = false
                    inLinesSection = true
                    inWordsSection = false
                    linesIndent = -1
                    wordsKeyIndent = -1
                    wordsItemIndent = -1
                    continue
                } else if trimmed == "metadata:" || trimmed.hasPrefix("metadata:") {
                    if inLinesSection { flushLine() }
                    inMetadataSection = true
                    inLinesSection = false
                    inWordsSection = false
                    continue
                } else {
                    if inLinesSection { flushLine() }
                    inMetadataSection = false
                    inLinesSection = false
                    inWordsSection = false
                    continue
                }
            }

            if inMetadataSection {
                if let kv = splitKeyValue(trimmed), (kv.key == "offset_ms" || kv.key == "offsetMs") {
                    offsetMs = Double(unquoteYAML(kv.value)) ?? 0
                }
                continue
            }

            guard inLinesSection else { continue }

            // Exit words section when indentation returns to or above the line-property level.
            // Case A: Non-sequence key at `indent <= wordsKeyIndent` (e.g., `start_ms:` after `words:`
            //         in serde_yaml where `words:` and `- text:` share the same indent!).
            // Case B: Any line (sequence or key) at `indent < wordsItemIndent`.
            // Case C: Sequence item at `indent <= linesIndent` (next line entry!).
            if inWordsSection {
                let backToLineSequence = isSequenceItem && linesIndent >= 0 && indent <= linesIndent
                let backToLineProperty = !isSequenceItem && wordsKeyIndent >= 0 && indent <= wordsKeyIndent
                let dedentedPastWords = wordsItemIndent >= 0 && indent < wordsItemIndent
                if backToLineSequence || backToLineProperty || dedentedPastWords {
                    flushWord()
                    inWordsSection = false
                    wordsKeyIndent = -1
                    wordsItemIndent = -1
                }
            }

            // New line entry (`- ...` or bare `-`)
            if isSequenceItem && !inWordsSection {
                flushLine()
                if linesIndent == -1 { linesIndent = indent }
                currentLine = RawLine()
                if trimmed.hasPrefix("- ") {
                    let remainder = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    applyLineEntryRemainder(remainder, to: &currentLine!, enteringWords: &inWordsSection, wordsKeyIndent: &wordsKeyIndent, lineIndent: indent)
                }
                continue
            }

            // Entering `words:` array under current line
            if !inWordsSection && (trimmed == "words:" || trimmed.hasPrefix("words:")) {
                if currentLine != nil {
                    inWordsSection = true
                    wordsKeyIndent = indent
                    wordsItemIndent = -1
                    // Handle inline flow array e.g. `words: [{text: "Hi", start_ms: 100}]`
                    let afterColon = String(trimmed.dropFirst("words:".count)).trimmingCharacters(in: .whitespaces)
                    if afterColon.hasPrefix("[") && afterColon.hasSuffix("]") {
                        let inlineWords = parseInlineWordArray(afterColon)
                        currentLine?.words.append(contentsOf: inlineWords)
                        inWordsSection = false
                        wordsKeyIndent = -1
                    }
                }
                continue
            }

            if inWordsSection {
                if isSequenceItem {
                    flushWord()
                    if wordsItemIndent == -1 { wordsItemIndent = indent }
                    currentWord = RawWord()
                    if trimmed.hasPrefix("- ") {
                        let remainder = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                        if remainder.hasPrefix("{") && remainder.hasSuffix("}") {
                            for (k, v) in parseFlowMapping(remainder) {
                                applyWordField(key: k, value: v, to: &currentWord!)
                            }
                        } else if let kv = splitKeyValue(remainder) {
                            applyWordField(key: kv.key, value: kv.value, to: &currentWord!)
                        }
                    }
                } else if currentWord != nil, let kv = splitKeyValue(trimmed) {
                    applyWordField(key: kv.key, value: kv.value, to: &currentWord!)
                }
            } else if currentLine != nil, let kv = splitKeyValue(trimmed) {
                if kv.key == "words" {
                    inWordsSection = true
                    wordsKeyIndent = indent
                    wordsItemIndent = -1
                } else {
                    applyLineField(key: kv.key, value: kv.value, to: &currentLine!)
                }
            }
        }

        flushLine()

        guard !parsedLines.isEmpty else { return nil }

        var output: [LyricLine] = []
        var anyWordTiming = false

        for idx in 0..<parsedLines.count {
            let raw = parsedLines[idx]
            let reconstructed = raw.text.isEmpty ? raw.words.map(\.text).joined() : raw.text
            let cleanedText = reconstructed.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanedText.isEmpty else { continue }

            let startMs: Double
            if let s = raw.startMs {
                startMs = s
            } else if let firstWord = raw.words.first?.startMs {
                startMs = firstWord
            } else {
                continue
            }

            let nextLineStartMs: Double? = {
                for j in (idx + 1)..<parsedLines.count {
                    if let s = parsedLines[j].startMs ?? parsedLines[j].words.first?.startMs {
                        return s
                    }
                }
                return nil
            }()

            let endMs: Double
            if let e = raw.endMs, e > startMs {
                endMs = e
            } else if let next = nextLineStartMs, next > startMs {
                endMs = next
            } else if fallbackDuration > 0 {
                endMs = max(startMs + 2000, fallbackDuration * 1000.0)
            } else {
                endMs = startMs + 4000
            }

            var words: [LyricWord] = []
            let timedWords = raw.words.filter { $0.startMs != nil }
            if !timedWords.isEmpty {
                anyWordTiming = true
                for wIdx in 0..<timedWords.count {
                    let w = timedWords[wIdx]
                    let wStartMs = max(0, (w.startMs ?? startMs) - offsetMs)
                    let wStart = wStartMs / 1000.0
                    let wEnd: TimeInterval
                    if let explicitEnd = w.endMs, explicitEnd > (w.startMs ?? 0) {
                        wEnd = max(wStart + 0.04, (explicitEnd - offsetMs) / 1000.0)
                    } else if wIdx + 1 < timedWords.count, let nextStart = timedWords[wIdx + 1].startMs {
                        wEnd = max(wStart + 0.04, (nextStart - offsetMs) / 1000.0)
                    } else {
                        wEnd = max(wStart + 0.08, max(0, endMs - offsetMs) / 1000.0)
                    }
                    words.append(LyricWord(text: w.text, startTime: wStart, endTime: wEnd))
                }
            }

            let adjStart = max(0, startMs - offsetMs) / 1000.0
            let adjEnd = max(adjStart + 0.1, (endMs - offsetMs) / 1000.0)

            output.append(
                LyricLine(
                    id: output.count,
                    text: cleanedText,
                    startTime: adjStart,
                    endTime: adjEnd,
                    words: words
                )
            )
        }

        guard !output.isEmpty else { return nil }
        return (normalizeWordSpacing(output), anyWordTiming)
    }

    private static func applyLineEntryRemainder(
        _ remainder: String,
        to line: inout RawLine,
        enteringWords: inout Bool,
        wordsKeyIndent: inout Int,
        lineIndent: Int
    ) {
        if remainder.hasPrefix("{") && remainder.hasSuffix("}") {
            for (k, v) in parseFlowMapping(remainder) {
                applyLineField(key: k, value: v, to: &line)
            }
            return
        }
        if let kv = splitKeyValue(remainder) {
            if kv.key == "words" {
                enteringWords = true
                wordsKeyIndent = lineIndent + 2
            } else {
                applyLineField(key: kv.key, value: kv.value, to: &line)
            }
        }
    }

    private static func parseInlineWordArray(_ arrayStr: String) -> [RawWord] {
        var results: [RawWord] = []
        guard let regex = try? NSRegularExpression(pattern: #"\{[^}]+\}"#) else { return results }
        let range = NSRange(arrayStr.startIndex..., in: arrayStr)
        for match in regex.matches(in: arrayStr, range: range) {
            guard let r = Range(match.range, in: arrayStr) else { continue }
            var word = RawWord()
            for (k, v) in parseFlowMapping(String(arrayStr[r])) {
                applyWordField(key: k, value: v, to: &word)
            }
            if !word.text.isEmpty || word.startMs != nil {
                results.append(word)
            }
        }
        return results
    }

    private static func parseFlowMapping(_ raw: String) -> [(String, String)] {
        let inner = raw.trimmingCharacters(in: .whitespaces)
        guard inner.hasPrefix("{"), inner.hasSuffix("}") else { return [] }
        let body = String(inner.dropFirst().dropLast())
        var pairs: [(String, String)] = []
        var token = ""
        var quote: Character?
        var escaped = false

        func flushToken() {
            let t = token.trimmingCharacters(in: .whitespaces)
            if let kv = splitKeyValue(t) {
                pairs.append((kv.key, kv.value))
            }
            token = ""
        }

        for ch in body {
            if escaped {
                token.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && quote == "\"" {
                token.append(ch)
                escaped = true
                continue
            }
            if let q = quote {
                token.append(ch)
                if ch == q { quote = nil }
                continue
            }
            if ch == "\"" || ch == "'" {
                quote = ch
                token.append(ch)
            } else if ch == "," {
                flushToken()
            } else {
                token.append(ch)
            }
        }
        flushToken()
        return pairs
    }

    // MARK: - Standard & Enhanced LRC Parser

    static func parseLRC(_ lrc: String, fallbackDuration: TimeInterval) -> (lines: [LyricLine], hasWordSync: Bool) {
        let timestampRegex = try! NSRegularExpression(pattern: "\\[(\\d{1,2}):(\\d{2})(?:[.:](\\d{1,3}))?\\]")
        let wordTimestampRegex = try! NSRegularExpression(pattern: "<(\\d{1,2}):(\\d{2})(?:[.:](\\d{1,3}))?>")

        var offsetSeconds: TimeInterval = 0
        var entries: [(time: TimeInterval, rawText: String)] = []

        for rawLine in lrc.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            // Handle [offset:+/-ms]
            if trimmed.lowercased().hasPrefix("[offset:") && trimmed.hasSuffix("]") {
                let inner = trimmed.dropFirst(8).dropLast()
                if let ms = Double(inner.trimmingCharacters(in: .whitespaces)) {
                    offsetSeconds = ms / 1000.0
                }
                continue
            }

            let nsRange = NSRange(trimmed.startIndex..., in: trimmed)
            let matches = timestampRegex.matches(in: trimmed, range: nsRange)
            guard !matches.isEmpty else { continue }

            guard let lastMatch = matches.last,
                  let textStartRange = Range(lastMatch.range, in: trimmed) else { continue }
            let rawText = String(trimmed[textStartRange.upperBound...]).trimmingCharacters(in: .whitespaces)

            for match in matches {
                if let time = extractTimestamp(from: match, in: trimmed) {
                    entries.append((max(0, time - offsetSeconds), rawText))
                }
            }
        }

        entries.sort { $0.time < $1.time }

        var output: [LyricLine] = []
        var anyWordSync = false

        for idx in 0..<entries.count {
            let entry = entries[idx]
            let nextTime: TimeInterval
            if idx + 1 < entries.count {
                nextTime = max(entry.time + 0.2, entries[idx + 1].time)
            } else if fallbackDuration > entry.time {
                nextTime = fallbackDuration
            } else {
                nextTime = entry.time + 5.0
            }

            // Skip completely empty instrumental spacer lines (they already determine previous end time)
            let stripped = entry.rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            if stripped.isEmpty { continue }

            // Check for enhanced LRC inline word timestamps (<mm:ss.xx>)
            let nsRange = NSRange(entry.rawText.startIndex..., in: entry.rawText)
            let wordMatches = wordTimestampRegex.matches(in: entry.rawText, range: nsRange)

            if !wordMatches.isEmpty {
                anyWordSync = true
                var words: [LyricWord] = []
                var cleanParts: [String] = []

                for wIdx in 0..<wordMatches.count {
                    let match = wordMatches[wIdx]
                    guard let wTime = extractTimestamp(from: match, in: entry.rawText),
                          let matchRange = Range(match.range, in: entry.rawText) else { continue }

                    let endBound: String.Index
                    if wIdx + 1 < wordMatches.count,
                       let nextMatchRange = Range(wordMatches[wIdx + 1].range, in: entry.rawText) {
                        endBound = nextMatchRange.lowerBound
                    } else {
                        endBound = entry.rawText.endIndex
                    }

                    let piece = String(entry.rawText[matchRange.upperBound..<endBound])
                    if piece.isEmpty { continue }

                    let wEnd: TimeInterval
                    if wIdx + 1 < wordMatches.count,
                       let nextWTime = extractTimestamp(from: wordMatches[wIdx + 1], in: entry.rawText) {
                        wEnd = max(wTime + 0.04, nextWTime - offsetSeconds)
                    } else {
                        wEnd = max(wTime + 0.08, nextTime)
                    }

                    words.append(LyricWord(text: piece, startTime: max(0, wTime - offsetSeconds), endTime: wEnd))
                    cleanParts.append(piece)
                }

                let fullText = cleanParts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
                if !fullText.isEmpty {
                    output.append(LyricLine(id: output.count, text: fullText, startTime: entry.time, endTime: nextTime, words: words))
                }
            } else {
                output.append(LyricLine(id: output.count, text: stripped, startTime: entry.time, endTime: nextTime, words: []))
            }
        }

        return (normalizeWordSpacing(output), anyWordSync)
    }

    // MARK: - Plain Lyrics Fallback

    static func parsePlainLyrics(_ plain: String, duration: TimeInterval) -> [LyricLine] {
        let rawLines = plain
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !rawLines.isEmpty else { return [] }

        let total = max(duration, Double(rawLines.count) * 3.5)
        let perLine = total / Double(rawLines.count)

        return rawLines.enumerated().map { idx, text in
            LyricLine(
                id: idx,
                text: text,
                startTime: Double(idx) * perLine,
                endTime: Double(idx + 1) * perLine,
                words: []
            )
        }
    }

    // MARK: - Helpers

    private static func normalizeWordSpacing(_ lines: [LyricLine]) -> [LyricLine] {
        // Ensure word strings concat cleanly to match line text
        lines.map { line in
            guard !line.words.isEmpty else { return line }
            let joined = line.words.map(\.text).joined()
            if joined.trimmingCharacters(in: .whitespaces) == line.text {
                return line
            }
            // If words lacked spaces between tokens, append trailing space except on last token
            let needsSpaces = !line.words.dropLast().contains { $0.text.hasSuffix(" ") } &&
                              !line.words.dropFirst().contains { $0.text.hasPrefix(" ") }
            if needsSpaces && line.text.contains(" ") {
                let spaced = line.words.enumerated().map { idx, word in
                    LyricWord(
                        text: idx < line.words.count - 1 ? word.text + " " : word.text,
                        startTime: word.startTime,
                        endTime: word.endTime
                    )
                }
                return LyricLine(id: line.id, text: line.text, startTime: line.startTime, endTime: line.endTime, words: spaced)
            }
            return line
        }
    }

    private static func leadingSpaces(_ line: String) -> Int {
        var count = 0
        for ch in line {
            if ch == " " { count += 1 }
            else if ch == "\t" { count += 2 }
            else { break }
        }
        return count
    }

    private static func splitKeyValue(_ text: String) -> (key: String, value: String)? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let key = String(text[..<colon]).trimmingCharacters(in: .whitespaces)
        let value = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        return key.isEmpty ? nil : (key, value)
    }

    private static func parseYAMLTimeMs(_ raw: String) -> Double? {
        let cleaned = unquoteYAML(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        if let num = Double(cleaned) {
            return num
        }
        // Fallback: mm:ss.xx formatted timestamp string
        let parts = cleaned.split(separator: ":")
        if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {
            return (m * 60.0 + s) * 1000.0
        }
        return nil
    }

    private static func applyLineField(key: String, value: String, to line: inout RawLine) {
        switch key {
        case "text", "content", "lyric":
            line.text = unquoteYAML(value)
        case "start_ms", "startMs", "startTime", "start_time", "start":
            line.startMs = parseYAMLTimeMs(value)
        case "end_ms", "endMs", "endTime", "end_time", "end":
            line.endMs = parseYAMLTimeMs(value)
        default:
            break
        }
    }

    private static func applyWordField(key: String, value: String, to word: inout RawWord) {
        switch key {
        case "text", "content", "word":
            word.text = unquoteYAML(value)
        case "start_ms", "startMs", "startTime", "start_time", "start":
            word.startMs = parseYAMLTimeMs(value)
        case "end_ms", "endMs", "endTime", "end_time", "end":
            word.endMs = parseYAMLTimeMs(value)
        default:
            break
        }
    }

    private static func unquoteYAML(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.count >= 2 && s.hasPrefix("\"") && s.hasSuffix("\"") {
            let inner = String(s.dropFirst().dropLast())
            var result = ""
            var i = inner.startIndex
            while i < inner.endIndex {
                let c = inner[i]
                if c == "\\" {
                    let next = inner.index(after: i)
                    if next < inner.endIndex {
                        let esc = inner[next]
                        switch esc {
                        case "\"": result.append("\"")
                        case "\\": result.append("\\")
                        case "n": result.append("\n")
                        case "t": result.append("\t")
                        case "r": result.append("\r")
                        case "u":
                            let hexStart = inner.index(after: next)
                            if let hexEnd = inner.index(hexStart, offsetBy: 4, limitedBy: inner.endIndex),
                               let scalar = UInt32(inner[hexStart..<hexEnd], radix: 16),
                               let unicode = UnicodeScalar(scalar) {
                                result.append(Character(unicode))
                                i = hexEnd
                                continue
                            } else {
                                result.append("\\u")
                            }
                        default:
                            result.append(esc)
                        }
                        i = inner.index(after: next)
                        continue
                    }
                }
                result.append(c)
                i = inner.index(after: i)
            }
            return result
        }
        if s.count >= 2 && s.hasPrefix("'") && s.hasSuffix("'") {
            let inner = String(s.dropFirst().dropLast())
            return inner.replacingOccurrences(of: "''", with: "'")
        }
        return s
    }

    private static func extractTimestamp(from match: NSTextCheckingResult, in source: String) -> TimeInterval? {
        guard match.numberOfRanges >= 3,
              let minRange = Range(match.range(at: 1), in: source),
              let secRange = Range(match.range(at: 2), in: source),
              let minutes = Double(source[minRange]),
              let seconds = Double(source[secRange]) else {
            return nil
        }

        var fraction: Double = 0
        if match.numberOfRanges >= 4, let fracRange = Range(match.range(at: 3), in: source) {
            let fracStr = String(source[fracRange])
            if let val = Double(fracStr) {
                fraction = val / pow(10.0, Double(fracStr.count))
            }
        }
        return minutes * 60.0 + seconds + fraction
    }
}
