import Foundation
import NaturalLanguage

// MARK: - Directional & Semantic Sub-Modes (Public UI Contract)

enum PhoneCallDirection: Equatable {
    case incoming
    case outgoing
    case missed
}

enum MessageDirection: Equatable {
    case incoming
    case outgoing
}

struct ChatBubbleItem: Equatable, Identifiable {
    let id: String
    let text: String
    let direction: MessageDirection
    let staggerDelay: Double
    let isNewOnThisLine: Bool
}

enum ExtendedWidgetTemplate: Equatable {
    case liveActivityBar
    case paymentReceipt
    case mediaPlayerCard
    case socialPostCard
    case passTicketCard
    case meterGaugeCard
    case liveScoreCard
    case systemBannerCard
    case documentPreviewCard
    case gridStatusCard
    case fortuneOrbCard
    case commerceOrderCard
}

struct ExtendedWidgetData: Equatable {
    let category: LiveOSWidgetCategory
    let template: ExtendedWidgetTemplate
    let appName: String
    let symbolName: String
    let accentHex: UInt32
    let secondaryAccentHex: UInt32?
    let badge: String
    let headline: String
    let subheadline: String
    let metricValue: String
    let metricLabel: String
    let progress: Double
    let emoji: String
    let pills: [String]
}

enum MapsMode: Equatable {
    case pullUp
    case ride
    case surrounded
}

enum ClockMode: Equatable {
    case clock
    case alarm
    case countdown
}

enum SocialFeedMode: Equatable {
    case follow
    case like
    case block
    case viral
}

enum ArcadeGameMode: Equatable {
    case hideAndSeek
    case shieldHP
    case scoreboard
    case casino
}

// MARK: - Context Event Types (Public UI Contract)

enum ContextualWidgetKind: Equatable {
    case ambientAudio
    case maps(destination: String, subtitle: String, statusTag: String, mode: MapsMode)
    case wallet(cardTitle: String, balance: String, merchant: String, amount: String)
    case stocks(ticker: String, subtitle: String, deltaText: String, isPositive: Bool)
    case messages(sender: String, bubbles: [ChatBubbleItem], statusTag: String, isRead: Bool)
    case phone(contact: String, subtitle: String, direction: PhoneCallDirection)
    case gameCenter(title: String, badge: String, rankLabel: String, isTrophy: Bool)
    case weather(condition: String, temp: String, detail: String, symbol: String, high: String, low: String)
    case boardingPass(origin: String, dest: String, flight: String, gate: String, seat: String)
    case siri(query: String, reply: String)
    case noiseMeter(label: String, dbValue: Int)
    case reminders(title: String, tag: String, items: [String])
    case smartHome(count: String, subtitle: String, tag: String)
    case doorbell(title: String, subtitle: String, tag: String)
    case targetRadar(label: String, accuracy: Int, tag: String)
    case tradeOffer(giveEmoji: String, giveLabel: String, getEmoji: String, getLabel: String)
    case heartPulse(mood: String, bpm: Int, detail: String)
    case odometer(title: String, miles: Int, tag: String)
    case growth(title: String, heightLabel: String, detail: String)
    case clock(timeLabel: String, label: String, mode: ClockMode)
    case timer(totalSeconds: Int, label: String, cueStartTime: TimeInterval)
    case battery(percent: Int, isCharging: Bool, detail: String)
    case camera(mode: String, caption: String)
    case calendar(month: String, day: String, eventTitle: String, subtitle: String)
    case fitness(move: Double, exercise: Double, stand: Double, label: String)
    case focus(modeName: String, detail: String)
    case spotlight(query: String, resultHint: String, isGoogle: Bool)
    case airdrop(sender: String, item: String)
    case notes(title: String, body: String)
    case dining(title: String, subtitle: String, emoji: String)
    case love(mood: String, subtitle: String, emoji: String, isHeartbreak: Bool)
    case vinyl(label: String, subtitle: String)
    case musicPlayer(title: String, artist: String, badge: String)
    case fashion(item: String, subtitle: String, emoji: String)
    case socialFeed(handle: String, caption: String, metric: String, mode: SocialFeedMode)
    case arcadeGame(title: String, detail: String, badge: String, mode: ArcadeGameMode)
    case scanner(title: String, count: Int, emoji: String, subtitle: String)
    case voiceMemo(title: String, durationLabel: String)
    case translate(sourceLang: String, sourceText: String, targetLang: String, targetText: String)
    case compass(heading: Int, direction: String, detail: String)
    case calculator(expression: String, result: String)
    case radio(frequency: String, station: String)
    case screenTime(title: String, hours: String, subtitle: String)
    case faceID(isUnlocked: Bool, title: String, detail: String)
    case extended(ExtendedWidgetData)

    var category: LiveOSWidgetCategory? {
        switch self {
        case .ambientAudio: return nil
        case .maps: return .maps
        case .wallet: return .wallet
        case .stocks: return .stocks
        case .messages: return .messages
        case .phone: return .phone
        case .gameCenter: return .gameCenter
        case .weather: return .weather
        case .boardingPass: return .boardingPass
        case .siri: return .siri
        case .noiseMeter: return .noiseMeter
        case .reminders: return .reminders
        case .smartHome: return .smartHome
        case .doorbell: return .doorbell
        case .targetRadar: return .targetRadar
        case .tradeOffer: return .tradeOffer
        case .heartPulse: return .heartPulse
        case .odometer: return .odometer
        case .growth: return .growth
        case .clock: return .clock
        case .timer: return .timer
        case .battery: return .battery
        case .camera: return .camera
        case .calendar: return .calendar
        case .fitness: return .fitness
        case .focus: return .focus
        case .spotlight: return .spotlight
        case .airdrop: return .airdrop
        case .notes: return .notes
        case .dining: return .dining
        case .love: return .love
        case .vinyl: return .vinyl
        case .musicPlayer: return .musicPlayer
        case .fashion: return .fashion
        case .socialFeed: return .socialFeed
        case .arcadeGame: return .arcadeGame
        case .scanner: return .scanner
        case .voiceMemo: return .voiceMemo
        case .translate: return .translate
        case .compass: return .compass
        case .calculator: return .calculator
        case .radio: return .radio
        case .screenTime: return .screenTime
        case .faceID: return .faceID
        case .extended(let data): return data.category
        }
    }
}

struct ContextualNotification: Equatable {
    let appLabel: String
    let title: String
    let subtitle: String
    let symbolName: String
    let accentHex: UInt32
    let emoji: String?
    var category: LiveOSWidgetCategory? = nil
}

struct SiriPopupEvent: Equatable {
    let promptText: String
    let responseHint: String
}

struct DynamicIslandEvent: Equatable {
    let emoji: String?
    let symbolName: String?
    let leadingText: String
    let trailingText: String
    let accentHex: UInt32
}

struct LyricWordEmoji: Equatable {
    let wordIndex: Int
    let emoji: String
}

struct LyricTimedWord: Equatable {
    let text: String
    let lower: String
    let start: TimeInterval
    let end: TimeInterval
}

struct LyricCueEvent: Equatable, Identifiable {
    let id: String
    let lineID: Int
    let triggerTime: TimeInterval
    let triggerWordIndex: Int
    let widget: ContextualWidgetKind
    let notification: ContextualNotification?
    let siriPopup: SiriPopupEvent?
    let islandEvent: DynamicIslandEvent?
    let highlightAccentHex: UInt32?
    let isImportantLine: Bool
}

struct TrackContextTimeline {
    let lineEvents: [Int: LyricContextEvent]
    let cues: [LyricCueEvent]
}

struct LyricContextEvent: Equatable {
    let lineID: Int
    let widget: ContextualWidgetKind
    let notification: ContextualNotification?
    let siriPopup: SiriPopupEvent?
    let islandEvent: DynamicIslandEvent?
    let wordEmojis: [LyricWordEmoji]
    let highlightAccentHex: UInt32?
    let isImportantLine: Bool
    var cues: [LyricCueEvent] = []
    var timedWords: [LyricTimedWord] = []
}

// MARK: - LyricContextEngine (5-Stage Semantic Backend Orchestrator)

enum LyricContextEngine {

    private struct ActiveTimerCarry {
        let totalSeconds: Int
        let startTime: TimeInterval
        let lineIndex: Int
    }

    /// Computes exact per-word start/end timestamps (exact LRC word timestamps when available,
    /// otherwise smooth character-proportional timing — shared 1:1 with LiveOSLyricLineRow).
    static func wordTimings(for line: LyricLine) -> [LyricTimedWord] {
        let rawWords = line.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !rawWords.isEmpty else { return [] }

        if line.hasExactWordTiming && line.words.count == rawWords.count {
            return zip(rawWords, line.words).map { text, w in
                let low = text.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
                return LyricTimedWord(text: text, lower: low, start: w.startTime, end: max(w.startTime + 0.12, w.endTime))
            }
        }

        let lineDur = max(0.8, line.endTime - line.startTime)
        let activeDur = min(lineDur * 0.90, max(1.1, Double(line.text.count) * 0.145))
        let totalChars = max(1, rawWords.reduce(0) { $0 + $1.count })
        var cursor = line.startTime
        return rawWords.map { w in
            let share = activeDur * (Double(max(1, w.count)) / Double(totalChars))
            let low = w.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            let token = LyricTimedWord(text: w, lower: low, start: cursor, end: cursor + max(0.10, share))
            cursor += share
            return token
        }
    }

    /// Backwards-compatible wrapper returning per-line events (each carrying its word-timed `cues`).
    static func analyzeTrack(lines: [LyricLine], track: TrackInfo?) -> [Int: LyricContextEvent] {
        analyzeTrackTimeline(lines: lines, track: track).lineEvents
    }

    /// Runs the full 5-stage semantic pipeline across the entire song:
    /// 1. Linguistic Parsing (Slang normalization, POS/Lemma, Negation scopes, 130+ Idiom Masks)
    /// 2. Song-Level Character & Contact Graph (`TrackCast`, strictly outside quotes)
    /// 3. Hybrid Concept Model + Apple `NLEmbedding` 300-dim Disambiguator + Grammatical Dialogue Engine
    /// 4. Entity-Aware Widget Synthesis (All 115 categories) & Clean Editorial Phrase Distillation
    /// 5. Word-Timed Multi-Cue Timeline Assembly + Tiered Notification Pacing Director
    static func analyzeTrackTimeline(lines: [LyricLine], track: TrackInfo?) -> TrackContextTimeline {
        guard !lines.isEmpty else {
            return TrackContextTimeline(lineEvents: [:], cues: [])
        }

        // Stage 1: Parse all lines once using a single reused NLTagger (~15x faster)
        let sharedTagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        var parsedLines: [ParsedLyricLine?] = []
        parsedLines.reserveCapacity(lines.count)

        for (idx, line) in lines.enumerated() {
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                parsedLines.append(nil)
            } else {
                let prev = idx > 0 ? lines[idx - 1].text : ""
                parsedLines.append(LyricLinguisticParser.parseLine(
                    line: line,
                    lineIndex: idx,
                    prevRawText: prev,
                    track: track,
                    tagger: sharedTagger
                ))
            }
        }

        // Stage 2: Build Song-Level Cast / Character Graph
        let nonNilParsed = parsedLines.compactMap { $0 }
        let cast = TrackCast.build(from: nonNilParsed, track: track)

        // Stage 3–5: Chronological Multi-Cue Evaluation, Threading, Synthesis & Pacing
        var lineEvents: [Int: LyricContextEvent] = [:]
        var allCues: [LyricCueEvent] = []
        var threadState = DialogueThreadState()
        var timerCarry: ActiveTimerCarry? = nil
        var pacing = NotificationPacingState()
        var lastCategory: LiveOSWidgetCategory? = nil
        var consecutiveSameCount = 0

        for (idx, line) in lines.enumerated() {
            guard let parsed = parsedLines[idx] else {
                lineEvents[line.id] = emptyEvent(lineID: line.id)
                continue
            }

            let wordEmojis = LyricWidgetSynthesizer.extractEmojis(for: parsed)
            let fullScope = SemanticQueryScope(fullLine: parsed)

            // Evaluate full line first
            let fullWinner = selectBestCandidate(
                scope: fullScope,
                cast: cast,
                threadState: threadState,
                allowContinuation: true,
                recentCategory: lastCategory,
                consecutiveSameCount: consecutiveSameCount
            )

            // Evaluate sub-clauses when a line has 2+ substantive clauses
            var chosenCues: [SynthesizedCue] = []
            if parsed.clauses.count > 1 {
                var clauseWinners: [(SemanticCandidate, SemanticQueryScope)] = []
                for clause in parsed.clauses {
                    let cScope = SemanticQueryScope(line: parsed, clause: clause)
                    if let winner = selectBestCandidate(
                        scope: cScope,
                        cast: cast,
                        threadState: threadState,
                        allowContinuation: clause.wordOffset == 0,
                        recentCategory: lastCategory,
                        consecutiveSameCount: consecutiveSameCount
                    ) {
                        clauseWinners.append((winner, cScope))
                    }
                }

                // Decide between multi-clause triggers vs unified full-line trigger:
                // - If full line found a high-confidence unified Dialogue/Siri/Google cue spanning across clauses
                //   AND sub-clauses did NOT find >= 2 distinct categories (e.g., `She just text me, like, "Oui, oui"`),
                //   ALWAYS prefer the clean unified full-line cue!
                let distinctClauseCats = Set(clauseWinners.map { $0.0.category })
                let hasDistinctMultiClause = distinctClauseCats.count >= 2

                if hasDistinctMultiClause {
                    // Preserve distinct triggers in chronological order, but if full line caught a spanning quote
                    // and one clause got a weaker duplicate `.messages`, upgrade the `.messages` slot to the full-line match!
                    var usedCategories = Set<LiveOSWidgetCategory>()
                    for (cand, cScope) in clauseWinners {
                        if usedCategories.contains(cand.category) { continue }
                        usedCategories.insert(cand.category)
                        if cand.category == .messages, let fw = fullWinner, fw.category == .messages, fw.confidence >= cand.confidence {
                            chosenCues.append(LyricWidgetSynthesizer.synthesize(candidate: fw, scope: fullScope, cast: cast))
                        } else {
                            chosenCues.append(LyricWidgetSynthesizer.synthesize(candidate: cand, scope: cScope, cast: cast))
                        }
                    }
                } else if let fw = fullWinner {
                    if let firstClause = clauseWinners.first, firstClause.0.confidence > fw.confidence + 0.04 {
                        chosenCues.append(LyricWidgetSynthesizer.synthesize(candidate: firstClause.0, scope: firstClause.1, cast: cast))
                    } else {
                        chosenCues.append(LyricWidgetSynthesizer.synthesize(candidate: fw, scope: fullScope, cast: cast))
                    }
                } else if let firstClause = clauseWinners.first {
                    chosenCues.append(LyricWidgetSynthesizer.synthesize(candidate: firstClause.0, scope: firstClause.1, cast: cast))
                }
            } else if let fw = fullWinner {
                chosenCues.append(LyricWidgetSynthesizer.synthesize(candidate: fw, scope: fullScope, cast: cast))
            }

            // Convert chosen SynthesizedCues into word-timed LyricCueEvents (expanding multi-bubble messages!)
            var lineCues: [LyricCueEvent] = []
            var seenNonMsgCats = Set<LiveOSWidgetCategory>()
            var cueSubIndex = 0
            let timedWords = parsed.timedWords

            for synth in chosenCues {
                let cat = synth.widget.category
                if let c = cat, c != .messages {
                    if seenNonMsgCats.contains(c) { continue }
                    seenNonMsgCats.insert(c)
                }

                // Expand multi-bubble iMessage cues so each bubble pops RIGHT on its spoken word!
                if case .messages(let contact, let newBubbles, let statusTag, let isRead) = synth.widget {
                    var bubbleMinIdx = synth.triggerWordIndex
                    for (bIdx, bubble) in newBubbles.enumerated() {
                        let wIdx = locateBubbleWordIndex(bubbleText: bubble.text, in: timedWords, minIndex: bubbleMinIdx)
                        bubbleMinIdx = min(max(0, timedWords.count - 1), wIdx + 1)
                        let triggerTime = timeForWordIndex(wIdx, in: timedWords, fallback: line.startTime)

                        let continuingThread = (idx - threadState.lastMessageLineIndex <= 5) && !threadState.thread.isEmpty
                        var mergedBubbles: [ChatBubbleItem]
                        if continuingThread {
                            mergedBubbles = threadState.thread.map { existing in
                                ChatBubbleItem(id: existing.id, text: existing.text, direction: existing.direction, staggerDelay: 0.0, isNewOnThisLine: false)
                            }
                            mergedBubbles.append(ChatBubbleItem(
                                id: "msg-\(line.id)-\(cueSubIndex)-\(bIdx)",
                                text: bubble.text,
                                direction: bubble.direction,
                                staggerDelay: 0.0,
                                isNewOnThisLine: true
                            ))
                            if mergedBubbles.count > 5 {
                                mergedBubbles = Array(mergedBubbles.suffix(5))
                            }
                        } else {
                            mergedBubbles = [ChatBubbleItem(
                                id: "msg-\(line.id)-\(cueSubIndex)-\(bIdx)",
                                text: bubble.text,
                                direction: bubble.direction,
                                staggerDelay: 0.0,
                                isNewOnThisLine: true
                            )]
                        }

                        // Keep contact header consistent across a thread, NEVER flipping to the artist's own name!
                        let resolvedContact: String = {
                            if continuingThread && !threadState.contact.isEmpty {
                                let genericPool = Set(TrackCast.femalePool + TrackCast.malePool)
                                let newIsSpecific = !genericPool.contains(contact) && contact != "Messages" && genericPool.contains(threadState.contact)
                                let explicitSwitch = (contact == "Dad" || contact == "Mom ❤️" || contact == "Bro" || contact == "Group Chat" || contact == "Ex 🚩" || contact == "Wifey 💍")
                                return (newIsSpecific || (explicitSwitch && contact != threadState.contact && bubble.direction == .incoming)) ? contact : threadState.contact
                            }
                            return contact
                        }()

                        let lastDir = mergedBubbles.last?.direction ?? .incoming
                        let hadIncoming = mergedBubbles.contains(where: { $0.direction == .incoming })
                        let resolvedRead = isRead || (lastDir == .outgoing && hadIncoming)
                        let resolvedStatus = lastDir == .outgoing ? (resolvedRead ? "Read" : "Delivered") : statusTag

                        threadState.thread = mergedBubbles
                        threadState.contact = resolvedContact
                        threadState.lastMessageLineIndex = idx
                        threadState.lastDialogueLineIndex = idx
                        threadState.lastDialogueDirection = lastDir
                        threadState.hasUnclosedQuote = synth.dialogueMatch?.hasUnclosedQuote ?? false

                        // Rebuild incoming notification with resolvedContact so banner & widget ALWAYS match!
                        let rawNotif: ContextualNotification? = {
                            guard bIdx == 0, let n = synth.notification else { return nil }
                            if n.appLabel == "MESSAGES" {
                                return ContextualNotification(appLabel: "MESSAGES", title: resolvedContact, subtitle: bubble.text, symbolName: n.symbolName, accentHex: n.accentHex, emoji: n.emoji, category: .messages)
                            }
                            if n.appLabel == "PHONE" {
                                return ContextualNotification(appLabel: "PHONE", title: n.title, subtitle: "\(resolvedContact) · 2 missed calls", symbolName: n.symbolName, accentHex: n.accentHex, emoji: n.emoji, category: .phone)
                            }
                            return n
                        }()

                        let pacedNotif = pacing.filter(
                            rawNotif,
                            category: rawNotif?.category ?? .messages,
                            lineIndex: idx,
                            triggerTime: triggerTime,
                            isDistinctNewMessage: (rawNotif?.appLabel == "MESSAGES")
                        )

                        let cue = LyricCueEvent(
                            id: "cue-\(line.id)-\(cueSubIndex)",
                            lineID: line.id,
                            triggerTime: triggerTime,
                            triggerWordIndex: wIdx,
                            widget: .messages(sender: resolvedContact, bubbles: mergedBubbles, statusTag: resolvedStatus, isRead: resolvedRead),
                            notification: pacedNotif,
                            siriPopup: synth.siriPopup,
                            islandEvent: synth.island,
                            highlightAccentHex: synth.accent,
                            isImportantLine: synth.important
                        )
                        lineCues.append(cue)
                        cueSubIndex += 1
                    }
                    continue
                }

                // Non-message trigger: snap triggerTime to exact matched keyword word index!
                let wIdx = max(0, min(max(0, timedWords.count - 1), synth.triggerWordIndex))
                let triggerTime = timeForWordIndex(wIdx, in: timedWords, fallback: line.startTime)

                var resolvedWidget = synth.widget
                if case .timer(let totalSecs, let label, _) = synth.widget {
                    let effectiveStart: TimeInterval
                    if let carry = timerCarry, carry.totalSeconds == totalSecs, idx - carry.lineIndex <= 3 {
                        effectiveStart = carry.startTime
                    } else {
                        effectiveStart = triggerTime
                    }
                    timerCarry = ActiveTimerCarry(totalSeconds: totalSecs, startTime: effectiveStart, lineIndex: idx)
                    resolvedWidget = .timer(totalSeconds: totalSecs, label: label, cueStartTime: effectiveStart)
                }

                let pacedNotif = pacing.filter(
                    synth.notification,
                    category: resolvedWidget.category,
                    lineIndex: idx,
                    triggerTime: triggerTime,
                    isDistinctNewMessage: false
                )

                let cue = LyricCueEvent(
                    id: "cue-\(line.id)-\(cueSubIndex)",
                    lineID: line.id,
                    triggerTime: triggerTime,
                    triggerWordIndex: wIdx,
                    widget: resolvedWidget,
                    notification: pacedNotif,
                    siriPopup: synth.siriPopup,
                    islandEvent: synth.island,
                    highlightAccentHex: synth.accent,
                    isImportantLine: synth.important
                )
                lineCues.append(cue)
                cueSubIndex += 1
            }

            // Sort chronologically and avoid micro-flickers (< 0.30s apart for non-message cues)
            lineCues.sort { a, b in
                if a.triggerTime != b.triggerTime { return a.triggerTime < b.triggerTime }
                return a.triggerWordIndex < b.triggerWordIndex
            }
            var filteredCues: [LyricCueEvent] = []
            for cue in lineCues {
                if let prev = filteredCues.last {
                    let bothMessages = (prev.widget.category == .messages && cue.widget.category == .messages)
                    if !bothMessages && (cue.triggerTime - prev.triggerTime) < 0.30 {
                        continue
                    }
                }
                filteredCues.append(cue)
            }

            // Expire stale chat thread after 5 non-message lines
            if filteredCues.allSatisfy({ $0.widget.category != .messages }) && idx - threadState.lastMessageLineIndex > 5 {
                threadState.thread = []
                threadState.hasUnclosedQuote = false
            }

            allCues.append(contentsOf: filteredCues)

            if let primary = filteredCues.last {
                let first = filteredCues.first ?? primary
                lineEvents[line.id] = LyricContextEvent(
                    lineID: line.id,
                    widget: primary.widget,
                    notification: first.notification ?? primary.notification,
                    siriPopup: first.siriPopup ?? primary.siriPopup,
                    islandEvent: first.islandEvent ?? primary.islandEvent,
                    wordEmojis: wordEmojis,
                    highlightAccentHex: first.highlightAccentHex ?? primary.highlightAccentHex,
                    isImportantLine: filteredCues.contains(where: \.isImportantLine),
                    cues: filteredCues,
                    timedWords: timedWords
                )

                if let cat = primary.widget.category {
                    if cat == lastCategory {
                        consecutiveSameCount += 1
                    } else {
                        lastCategory = cat
                        consecutiveSameCount = 1
                    }
                }
            } else {
                lineEvents[line.id] = LyricContextEvent(
                    lineID: line.id,
                    widget: .ambientAudio,
                    notification: nil,
                    siriPopup: nil,
                    islandEvent: nil,
                    wordEmojis: wordEmojis,
                    highlightAccentHex: nil,
                    isImportantLine: false,
                    cues: [],
                    timedWords: timedWords
                )
                consecutiveSameCount = 0
            }
        }

        allCues.sort { a, b in
            if a.triggerTime != b.triggerTime { return a.triggerTime < b.triggerTime }
            return a.id < b.id
        }

        return TrackContextTimeline(lineEvents: lineEvents, cues: allCues)
    }

    /// Single-line fallback entry point (used for on-the-fly lookups).
    static func analyze(line: LyricLine, allLines: [LyricLine], track: TrackInfo?) -> LyricContextEvent {
        if let idx = allLines.firstIndex(where: { $0.id == line.id }) {
            let start = max(0, idx - 6)
            let window = Array(allLines[start...idx])
            let timeline = analyzeTrackTimeline(lines: window, track: track)
            if let ev = timeline.lineEvents[line.id] {
                return ev
            }
        }
        return analyzeTrackTimeline(lines: [line], track: track).lineEvents[line.id] ?? emptyEvent(lineID: line.id)
    }

    static func formatComma(_ value: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal)
    }

    // MARK: Candidate Selection & Word-Index Alignment

    private static func selectBestCandidate(
        scope: SemanticQueryScope,
        cast: TrackCast,
        threadState: DialogueThreadState,
        allowContinuation: Bool,
        recentCategory: LiveOSWidgetCategory?,
        consecutiveSameCount: Int
    ) -> SemanticCandidate? {
        let candidates = LyricSemanticModel.evaluateCandidates(
            scope: scope,
            cast: cast,
            threadState: threadState,
            allowDialogueContinuation: allowContinuation
        )
        guard !candidates.isEmpty else { return nil }

        return candidates.max { a, b in
            let penA = (a.category == recentCategory && a.category != .messages && a.category != .timer && consecutiveSameCount >= 2) ? 0.05 : 0.0
            let penB = (b.category == recentCategory && b.category != .messages && b.category != .timer && consecutiveSameCount >= 2) ? 0.05 : 0.0
            return (a.confidence - penA) < (b.confidence - penB)
        }
    }

    private static func locateBubbleWordIndex(bubbleText: String, in timedWords: [LyricTimedWord], minIndex: Int) -> Int {
        guard !timedWords.isEmpty else { return 0 }
        let searchStart = max(0, min(timedWords.count - 1, minIndex))
        let bubbleWords = bubbleText
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map { String($0).trimmingCharacters(in: CharacterSet.alphanumerics.inverted) }
            .filter { !$0.isEmpty }

        guard let firstW = bubbleWords.first else { return searchStart }

        if bubbleWords.count >= 2 {
            let secondW = bubbleWords[1]
            for i in searchStart..<(timedWords.count - 1) {
                let a = timedWords[i].lower
                let b = timedWords[i + 1].lower
                if (a == firstW || a.contains(firstW) || firstW.contains(a)) &&
                   (b == secondW || b.contains(secondW) || secondW.contains(b)) {
                    return i
                }
            }
        }

        let anchor = bubbleWords.first(where: { $0.count >= 3 }) ?? firstW
        for i in searchStart..<timedWords.count {
            if timedWords[i].lower == anchor || timedWords[i].lower.contains(anchor) {
                return i
            }
        }
        return searchStart
    }

    private static func timeForWordIndex(_ index: Int, in timedWords: [LyricTimedWord], fallback: TimeInterval) -> TimeInterval {
        guard !timedWords.isEmpty else { return fallback }
        let clamped = max(0, min(timedWords.count - 1, index))
        return timedWords[clamped].start
    }

    private static func emptyEvent(lineID: Int) -> LyricContextEvent {
        LyricContextEvent(lineID: lineID, widget: .ambientAudio, notification: nil, siriPopup: nil, islandEvent: nil, wordEmojis: [], highlightAccentHex: nil, isImportantLine: false)
    }
}

// MARK: - Literal Color Word Resolver (Turns "red", "blue", "gold", etc. into their actual color!)

struct LyricColorWordMatch {
    let hex: UInt32
    let contrastShadowHex: UInt32?
    let contrastShadowOpacity: Double
}

enum LyricColorWordResolver {
    private static let trimSet = CharacterSet.alphanumerics.inverted

    /// Returns a contrast-aware hex color when a lyric word names a literal color
    /// (e.g. "red", "blue", "emerald", "gold", "purple", "pink", "white", "black").
    static func resolve(word: String, isDarkBackground: Bool) -> LyricColorWordMatch? {
        let cleaned = word
            .trimmingCharacters(in: trimSet)
            .lowercased()
            .replacingOccurrences(of: "é", with: "e")
        guard !cleaned.isEmpty else { return nil }

        // Special high-contrast handling for black & white so they stay unmistakable AND readable!
        switch cleaned {
        case "black", "noir", "obsidian", "jetblack":
            if isDarkBackground {
                return LyricColorWordMatch(hex: 0x16161A, contrastShadowHex: 0xFFFFFF, contrastShadowOpacity: 0.72)
            } else {
                return LyricColorWordMatch(hex: 0x050507, contrastShadowHex: nil, contrastShadowOpacity: 0)
            }
        case "white", "ivory", "snow", "pearl":
            if isDarkBackground {
                return LyricColorWordMatch(hex: 0xFFFFFF, contrastShadowHex: 0xFFFFFF, contrastShadowOpacity: 0.55)
            } else {
                return LyricColorWordMatch(hex: 0xFFFFFF, contrastShadowHex: 0x000000, contrastShadowOpacity: 0.52)
            }
        case "yellow", "lemon", "canary", "sunshine":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFFD60A : 0xD99B00, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "gold", "golden":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFFCC00 : 0xC98E00, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "silver", "chrome", "platinum", "metallic":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xD1D5DF : 0x7E8492, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "gray", "grey", "charcoal", "ash":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x98989F : 0x6C6C72, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "red", "reds", "reddish":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFF3B30 : 0xE02424, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "crimson", "scarlet", "ruby", "cherry", "bloodred":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFF2D55 : 0xC81E3E, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "maroon", "burgundy", "wine":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xC93855 : 0x8C1D35, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "blue", "blues", "bluish":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x0A84FF : 0x0066EE, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "navy", "cobalt", "sapphire", "royal":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x3B82F6 : 0x1D4ED8, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "cyan", "aqua", "turquoise", "teal", "babyblue", "skyblue":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x32D4DE : 0x0099A8, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "green", "greens", "greenish":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x30D158 : 0x109B4B, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "emerald", "jade", "lime", "neon":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x34E86A : 0x0D9648, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "mint":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x66E6B8 : 0x17A57A, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "purple", "purp", "violet", "amethyst":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xBF5AF2 : 0x8F2DE0, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "indigo":
            return LyricColorWordMatch(hex: isDarkBackground ? 0x6E6CFF : 0x4F46E5, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "lavender", "lilac":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xC8A2FF : 0x8B5CF6, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "pink", "hotpink", "rose", "blush":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFF4D94 : 0xE62E7B, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "magenta", "fuchsia":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFF3BD4 : 0xD11AB0, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "orange", "tangerine":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFF9F0A : 0xE86C00, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "amber", "copper", "bronze":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xF59E0B : 0xB45309, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "coral", "peach", "salmon":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xFF7A6B : 0xE55343, contrastShadowHex: nil, contrastShadowOpacity: 0)
        case "brown", "chocolate", "espresso", "tan", "beige":
            return LyricColorWordMatch(hex: isDarkBackground ? 0xC48B5A : 0x8B5A2B, contrastShadowHex: nil, contrastShadowOpacity: 0)
        default:
            return nil
        }
    }
}
