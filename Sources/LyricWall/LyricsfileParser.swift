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
        var inLinesSection = false
        var inWordsSection = false
        var linesIndent = -1
        var wordsIndent = -1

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
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }

            let indent = leadingSpaces(rawLine)

            // Detect top-level section switches
            if indent == 0 {
                if trimmed == "lines:" || trimmed.hasPrefix("lines:") {
                    flushLine()
                    inLinesSection = true
                    inWordsSection = false
                    linesIndent = -1
                    wordsIndent = -1
                    continue
                } else {
                    if inLinesSection {
                        flushLine()
                    }
                    inLinesSection = false
                    inWordsSection = false
                    continue
                }
            }

            guard inLinesSection else { continue }

            // Handle leaving the words section when indent drops back to line level
            if inWordsSection && wordsIndent >= 0 && indent < wordsIndent {
                flushWord()
                inWordsSection = false
                wordsIndent = -1
            }

            // New line entry (`- ...`)
            if trimmed.hasPrefix("- ") && (!inWordsSection || (linesIndent >= 0 && indent <= linesIndent)) {
                flushLine()
                inWordsSection = false
                wordsIndent = -1
                if linesIndent == -1 { linesIndent = indent }
                currentLine = RawLine()
                let remainder = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if let kv = splitKeyValue(remainder) {
                    applyLineField(key: kv.key, value: kv.value, to: &currentLine!)
                }
                continue
            }

            // Entering words array under current line
            if trimmed == "words:" || trimmed.hasPrefix("words:") {
                if currentLine != nil {
                    inWordsSection = true
                    wordsIndent = -1
                }
                continue
            }

            if inWordsSection {
                if trimmed.hasPrefix("- ") {
                    flushWord()
                    if wordsIndent == -1 { wordsIndent = indent }
                    currentWord = RawWord()
                    let remainder = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    if let kv = splitKeyValue(remainder) {
                        applyWordField(key: kv.key, value: kv.value, to: &currentWord!)
                    }
                } else if currentWord != nil, let kv = splitKeyValue(trimmed) {
                    applyWordField(key: kv.key, value: kv.value, to: &currentWord!)
                }
            } else if currentLine != nil, let kv = splitKeyValue(trimmed) {
                if kv.key == "words" {
                    inWordsSection = true
                    wordsIndent = -1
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
                    let wStart = (w.startMs ?? startMs) / 1000.0
                    let wEnd: TimeInterval
                    if let explicitEnd = w.endMs, explicitEnd > (w.startMs ?? 0) {
                        wEnd = explicitEnd / 1000.0
                    } else if wIdx + 1 < timedWords.count, let nextStart = timedWords[wIdx + 1].startMs {
                        wEnd = max(wStart + 0.04, nextStart / 1000.0)
                    } else {
                        wEnd = max(wStart + 0.08, endMs / 1000.0)
                    }
                    words.append(LyricWord(text: w.text, startTime: wStart, endTime: wEnd))
                }
            }

            output.append(
                LyricLine(
                    id: output.count,
                    text: cleanedText,
                    startTime: startMs / 1000.0,
                    endTime: endMs / 1000.0,
                    words: words
                )
            )
        }

        guard !output.isEmpty else { return nil }
        return (normalizeWordSpacing(output), anyWordTiming)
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

    private static func applyLineField(key: String, value: String, to line: inout RawLine) {
        switch key {
        case "text":
            line.text = unquoteYAML(value)
        case "start_ms", "startMs":
            line.startMs = Double(unquoteYAML(value))
        case "end_ms", "endMs":
            line.endMs = Double(unquoteYAML(value))
        default:
            break
        }
    }

    private static func applyWordField(key: String, value: String, to word: inout RawWord) {
        switch key {
        case "text":
            word.text = unquoteYAML(value)
        case "start_ms", "startMs":
            word.startMs = Double(unquoteYAML(value))
        case "end_ms", "endMs":
            word.endMs = Double(unquoteYAML(value))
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
