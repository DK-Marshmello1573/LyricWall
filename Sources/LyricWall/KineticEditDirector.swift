import Foundation

// MARK: - Kinetic Edit Scene Types (Apple-Commercial / @hookframe.wav Motion Grammar)

enum KineticSceneKind: Equatable {
    /// Album artwork left + 3D metallic 5-bar waveform + Track Title + Artist right (Intro / Instrumental)
    case titleIntro
    /// Huge bold Helvetica/SF Pro words punching in word-by-word with a vibrant accent word
    case kineticWordPop(accentWordIndex: Int, accentHex: UInt32, stacked: Bool, trailingEmoji: String?)
    /// Massive character-by-character typing with iconic iOS blue `|` cursor (Light or Dark studio cut)
    case typewriterCursor(darkCanvas: Bool, glitchStutter: Bool)
    /// Floating studio-white iPhone Call Pill with dynamic caller, live words inside, red/green buttons & pulsing rings
    case iphoneCallPill(caller: String, direction: PhoneCallDirection, subtitle: String)
    /// Full-screen iOS Messages UI with stacked bubbles, typing dots, and popping ❤️ Tapback reaction
    case imessageFullScreen(contact: String, bubbles: [ChatBubbleItem], showTapback: Bool)
    /// Giant floating Apple blue/green iMessage bubble on clean studio white (for punchy short phrases)
    case floatingChatBubble(isOutgoing: Bool)
    /// Flipping Apple Calendar date tile (`MON 14` -> `TUE 15`) paired with giant kinetic word & ghost previous line
    case calendarFlip(fromWeekday: String, fromDay: String, toWeekday: String, toDay: String, ghostLine: String?)
    /// Stacked bold typography (`fell in` / `love ❤️` -> cracks into `💔` mid-line!)
    case heartBreakPop(isHeartbreak: Bool)
    /// Flanking 3D white studio speakers + black Dynamic Island pill, OR close-up bass-thumping woofer cone
    case studioSpeakers(closeUp: Bool, showHangup: Bool)
    /// Instant cut to charcoal-black Apple Music split view (album art + scrubber left, synced lyrics right)
    case darkMusicPlayerSplit(runGroupID: Int)
    /// Full-bleed framed album artwork pumping subtly to bass with huge crisp white words overlaid
    case artworkFullBleedOverlay
    /// Giant stacked kinetic typography on left + oversized crisp Apple-ad contextual hero prop on right
    case contextualHeroSplit(
        category: LiveOSWidgetCategory,
        widget: ContextualWidgetKind,
        heroEmoji: String,
        heroSymbol: String,
        accentHex: UInt32,
        badge: String,
        headline: String,
        detail: String
    )

    var prefersDarkCanvas: Bool {
        switch self {
        case .darkMusicPlayerSplit:
            return true
        case .typewriterCursor(let dark, _):
            return dark
        case .artworkFullBleedOverlay:
            return true
        default:
            return false
        }
    }

    var sceneGroupKey: String {
        switch self {
        case .titleIntro: return "titleIntro"
        case .kineticWordPop: return "wordPop"
        case .typewriterCursor(let dark, _): return dark ? "typeDark" : "typeLight"
        case .iphoneCallPill: return "callPill"
        case .imessageFullScreen: return "imessageFull"
        case .floatingChatBubble: return "floatBubble"
        case .calendarFlip: return "calendarFlip"
        case .heartBreakPop: return "heartPop"
        case .studioSpeakers(let close, _): return close ? "speakerClose" : "speakerWide"
        case .darkMusicPlayerSplit(let gid): return "darkPlayer-\(gid)"
        case .artworkFullBleedOverlay: return "artOverlay"
        case .contextualHeroSplit(let cat, _, _, _, _, _, _, _): return "hero-\(cat.rawValue)"
        }
    }
}

struct KineticScenePlan: Equatable {
    let lineID: Int
    let lineIndex: Int
    let scene: KineticSceneKind
    let timedWords: [LyricTimedWord]
    let accentHex: UInt32
    let wordEmojis: [LyricWordEmoji]
}

struct KineticEditStoryboard {
    let linePlans: [Int: KineticScenePlan]
    let contextTimeline: TrackContextTimeline
}

// MARK: - Kinetic Edit Choreography Director

enum KineticEditDirector {

    // Iconic Apple Editorial Palette (exact tones from the reference edits!)
    static let appleGreen: UInt32 = 0x109B54
    static let appleRed: UInt32 = 0xE53935
    static let appleBlue: UInt32 = 0x007AFF
    static let appleOrange: UInt32 = 0xFF9500
    static let applePurple: UInt32 = 0xAF52DE

    private static let timeFlipWords: Set<String> = [
        "tomorrow", "yesterday", "tonight", "today", "monday", "tuesday", "wednesday",
        "thursday", "friday", "saturday", "sunday", "weekend", "morning", "midnight",
        "birthday", "halloween", "christmas", "valentine", "october", "december", "summer"
    ]

    private static let negativeAccentWords: Set<String> = [
        "never", "no", "not", "cant", "can't", "dont", "don't", "wont", "won't",
        "love", "hate", "dead", "die", "cry", "tears", "pain", "hurt", "broken",
        "heart", "heartbreak", "red", "fire", "hell", "demons", "devil", "fast", "stop", "bad"
    ]

    private static let positiveAccentWords: Set<String> = [
        "you", "up", "call", "money", "cash", "rich", "bands", "racks", "green", "dream",
        "dreams", "win", "winner", "goat", "best", "top", "good", "real", "alive", "fly", "shine"
    ]

    private static let coolAccentWords: Set<String> = [
        "kid", "ice", "cold", "blue", "sky", "moon", "stars", "ocean", "wave", "night",
        "speed", "whip", "coupe", "jet", "flight", "paris", "miami", "diamonds", "froze"
    ]

    /// Pre-choreographs an entire song off the main thread into a smooth, beat-paced Apple-commercial edit!
    static func buildStoryboard(
        lines: [LyricLine],
        track: TrackInfo?,
        allowContextualScenes: Bool
    ) -> KineticEditStoryboard {
        let timeline = LyricContextEngine.analyzeTrackTimeline(lines: lines, track: track)
        guard !lines.isEmpty else {
            return KineticEditStoryboard(linePlans: [:], contextTimeline: timeline)
        }

        var plans: [Int: KineticScenePlan] = [:]
        let seed = abs(((track?.artist ?? "") + "|" + (track?.title ?? "")).unicodeScalars.reduce(5381) { (($0 << 5) &+ $0) &+ Int($1.value) })

        var darkPlayerRemaining = 0
        var darkPlayerRunGroup = 0
        var linesSinceDarkCut = 0
        var linesSinceSpecialCut = 0
        var rhythmicCycle = seed % 5

        let cal = Calendar.current
        let today = Date()
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let wdFmt = DateFormatter(); wdFmt.dateFormat = "EEE"
        let dayFmt = DateFormatter(); dayFmt.dateFormat = "d"
        let todayWD = wdFmt.string(from: today).uppercased()
        let todayDay = dayFmt.string(from: today)
        let tomWD = wdFmt.string(from: tomorrow).uppercased()
        let tomDay = dayFmt.string(from: tomorrow)

        for (idx, line) in lines.enumerated() {
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let event = timeline.lineEvents[line.id]
            let timedWords = (event?.timedWords.isEmpty == false) ? event!.timedWords : LyricContextEngine.wordTimings(for: line)
            let emojis = event?.wordEmojis ?? []
            let lower = text.lowercased()
            let wordCount = timedWords.count

            guard !text.isEmpty else {
                plans[line.id] = KineticScenePlan(
                    lineID: line.id,
                    lineIndex: idx,
                    scene: .studioSpeakers(closeUp: false, showHangup: false),
                    timedWords: timedWords,
                    accentHex: appleGreen,
                    wordEmojis: []
                )
                continue
            }

            // Detect hyphenated rapid stutter ("Ca-ca-ca-can't", "Mov-mov-movin'")
            let hasStutter = lower.contains("-") && timedWords.contains(where: { $0.text.filter({ $0 == "-" }).count >= 2 })

            // Check if a strong contextual widget fired on this line
            let widget = allowContextualScenes ? (event?.widget ?? .ambientAudio) : .ambientAudio
            let prevText = idx > 0 ? lines[idx - 1].text.trimmingCharacters(in: .whitespacesAndNewlines) : nil

            // Decide scene choreography!
            let chosenScene: KineticSceneKind
            let chosenAccent: UInt32

            // 1. Hold an active 2-3 line Dark Apple Music Split Run UNLESS a signature hero cue interrupts!
            let isUrgentOverride: Bool = {
                switch widget {
                case .phone, .messages, .love, .calendar, .siri, .timer:
                    return true
                default:
                    return false
                }
            }()

            if darkPlayerRemaining > 0 && !isUrgentOverride {
                darkPlayerRemaining -= 1
                linesSinceDarkCut = 0
                chosenScene = .darkMusicPlayerSplit(runGroupID: darkPlayerRunGroup)
                chosenAccent = appleBlue
            } else if allowContextualScenes, let contextual = mapContextualScene(
                widget: widget,
                lineText: text,
                lower: lower,
                timedWords: timedWords,
                prevText: prevText,
                todayWD: todayWD,
                todayDay: todayDay,
                tomWD: tomWD,
                tomDay: tomDay,
                idx: idx
            ) {
                chosenScene = contextual.scene
                chosenAccent = contextual.accent
                darkPlayerRemaining = 0
                linesSinceSpecialCut = 0
                linesSinceDarkCut += 1
            } else if allowContextualScenes && timedWords.contains(where: { timeFlipWords.contains($0.lower) }) && (lower.contains("tomorrow") || lower.contains("yesterday") || linesSinceSpecialCut >= 2) {
                // Calendar flip even on casual "tomorrow" / "yesterday" / "tonight" lines (just like Video 1 00:06!)
                let isYesterday = lower.contains("yesterday")
                let yest = cal.date(byAdding: .day, value: -1, to: today) ?? today
                let fWD = isYesterday ? todayWD : todayWD
                let fD = isYesterday ? todayDay : todayDay
                let tWD = isYesterday ? wdFmt.string(from: yest).uppercased() : tomWD
                let tD = isYesterday ? dayFmt.string(from: yest) : tomDay
                chosenScene = .calendarFlip(fromWeekday: fWD, fromDay: fD, toWeekday: tWD, toDay: tD, ghostLine: prevText)
                chosenAccent = appleGreen
                linesSinceSpecialCut = 0
                linesSinceDarkCut += 1
            } else if hasStutter {
                // Rapid stutter -> iconic Video 2 Typewriter Cursor with kinetic stutter punch!
                let useDark = (linesSinceDarkCut >= 4)
                chosenScene = .typewriterCursor(darkCanvas: useDark, glitchStutter: true)
                chosenAccent = appleBlue
                if useDark { linesSinceDarkCut = 0 } else { linesSinceDarkCut += 1 }
                linesSinceSpecialCut += 1
            } else if linesSinceDarkCut >= 6 && idx + 2 < lines.count {
                // Start a sleek 3-line Dark Apple Music Player Split run (Video 2 00:06–00:08!)
                darkPlayerRunGroup += 1
                darkPlayerRemaining = 2 // this line + next 2 lines = 3-line smooth run!
                linesSinceDarkCut = 0
                linesSinceSpecialCut += 1
                chosenScene = .darkMusicPlayerSplit(runGroupID: darkPlayerRunGroup)
                chosenAccent = appleBlue
            } else {
                // Rhythmic Editorial Cut Rotation (Light Kinetic Word-Pop, Typewriter Caret, Full-Bleed Artwork Overlay, Floating Blue Bubble!)
                rhythmicCycle = (rhythmicCycle + 1) % 6
                linesSinceDarkCut += 1
                linesSinceSpecialCut += 1

                switch rhythmicCycle {
                case 0, 3:
                    let pick = pickPowerWord(in: timedWords)
                    let stacked = wordCount >= 3 && wordCount <= 6 && (idx % 2 == 1)
                    chosenScene = .kineticWordPop(
                        accentWordIndex: pick.index,
                        accentHex: pick.accent,
                        stacked: stacked,
                        trailingEmoji: emojis.first?.emoji
                    )
                    chosenAccent = pick.accent

                case 1:
                    // Typewriter Blue Cursor (alternates light vs crisp dark beat-cut!)
                    let darkCut = (linesSinceDarkCut >= 4)
                    if darkCut { linesSinceDarkCut = 0 }
                    chosenScene = .typewriterCursor(darkCanvas: darkCut, glitchStutter: false)
                    chosenAccent = appleBlue

                case 2:
                    // Short punchy line -> Floating Apple Blue iMessage Bubble (Video 2 00:05!)
                    if wordCount <= 5 {
                        chosenScene = .floatingChatBubble(isOutgoing: true)
                        chosenAccent = appleBlue
                    } else {
                        let pick = pickPowerWord(in: timedWords)
                        chosenScene = .kineticWordPop(accentWordIndex: pick.index, accentHex: pick.accent, stacked: true, trailingEmoji: emojis.first?.emoji)
                        chosenAccent = pick.accent
                    }

                case 4:
                    // Full-Bleed Artwork Overlay Cut with massive white words (Video 2 00:04!)
                    chosenScene = .artworkFullBleedOverlay
                    chosenAccent = appleBlue
                    linesSinceDarkCut = 0

                default:
                    // Clean stacked Kinetic Word-Pop
                    let pick = pickPowerWord(in: timedWords)
                    chosenScene = .kineticWordPop(
                        accentWordIndex: pick.index,
                        accentHex: pick.accent,
                        stacked: wordCount >= 4,
                        trailingEmoji: emojis.first?.emoji
                    )
                    chosenAccent = pick.accent
                }
            }

            plans[line.id] = KineticScenePlan(
                lineID: line.id,
                lineIndex: idx,
                scene: chosenScene,
                timedWords: timedWords,
                accentHex: chosenAccent,
                wordEmojis: emojis
            )
        }

        return KineticEditStoryboard(linePlans: plans, contextTimeline: timeline)
    }

    // MARK: Contextual Widget -> Signature Apple-Ad Motion Scene Mapper

    private static func mapContextualScene(
        widget: ContextualWidgetKind,
        lineText: String,
        lower: String,
        timedWords: [LyricTimedWord],
        prevText: String?,
        todayWD: String,
        todayDay: String,
        tomWD: String,
        tomDay: String,
        idx: Int
    ) -> (scene: KineticSceneKind, accent: UInt32)? {
        switch widget {
        case .ambientAudio:
            return nil

        case .phone(let contact, let subtitle, let direction):
            let accent: UInt32 = direction == .missed ? appleRed : (direction == .outgoing ? appleBlue : appleGreen)
            return (.iphoneCallPill(caller: contact, direction: direction, subtitle: subtitle), accent)

        case .messages(let sender, let bubbles, _, _):
            let showTapback = bubbles.count >= 2 || bubbles.last?.direction == .outgoing
            return (.imessageFullScreen(contact: sender, bubbles: bubbles, showTapback: showTapback), appleGreen)

        case .love(_, _, _, let isHeartbreak):
            return (.heartBreakPop(isHeartbreak: isHeartbreak), appleRed)

        case .calendar(_, _, _, _):
            return (.calendarFlip(fromWeekday: todayWD, fromDay: todayDay, toWeekday: tomWD, toDay: tomDay, ghostLine: prevText), appleRed)

        case .noiseMeter:
            return (.studioSpeakers(closeUp: idx % 2 == 1, showHangup: false), appleGreen)

        case .siri(let query, let reply):
            return (.contextualHeroSplit(category: .siri, widget: widget, heroEmoji: "✨", heroSymbol: "waveform.circle.fill", accentHex: applePurple, badge: "SIRI", headline: query, detail: reply), applePurple)

        case .spotlight(let query, let hint, let isGoogle):
            return (.contextualHeroSplit(category: .spotlight, widget: widget, heroEmoji: "🔍", heroSymbol: "magnifyingglass", accentHex: appleBlue, badge: isGoogle ? "GOOGLE" : "SEARCH", headline: query, detail: hint), appleBlue)

        case .timer(let totalSecs, let label, _):
            let mins = totalSecs / 60
            let secs = totalSecs % 60
            let fmt = String(format: "%02d:%02d", mins, secs)
            return (.contextualHeroSplit(category: .timer, widget: widget, heroEmoji: "⏱️", heroSymbol: "timer", accentHex: appleOrange, badge: "TIMER", headline: fmt, detail: label), appleOrange)

        case .wallet(_, let bal, let merchant, let amount):
            return (.contextualHeroSplit(category: .wallet, widget: widget, heroEmoji: "💳", heroSymbol: "creditcard.fill", accentHex: appleGreen, badge: "APPLE PAY", headline: amount, detail: "\(merchant) · \(bal)"), appleGreen)

        case .maps(let dest, let sub, let tag, _):
            return (.contextualHeroSplit(category: .maps, widget: widget, heroEmoji: "📍", heroSymbol: "map.fill", accentHex: appleGreen, badge: tag.uppercased(), headline: dest, detail: sub), appleGreen)

        case .boardingPass(let orig, let dest, let flight, let gate, _):
            return (.contextualHeroSplit(category: .boardingPass, widget: widget, heroEmoji: "✈️", heroSymbol: "airplane.departure", accentHex: appleBlue, badge: flight, headline: "\(orig) → \(dest)", detail: "Gate \(gate) · Boarding"), appleBlue)

        case .gameCenter(let title, let badge, let rank, _):
            return (.contextualHeroSplit(category: .gameCenter, widget: widget, heroEmoji: "🏆", heroSymbol: "trophy.fill", accentHex: appleOrange, badge: badge.uppercased(), headline: title, detail: rank), appleOrange)

        case .weather(let cond, let temp, let detail, let sym, _, _):
            return (.contextualHeroSplit(category: .weather, widget: widget, heroEmoji: "🌤️", heroSymbol: sym, accentHex: appleBlue, badge: cond.uppercased(), headline: temp, detail: detail), appleBlue)

        case .musicPlayer(let title, let artist, let badge):
            return (.contextualHeroSplit(category: .musicPlayer, widget: widget, heroEmoji: "🎵", heroSymbol: "music.note", accentHex: appleRed, badge: badge, headline: title, detail: artist), appleRed)

        case .stocks(let ticker, let sub, let delta, let pos):
            let hex: UInt32 = pos ? appleGreen : appleRed
            return (.contextualHeroSplit(category: .stocks, widget: widget, heroEmoji: pos ? "📈" : "📉", heroSymbol: pos ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis", accentHex: hex, badge: ticker, headline: delta, detail: sub), hex)

        case .fashion(let item, let sub, let emoji):
            return (.contextualHeroSplit(category: .fashion, widget: widget, heroEmoji: emoji, heroSymbol: "tshirt.fill", accentHex: appleOrange, badge: "STYLE", headline: item, detail: sub), appleOrange)

        case .dining(let title, let sub, let emoji):
            return (.contextualHeroSplit(category: .dining, widget: widget, heroEmoji: emoji, heroSymbol: "fork.knife", accentHex: appleOrange, badge: "TABLE", headline: title, detail: sub), appleOrange)

        case .odometer(let title, let miles, let tag):
            return (.contextualHeroSplit(category: .odometer, widget: widget, heroEmoji: "🏎️", heroSymbol: "car.fill", accentHex: appleBlue, badge: tag.uppercased(), headline: title, detail: "\(miles / 1000)k miles"), appleBlue)

        case .extended(let data):
            return (.contextualHeroSplit(category: data.category, widget: widget, heroEmoji: data.emoji, heroSymbol: data.symbolName, accentHex: data.accentHex, badge: data.badge, headline: data.headline, detail: data.metricValue), data.accentHex)

        default:
            if let cat = widget.category {
                return (.contextualHeroSplit(category: cat, widget: widget, heroEmoji: "✨", heroSymbol: cat.symbolName, accentHex: appleBlue, badge: cat.label.uppercased(), headline: cat.label, detail: "Live"), appleBlue)
            }
            return nil
        }
    }

    // MARK: Power-Word Highlighter for Kinetic Word-Pop

    private static func pickPowerWord(in words: [LyricTimedWord]) -> (index: Int, accent: UInt32) {
        guard !words.isEmpty else { return (0, appleGreen) }

        for (i, w) in words.enumerated() {
            if negativeAccentWords.contains(w.lower) { return (i, appleRed) }
        }
        for (i, w) in words.enumerated() {
            if positiveAccentWords.contains(w.lower) { return (i, appleGreen) }
        }
        for (i, w) in words.enumerated() {
            if coolAccentWords.contains(w.lower) { return (i, appleBlue) }
        }

        // Default: highlight the most expressive / longest content word (or second-to-last / last punch word!)
        var bestIdx = max(0, words.count - 1)
        var bestLen = 0
        for (i, w) in words.enumerated() {
            if w.lower.count > bestLen && !LyricLinguisticParser.stopWords.contains(w.lower) {
                bestLen = w.lower.count
                bestIdx = i
            }
        }
        let palette: [UInt32] = [appleGreen, appleBlue, appleRed]
        return (bestIdx, palette[bestIdx % palette.count])
    }
}
