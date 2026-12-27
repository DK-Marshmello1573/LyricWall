import Foundation

// MARK: - Editorial Key Phrase Distiller v2 (Zero Dangling Prepositions/Conjunctions!)

enum KeyPhraseDistiller {
    private static let leadingFillers: Set<String> = [
        "and", "but", "so", "or", "yeah", "yea", "yuh", "uh", "uhh", "oh", "ooh", "ayy", "aye", "hey",
        "well", "like", "just", "really", "then", "now", "cause", "cuz", "because", "that", "if", "when",
        "to", "for", "of", "in", "on", "at", "with", "from", "as",
        "i", "i'm", "im", "i've", "ive", "i'd", "id", "i'll", "ill", "imma", "ima", "i'ma", "finna",
        "we", "we're", "you", "you're", "they", "they're", "he", "she", "it", "it's", "its",
        "don't", "dont", "can't", "cant", "won't", "wont", "ain't", "aint", "got", "gotta",
        "wanna", "tryna", "gonna", "gon", "said", "say", "know", "think", "feel", "told", "tell",
        "girl", "boy", "wait", "what", "look", "listen", "all", "bring"
    ]

    private static let trailingDangling: Set<String> = [
        "yeah", "yea", "yuh", "uh", "uhh", "huh", "ayy", "aye", "oh", "ooh", "bro", "man", "like",
        "though", "tho", "to", "for", "of", "in", "on", "at", "with", "from", "the", "a", "an",
        "and", "or", "but", "if", "that", "which", "who", "when", "where", "while", "how",
        "my", "your", "her", "his", "their", "our", "its", "this", "these", "those", "is", "are", "was", "be", "all",
        "will", "would", "can", "could", "should", "might", "must", "may", "do", "does", "did",
        "has", "have", "had", "got", "not", "don't", "won't", "can't", "than"
    ]

    static func distill(scope: SemanticQueryScope, around anchors: [String], maxWords: Int = 3, fallback: String) -> String {
        if let q = scope.quotedSpans.first, !q.text.isEmpty, q.text.split(separator: " ").count <= maxWords + 1 {
            let qLow = q.text.lowercased()
            if anchors.isEmpty || anchors.contains(where: { qLow.contains($0) }) {
                return beautify(q.text)
            }
        }

        let subClauses = scope.cleanText
            .components(separatedBy: CharacterSet(charactersIn: ",;—–•!?"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        for clause in subClauses {
            let cLow = clause.lowercased()
            if let anchor = anchors.first(where: { cLow.contains($0) }) {
                let d = distillClause(clause, around: anchor, maxWords: maxWords)
                if !d.isEmpty && d.split(separator: " ").count >= 1 {
                    return d
                }
            }
        }

        let d = distillClause(scope.cleanText, around: anchors.first, maxWords: maxWords)
        return d.isEmpty ? fallback : d
    }

    static func distillClause(_ clause: String, around anchor: String?, maxWords: Int = 3) -> String {
        var words = clause
            .split(whereSeparator: { $0.isWhitespace })
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’.,;:")) }
            .filter { !$0.isEmpty }

        guard !words.isEmpty else { return "" }
        let anchorLow = anchor?.lowercased()

        // Strip leading fillers
        while words.count > 1 {
            let low = words[0].lowercased()
            if let a = anchorLow, low.contains(a) { break }
            if leadingFillers.contains(low) {
                words.removeFirst()
            } else {
                break
            }
        }

        // Strip trailing dangling connectors/prepositions/articles
        while words.count > 1 {
            let low = words[words.count - 1].lowercased()
            if let a = anchorLow, low.contains(a), !trailingDangling.contains(low) { break }
            if trailingDangling.contains(low) {
                words.removeLast()
            } else {
                break
            }
        }

        // Center tight window around anchor if longer than maxWords
        if words.count > maxWords {
            if let a = anchorLow,
               let hitIdx = words.firstIndex(where: { $0.lowercased().contains(a) || a.contains($0.lowercased()) }) {
                let start = max(0, min(hitIdx - 1, words.count - maxWords))
                let end = min(words.count, start + maxWords)
                words = Array(words[start..<end])
            } else {
                words = Array(words.prefix(maxWords))
            }
        }

        // Final cleanup pass on both edges so we NEVER end with "that" / "if" / "of" / "the" or start with "to" / "and"
        while words.count > 1 && leadingFillers.contains(words[0].lowercased()) {
            if let a = anchorLow, words[0].lowercased().contains(a) { break }
            words.removeFirst()
        }
        while words.count > 1 && trailingDangling.contains(words[words.count - 1].lowercased()) {
            words.removeLast()
        }

        let joined = words.joined(separator: " ")
        return beautify(joined)
    }

    static func beautify(_ text: String, maxChars: Int = 26) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let capped: String
        if trimmed.count > maxChars {
            let prefix = String(trimmed.prefix(maxChars - 1))
            if let sp = prefix.lastIndex(of: " "),
               sp > (prefix.index(prefix.startIndex, offsetBy: 8, limitedBy: prefix.endIndex) ?? prefix.startIndex) {
                capped = String(prefix[..<sp]).trimmingCharacters(in: .whitespaces) + "…"
            } else {
                capped = prefix.trimmingCharacters(in: .whitespaces) + "…"
            }
        } else {
            capped = trimmed
        }
        return capped.prefix(1).uppercased() + capped.dropFirst()
    }
}

// MARK: - Synthesized Cue Payload

struct SynthesizedCue {
    let confidence: Double
    let triggerWordIndex: Int
    let widget: ContextualWidgetKind
    let notification: ContextualNotification?
    let siriPopup: SiriPopupEvent?
    let island: DynamicIslandEvent?
    let accent: UInt32?
    let important: Bool
    let dialogueMatch: DialogueMatch?
}

// MARK: - Stage 4 & 5: Entity-Aware Widget Synthesizer & Tiered Notification Director

enum LyricWidgetSynthesizer {

    // MARK: Master Synthesis Switch (All 115 Categories)

    static func synthesize(candidate: SemanticCandidate, scope: SemanticQueryScope, cast: TrackCast) -> SynthesizedCue {
        let line = scope.line
        let artist = line.artist
        let title = line.trackTitle
        let lineID = line.line.id
        let trig = candidate.triggerWordIndex
        let conf = candidate.confidence

        switch candidate.category {

        // =====================================================================
        // BESPOKE CORE WIDGETS (43)
        // =====================================================================

        case .siri:
            let d = candidate.siriDetail ?? SiriCandidateDetail(query: "Who is \(artist)?", reply: "\(artist) · Artist")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .siri(query: d.query, reply: d.reply),
                notification: nil,
                siriPopup: SiriPopupEvent(promptText: d.query, responseHint: d.reply),
                island: DynamicIslandEvent(emoji: "✨", symbolName: nil, leadingText: "Siri", trailingText: "listening", accentHex: 0xBF5AF2),
                accent: 0xC678FF, important: true, dialogueMatch: nil
            )

        case .timer:
            let d = candidate.timerDetail ?? TimerCandidateDetail(totalSeconds: 60, label: "Countdown", formatted: "01:00")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .timer(totalSeconds: d.totalSeconds, label: d.label, cueStartTime: line.line.startTime),
                notification: ContextualNotification(appLabel: "TIMER", title: "\(d.formatted) Timer", subtitle: d.label, symbolName: "timer", accentHex: 0xFF9F0A, emoji: "⏱️", category: .timer),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: "⏱️", symbolName: nil, leadingText: d.formatted, trailingText: d.label, accentHex: 0xFF9F0A),
                accent: 0xFF9F0A, important: true, dialogueMatch: nil
            )

        case .messages:
            let dm = candidate.dialogueMatch ?? DialogueMatch(bubbles: ["New message"], direction: .incoming, contact: "Messages", isCallComplaint: false, isReadHint: false, hasUnclosedQuote: false, confidence: conf, triggerWordIndex: trig)
            let bubbles = dm.bubbles.enumerated().map { idx, text in
                ChatBubbleItem(id: "msg-\(lineID)-\(idx)", text: text, direction: dm.direction, staggerDelay: idx == 0 ? 0.0 : 0.45, isNewOnThisLine: true)
            }
            let statusTag = dm.direction == .outgoing ? (dm.isReadHint ? "Read" : "Delivered") : "now"
            let notif: ContextualNotification?
            let island: DynamicIslandEvent
            let accent: UInt32
            if dm.isCallComplaint {
                notif = ContextualNotification(appLabel: "PHONE", title: "Missed Call", subtitle: "\(dm.contact) · 2 missed calls", symbolName: "phone.arrow.down.left.fill", accentHex: 0xFF453A, emoji: "📵", category: .phone)
                island = DynamicIslandEvent(emoji: "📵", symbolName: nil, leadingText: "Missed Call", trailingText: "text sent", accentHex: 0xFF453A)
                accent = 0x0A84FF
            } else if dm.direction == .incoming {
                notif = ContextualNotification(appLabel: "MESSAGES", title: dm.contact, subtitle: dm.bubbles.first ?? "New message", symbolName: "message.fill", accentHex: 0x34C759, emoji: "💬", category: .messages)
                island = DynamicIslandEvent(emoji: "💬", symbolName: nil, leadingText: dm.contact, trailingText: dm.bubbles.count > 1 ? "\(dm.bubbles.count) texts" : "new text", accentHex: 0x34C759)
                accent = 0x4CD964
            } else {
                notif = nil
                island = DynamicIslandEvent(emoji: "💬", symbolName: nil, leadingText: dm.contact, trailingText: "sent", accentHex: 0x0A84FF)
                accent = 0x0A84FF
            }
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .messages(sender: dm.contact, bubbles: bubbles, statusTag: statusTag, isRead: dm.isReadHint),
                notification: notif, siriPopup: nil, island: island, accent: accent,
                important: dm.isCallComplaint || dm.direction == .incoming,
                dialogueMatch: dm
            )

        case .phone:
            let d = candidate.phoneDetail ?? PhoneCandidateDetail(direction: .incoming, contact: artist, subtitle: "Incoming call")
            let accent: UInt32 = d.direction == .missed ? 0xFF453A : (d.direction == .outgoing ? 0x0A84FF : 0x30D158)
            let notif: ContextualNotification? = {
                switch d.direction {
                case .incoming:
                    return ContextualNotification(appLabel: "PHONE", title: "Incoming Call", subtitle: "\(d.contact) · \(d.subtitle)", symbolName: "phone.fill", accentHex: 0x30D158, emoji: "📞", category: .phone)
                case .missed:
                    return ContextualNotification(appLabel: "PHONE", title: "Missed Call", subtitle: d.contact, symbolName: "phone.arrow.down.left.fill", accentHex: 0xFF453A, emoji: "📵", category: .phone)
                case .outgoing:
                    return nil
                }
            }()
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .phone(contact: d.contact, subtitle: d.subtitle, direction: d.direction),
                notification: notif, siriPopup: nil,
                island: DynamicIslandEvent(emoji: d.direction == .missed ? "📵" : "📞", symbolName: nil, leadingText: d.contact, trailingText: d.direction == .outgoing ? "calling…" : (d.direction == .missed ? "missed" : "ringing"), accentHex: accent),
                accent: accent, important: d.direction != .outgoing, dialogueMatch: nil
            )

        case .maps:
            let isSurrounded = scope.matchAnyWord(["surrounded", "cornered"]) != nil
            let isRelocate = scope.matchWord("relocate") != nil
            let carriedMansion = isRelocate && (scope.lowerSet.contains("mansion") || line.prevCleanLower.contains("mansion"))
            let carriedMama = isRelocate && (scope.canonicalSet.contains("mom") || line.prevCleanLower.contains("mama"))
            let dest: String = {
                if isSurrounded { return scope.matchAnyWord(["obvious", "evident"]) != nil ? "Obvious. Evident." : "Target Area" }
                if carriedMansion { return "Mansion" }
                if let road = extractRoadOrPlace(from: scope) { return road }
                if let city = extractCityName(from: scope) { return city }
                return scope.lowerSet.contains("hotel") ? "My hotel" : "On the way"
            }()
            let sub = isSurrounded ? "Every exit · live pin" : (isRelocate ? (carriedMama ? "Old place → \(dest) · Mama" : "Old place → \(dest)") : "2 min away · 0.4 mi")
            let mode: MapsMode = isSurrounded ? .surrounded : .pullUp
            let tag = isSurrounded ? "surrounded" : (isRelocate ? "relocated" : "arriving")
            let accent: UInt32 = isSurrounded ? 0xFF453A : 0x34C759
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .maps(destination: dest, subtitle: sub, statusTag: tag, mode: mode),
                notification: ContextualNotification(appLabel: "MAPS", title: isSurrounded ? "Area locked" : "Arriving · \(dest)", subtitle: sub, symbolName: "map.fill", accentHex: accent, emoji: "📍", category: .maps),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: "📍", symbolName: nil, leadingText: isSurrounded ? "Area" : (isRelocate ? "Moving" : "Maps"), trailingText: isSurrounded ? "locked" : dest, accentHex: accent),
                accent: accent, important: true, dialogueMatch: nil
            )

        case .wallet:
            let m = extractWalletDetails(scope: scope)
            // Tier 1 notification ONLY on specific brand or explicit dollar amount — prevents repetitive generic Wallet banners!
            let notif: ContextualNotification? = m.isSpecific
                ? ContextualNotification(appLabel: "WALLET", title: m.merchant, subtitle: "\(m.amount) · Apple Pay", symbolName: "creditcard.fill", accentHex: 0x30D158, emoji: "💳", category: .wallet)
                : nil
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .wallet(cardTitle: m.cardTitle, balance: m.balance, merchant: m.merchant, amount: m.amount),
                notification: notif, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "💳", symbolName: nil, leadingText: m.merchant, trailingText: m.amount, accentHex: 0x30D158),
                accent: 0x30D158, important: m.isSpecific, dialogueMatch: nil
            )

        case .stocks:
            let isNeg = candidate.polarity == .negative
            let ticker = scope.matchPhrase("real estate") != nil ? "HOUSE · ATL"
                : (scope.lowerSet.contains("polymarket") ? "POLY · MKT" : "PORTFOLIO")
            let delta = isNeg ? "-\(max(8, (lineID * 7) % 34 + 6)).4%" : "+\(max(18, (lineID * 11) % 62 + 12)).\(lineID % 9)%"
            let sub = isNeg ? "Low balance" : (scope.matchPhrase("real estate") != nil ? "Real estate · long hold" : "Long hold · climbing")
            let accent: UInt32 = isNeg ? 0xFF453A : 0x30D158
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .stocks(ticker: ticker, subtitle: sub, deltaText: delta, isPositive: !isNeg),
                notification: ContextualNotification(appLabel: "STOCKS", title: ticker, subtitle: "\(isNeg ? "Down" : "Up") \(delta)", symbolName: isNeg ? "chart.line.downtrend.xyaxis" : "chart.line.uptrend.xyaxis", accentHex: accent, emoji: isNeg ? "📉" : "📈", category: .stocks),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: isNeg ? "📉" : "📈", symbolName: nil, leadingText: ticker.components(separatedBy: " ").first ?? "STOCKS", trailingText: delta, accentHex: accent),
                accent: accent, important: true, dialogueMatch: nil
            )

        case .boardingPass:
            let (orig, dest) = extractFlightRoute(from: scope)
            let seat = line.firstNumber.map { "\($0)A" } ?? "1A"
            let gate = scope.lowerSet.contains("g5") ? "G5" : (line.firstNumber.map { "B\(min(49, $0))" } ?? "A9")
            let flight = scope.lowerSet.contains("g5") ? "G5" : "LW\(max(10, (lineID * 17) % 89 + 10))"
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .boardingPass(origin: orig, dest: dest, flight: flight, gate: gate, seat: seat),
                notification: ContextualNotification(appLabel: "WALLET", title: "Boarding · \(orig) → \(dest)", subtitle: "Gate \(gate) · Seat \(seat)", symbolName: "airplane.departure", accentHex: 0x5AC8FA, emoji: "✈️", category: .boardingPass),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: "✈️", symbolName: nil, leadingText: gate, trailingText: dest, accentHex: 0x5AC8FA),
                accent: 0x5AC8FA, important: true, dialogueMatch: nil
            )

        case .gameCenter:
            let isTrophy = scope.matchAnyPhrase(["nobody better", "no one better", "hall of fame", "level up", "high score"]) != nil || scope.matchAnyWord(["trophy", "champion", "untouchable", "goat"]) != nil
            let titleText = scope.matchAnyPhrase(["nobody better", "no one better"]) != nil ? "Better than..." : KeyPhraseDistiller.distill(scope: scope, around: ["number one", "first", "champion", "level", "untouchable", "undefeated", "trophy", "goat", "mvp", "top"], maxWords: 3, fallback: "Rank #1")
            let badge = scope.matchAnyWord(["untouchable", "undefeated", "unbeaten"]) != nil || scope.matchAnyPhrase(["nobody better", "no one better"]) != nil ? "unbeaten" : "unlocked"
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .gameCenter(title: titleText, badge: badge, rankLabel: isTrophy ? "rivals left: 0" : "US", isTrophy: isTrophy),
                notification: ContextualNotification(appLabel: "GAME CENTER", title: "Achievement unlocked", subtitle: "\(badge.capitalized) · \(titleText)", symbolName: "trophy.fill", accentHex: 0xF5B942, emoji: "🏆", category: .gameCenter),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🏆", symbolName: nil, leadingText: "Level Max", trailingText: badge, accentHex: 0xF5B942),
                accent: 0xF5B942, important: true, dialogueMatch: nil
            )

        case .weather:
            let (cond, temp, high, low, symbol, hex): (String, String, String, String, String, UInt32) = {
                if scope.matchAnyWord(["rain", "rainy", "raining", "pouring", "drenched", "drizzling", "storm", "stormy", "thunder", "lightning", "hurricane", "tornado", "monsoon", "umbrella"]) != nil {
                    return ("Heavy Rain", "54°", "59°", "48°", "cloud.bolt.rain.fill", 0x64D2FF)
                }
                if scope.matchAnyWord(["snow", "snowing", "blizzard", "hail", "freezing", "winter"]) != nil {
                    return ("Snow & Frost", "28°", "32°", "19°", "snowflake", 0x9AD8FF)
                }
                if scope.matchAnyWord(["sunny", "sunshine", "heatwave"]) != nil || scope.matchPhrase("heat wave") != nil {
                    return ("Sunny", "84°", "88°", "69°", "sun.max.fill", 0xFFD60A)
                }
                return ("Cloudy", "66°", "71°", "58°", "cloud.fill", 0xA8C5E0)
            }()
            let detail = KeyPhraseDistiller.distill(scope: scope, around: ["rain", "storm", "snow", "sun", "cloud", "weather", "thunder"], maxWords: 3, fallback: cond)
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .weather(condition: cond, temp: temp, detail: detail, symbol: symbol, high: high, low: low),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🌤️", symbolName: symbol, leadingText: cond, trailingText: temp, accentHex: hex),
                accent: hex, important: false, dialogueMatch: nil
            )

        case .noiseMeter:
            let db = 92 + (lineID * 7) % 16
            let hook = scope.quotedSpans.first.map { "\"\($0.text.uppercased())\"" }
                ?? KeyPhraseDistiller.distill(scope: scope, around: ["gang", "scream", "loud", "turn", "noise", "bass"], maxWords: 2, fallback: "LOUD").uppercased()
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .noiseMeter(label: hook, dbValue: db),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🔊", symbolName: nil, leadingText: "Loud", trailingText: "\(db) dB", accentHex: 0xFF9F0A),
                accent: 0xFF9F0A, important: false, dialogueMatch: nil
            )

        case .reminders:
            let selfMade = scope.matchAnyPhrase(["on my own", "by myself", "self made", "no handouts"]) != nil
            let items = selfMade
                ? ["No co-signer", "No handouts", "Self made"]
                : [KeyPhraseDistiller.distill(scope: scope, around: ["never", "promise", "forget", "mind", "own"], maxWords: 3, fallback: "Stay focused"), "Locked in", "Done"]
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .reminders(title: "Reminders", tag: selfMade ? "self-made" : "today", items: items),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "☑️", symbolName: nil, leadingText: "Reminders", trailingText: "\(items.count) done", accentHex: 0xFFD60A),
                accent: 0xFFD60A, important: false, dialogueMatch: nil
            )

        case .smartHome:
            let countLabel = line.firstNumber.map { "\($0)" } ?? "12"
            let sub = scope.lowerSet.contains("lake") ? "rooms · by the lake" : (scope.lowerSet.contains("condo") ? "condo · smart home" : "rooms · all lit")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .smartHome(count: countLabel, subtitle: sub, tag: "all lit"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🏠", symbolName: nil, leadingText: "Home", trailingText: "\(countLabel) lit", accentHex: 0x0A84FF),
                accent: 0x3A9DFF, important: false, dialogueMatch: nil
            )

        case .doorbell:
            let sub = scope.lowerSet.contains("residence") ? "Place of residence" : KeyPhraseDistiller.distill(scope: scope, around: ["door", "gate", "outside", "porch", "knock"], maxWords: 3, fallback: "Motion detected")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .doorbell(title: "Front door", subtitle: sub, tag: "motion"),
                notification: ContextualNotification(appLabel: "HOME", title: "Someone at the door", subtitle: sub, symbolName: "video.fill", accentHex: 0xFF9F0A, emoji: "🔔", category: .doorbell),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🔔", symbolName: nil, leadingText: "Doorbell", trailingText: "motion", accentHex: 0xFF9F0A),
                accent: 0xFF9F0A, important: true, dialogueMatch: nil
            )

        case .targetRadar:
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .targetRadar(label: "Accuracy", accuracy: 100, tag: "Sharpshooter"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🎯", symbolName: nil, leadingText: "Accuracy", trailingText: "100%", accentHex: 0xFF453A),
                accent: 0xFF453A, important: false, dialogueMatch: nil
            )

        case .tradeOffer:
            let (gE, gL, rE, rL): (String, String, String, String) = {
                if scope.lowerSet.contains("peace") || scope.lowerSet.contains("friends") {
                    return ("👥", "friends -1", "☮️", "peace +1")
                }
                if scope.lowerSet.contains("sleep") || scope.lowerSet.contains("dream") {
                    return ("😴", "sleep -1", "✨", "dreams +1")
                }
                let k = KeyPhraseDistiller.distill(scope: scope, around: ["trade", "fair", "sacrifice"], maxWords: 2, fallback: "Fair trade")
                return ("⏳", "old ways", "✨", k)
            }()
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .tradeOffer(giveEmoji: gE, giveLabel: gL, getEmoji: rE, getLabel: rL),
                notification: ContextualNotification(appLabel: "TRADE", title: "Trade accepted", subtitle: "\(gL) → \(rL)", symbolName: "arrow.left.arrow.right.circle.fill", accentHex: 0xBF5AF2, emoji: rE, category: .tradeOffer),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: rE, symbolName: nil, leadingText: "Trade", trailingText: "accepted", accentHex: 0xBF5AF2),
                accent: 0xBF5AF2, important: true, dialogueMatch: nil
            )

        case .heartPulse:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["heartbeat", "racing", "pulse", "beating", "adrenaline"], maxWords: 3, fallback: "Heart racing")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .heartPulse(mood: "Elevated", bpm: 118, detail: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "💓", symbolName: nil, leadingText: "Pulse", trailingText: "118 bpm", accentHex: 0xFF375F),
                accent: 0xFF375F, important: false, dialogueMatch: nil
            )

        case .odometer:
            let miles = 120_000 + (lineID * 4_317) % 90_000
            let carName = extractCarBrand(from: scope)
            let isDropTop = scope.matchAnyPhrase(["drop top", "drop the top", "top down", "no roof"]) != nil || scope.lowerSet.contains("convertible")
            let titleText = carName ?? (isDropTop ? "Top down" : KeyPhraseDistiller.distill(scope: scope, around: ["whip", "coupe", "lanes", "drive", "wheels", "sedan"], maxWords: 2, fallback: "Cruising"))
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .odometer(title: titleText, miles: miles, tag: isDropTop ? "cruising" : "keep rollin'"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: isDropTop || carName != nil ? "🏎️" : "🛞", symbolName: nil, leadingText: titleText, trailingText: "\(miles / 1000)k mi", accentHex: 0x64D2FF),
                accent: 0x64D2FF, important: false, dialogueMatch: nil
            )

        case .growth:
            let cm = 64 + (lineID * 19) % 140
            let detail = scope.matchAnyWord(["soil", "dirt"]) != nil ? "dirt → soil → me" : KeyPhraseDistiller.distill(scope: scope, around: ["grow", "soil", "seed", "bloom", "mud", "roots"], maxWords: 3, fallback: "Growing")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .growth(title: "Grew up out it", heightLabel: "\(cm) cm", detail: detail),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🌱", symbolName: nil, leadingText: "Growth", trailingText: "\(cm) cm", accentHex: 0x30D158),
                accent: 0x30D158, important: false, dialogueMatch: nil
            )

        case .clock:
            let tLabel = extractTimeLabel(from: scope)
            let isCountdown = scope.matchAnyPhrase(["running late", "freeze time"]) != nil
            let isAlarm = !isCountdown && (scope.matchAnyWord(["alarm", "snooze"]) != nil || scope.matchAnyPhrase(["wake up", "woke up", "in the morning"]) != nil)
            let mode: ClockMode = isCountdown ? .countdown : (isAlarm ? .alarm : .clock)
            let timeStr = tLabel ?? (isCountdown ? "00:12" : (isAlarm ? "7:00 AM" : "12:00 AM"))
            let key = isCountdown ? "Running late" : (isAlarm ? "Wake up" : KeyPhraseDistiller.distill(scope: scope, around: ["night", "midnight", "sleep", "morning", "clock"], maxWords: 3, fallback: "Late night"))
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .clock(timeLabel: timeStr, label: key, mode: mode),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: isCountdown ? "⏳" : (isAlarm ? "⏰" : "🕰️"), symbolName: nil, leadingText: isCountdown ? "Timer" : (isAlarm ? "Alarm" : "Clock"), trailingText: timeStr, accentHex: 0xFF9F0A),
                accent: 0xFF9F0A, important: false, dialogueMatch: nil
            )

        case .battery:
            let isLow = candidate.polarity == .negative
            let pct = isLow ? 9 : 100
            let accent: UInt32 = isLow ? 0xFF453A : 0x30D158
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .battery(percent: pct, isCharging: !isLow, detail: isLow ? "Low Power Mode" : "Fully Charged"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: isLow ? "🪫" : "⚡️", symbolName: nil, leadingText: "Battery", trailingText: "\(pct)%", accentHex: accent),
                accent: accent, important: false, dialogueMatch: nil
            )

        case .camera:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["camera", "cameras", "flash", "flashing", "photo", "selfie", "paparazzi", "picture", "image"], maxWords: 3, fallback: "Flash on")
            let isVid = scope.matchAnyWord(["movie", "video", "cinema", "camcorder"]) != nil
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .camera(mode: isVid ? "VIDEO · 4K" : "PHOTO · HDR", caption: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "📸", symbolName: nil, leadingText: "Camera", trailingText: "flash on", accentHex: 0xFFD60A),
                accent: 0xFFD60A, important: false, dialogueMatch: nil
            )

        case .calendar:
            let dfMonth = DateFormatter(); dfMonth.dateFormat = "MMM"
            let dfDay = DateFormatter(); dfDay.dateFormat = "d"
            let now = Date()
            let titleText = scope.lowerSet.contains("birthday") ? "Birthday 🎂"
                : (scope.lowerSet.contains("halloween") ? "Halloween 🎃"
                : (scope.lowerSet.contains("weekend") ? "Weekend Plans"
                : (scope.lowerSet.contains("anniversary") ? "Anniversary"
                : KeyPhraseDistiller.distill(scope: scope, around: ["friday", "saturday", "sunday", "summer", "new year", "christmas", "october"], maxWords: 2, fallback: "Calendar"))))
            let sub = KeyPhraseDistiller.distill(scope: scope, around: ["birthday", "halloween", "weekend", "friday", "saturday", "sunday", "summer"], maxWords: 3, fallback: "All day")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .calendar(month: dfMonth.string(from: now).uppercased(), day: dfDay.string(from: now), eventTitle: titleText, subtitle: sub),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "📅", symbolName: nil, leadingText: titleText, trailingText: dfDay.string(from: now), accentHex: 0xFF453A),
                accent: 0xFF453A, important: false, dialogueMatch: nil
            )

        case .fitness:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["gym", "workout", "sprint", "marathon", "sweat", "cardio"], maxWords: 3, fallback: "Closing rings")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .fitness(move: 0.90, exercise: 0.78, stand: 0.94, label: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🏃", symbolName: nil, leadingText: "Activity", trailingText: "rings", accentHex: 0xFF375F),
                accent: 0xFF375F, important: false, dialogueMatch: nil
            )

        case .focus:
            let modeName = scope.matchPhrase("airplane mode") != nil ? "Airplane Mode" : (scope.matchPhrase("in my zone") != nil ? "In The Zone" : "Do Not Disturb")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .focus(modeName: modeName, detail: "Notifications silenced"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🌙", symbolName: nil, leadingText: "Focus", trailingText: "on", accentHex: 0xBF5AF2),
                accent: 0xBF5AF2, important: false, dialogueMatch: nil
            )

        case .spotlight:
            let d = candidate.searchDetail ?? SearchCandidateDetail(query: artist, resultHint: "\(artist) · Artist", isGoogle: true)
            let accent: UInt32 = d.isGoogle ? 0x4285F4 : 0x0A84FF
            let notif: ContextualNotification? = d.isGoogle
                ? ContextualNotification(appLabel: "GOOGLE", title: "Google Search", subtitle: d.query, symbolName: "magnifyingglass", accentHex: accent, emoji: "🔍", category: .spotlight)
                : nil
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .spotlight(query: d.query, resultHint: d.resultHint, isGoogle: d.isGoogle),
                notification: notif, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🔍", symbolName: nil, leadingText: d.isGoogle ? "Google" : "Search", trailingText: d.isGoogle ? artist : "top hit", accentHex: accent),
                accent: accent, important: d.isGoogle, dialogueMatch: nil
            )

        case .airdrop:
            let item = KeyPhraseDistiller.distill(scope: scope, around: ["airdrop", "send", "share"], maxWords: 3, fallback: "Shared item")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .airdrop(sender: artist, item: item),
                notification: ContextualNotification(appLabel: "AIRDROP", title: "\(artist) wants to share", subtitle: item, symbolName: "airplayaudio", accentHex: 0x0A84FF, emoji: "📡", category: .airdrop),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: "📡", symbolName: nil, leadingText: "AirDrop", trailingText: "receiving", accentHex: 0x0A84FF),
                accent: 0x0A84FF, important: true, dialogueMatch: nil
            )

        case .notes:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["letter", "diary", "write", "poem", "blank space", "name"], maxWords: 4, fallback: "New note")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .notes(title: "Note · \(artist)", body: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "📝", symbolName: nil, leadingText: "Notes", trailingText: "saved", accentHex: 0xFFD60A),
                accent: 0xFFD60A, important: false, dialogueMatch: nil
            )

        case .dining:
            let isBread = scope.hasSense(.sharedMealIdiom)
            let isCoffee = scope.matchAnyWord(["coffee", "latte", "matcha", "tea"]) != nil
            let isDrink = scope.matchAnyPhrase(["pour up", "poured up"]) != nil || scope.matchAnyWord(["champagne", "henny", "hennessy", "casamigos", "tequila", "cheers"]) != nil
            let emoji = isBread ? "🍞" : (isCoffee ? "☕️" : (isDrink ? "🥂" : (scope.lowerSet.contains("pizza") ? "🍕" : (scope.lowerSet.contains("sushi") ? "🍣" : (scope.lowerSet.contains("taco") ? "🌮" : "🍽️")))))
            let titleText = isBread ? "Breaking bread" : (isCoffee ? "Coffee run" : (isDrink ? "Cheers" : "Dinner table"))
            let detail = isBread ? "Shared table · together" : KeyPhraseDistiller.distill(scope: scope, around: ["dinner", "table", "champagne", "coffee", "tea", "pour", "steak", "sushi", "pizza", "cheers"], maxWords: 3, fallback: "Table for two")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .dining(title: titleText, subtitle: detail, emoji: emoji),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: emoji, symbolName: nil, leadingText: isBread ? "Shared" : (isDrink ? "Cheers" : "Dining"), trailingText: isBread ? "table" : "now", accentHex: 0xFF9F0A),
                accent: 0xFF9F0A, important: false, dialogueMatch: nil
            )

        case .love:
            let d = candidate.loveDetail ?? LoveCandidateDetail(mood: "All love", emoji: "❤️", isHeartbreak: false)
            let sub = KeyPhraseDistiller.distill(scope: scope, around: ["love", "loves", "heart", "miss", "pretty", "beautiful", "eyes", "butterflies", "tears", "crying", "darling"], maxWords: 3, fallback: d.mood)
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .love(mood: d.mood, subtitle: sub, emoji: d.emoji, isHeartbreak: d.isHeartbreak),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: d.emoji, symbolName: nil, leadingText: d.isHeartbreak ? "Heart" : "Love", trailingText: d.isHeartbreak ? "hurting" : "felt that", accentHex: 0xFF375F),
                accent: 0xFF375F, important: false, dialogueMatch: nil
            )

        case .vinyl:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["album", "studio", "vinyl", "booth", "beat", "mixtape", "sold out"], maxWords: 3, fallback: "Spinning now")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .vinyl(label: title, subtitle: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "💿", symbolName: nil, leadingText: "Studio", trailingText: "spinning", accentHex: 0xBF5AF2),
                accent: 0xBF5AF2, important: false, dialogueMatch: nil
            )

        case .musicPlayer:
            let isSkip = scope.matchAnyPhrase(["skip this song", "skip skip", "next track"]) != nil
            let isRepeat = scope.matchAnyPhrase(["repeat", "replay"]) != nil
            let badge = isSkip ? "NEXT TRACK" : (isRepeat ? "REPEAT 1" : (scope.lowerSet.contains("playlist") ? "QUEUED" : "NOW PLAYING"))
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .musicPlayer(title: title, artist: artist, badge: badge),
                notification: ContextualNotification(appLabel: "MUSIC", title: isSkip ? "Skipped Track" : "Now Playing", subtitle: "\(title) — \(artist)", symbolName: "music.note", accentHex: 0xFA2D48, emoji: "🎵", category: .musicPlayer),
                siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🎵", symbolName: nil, leadingText: title, trailingText: isSkip ? "skipped" : (isRepeat ? "repeat" : "playing"), accentHex: 0xFA2D48),
                accent: 0xFA2D48, important: true, dialogueMatch: nil
            )

        case .fashion:
            let brand = extractFashionBrand(from: scope)
            let emoji = scope.lowerSet.contains("shades") ? "🕶️" : (scope.matchAnyPhrase(["new watch", "gold watch"]) != nil ? "⌚️" : (scope.matchPhrase("diamond ring") != nil ? "💍" : "✨"))
            let item = brand ?? (scope.lowerSet.contains("shades") ? "Shades" : (scope.matchPhrase("fashion") != nil ? "Fashion Check" : "Outfit Check"))
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["fashion", "designer", "fit", "fitted", "drip", "closet", "balenciaga", "givenchy", "chanel", "calvin", "amiri", "ysl", "shades"], maxWords: 3, fallback: item)
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .fashion(item: item, subtitle: key, emoji: emoji),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: emoji, symbolName: nil, leadingText: "Style", trailingText: brand ?? "locked", accentHex: 0xFFD60A),
                accent: 0xFFD60A, important: false, dialogueMatch: nil
            )

        case .socialFeed:
            let handle = "@" + artist.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
            let isBlock = scope.matchAnyPhrase(["unfollow", "block me", "blocked me", "block you", "blocked you", "block her", "block him", "hit block", "cut you off", "cut them off", "delete my number", "cut the fake"]) != nil
            if isBlock {
                let key = KeyPhraseDistiller.distill(scope: scope, around: ["block", "unfollow", "cut", "delete", "fake"], maxWords: 3, fallback: "Account blocked")
                return SynthesizedCue(
                    confidence: conf, triggerWordIndex: trig,
                    widget: .socialFeed(handle: handle, caption: key, metric: "Blocked", mode: .block),
                    notification: ContextualNotification(appLabel: "SOCIAL", title: "Account blocked", subtitle: key, symbolName: "hand.raised.slash.fill", accentHex: 0xFF453A, emoji: "🚫", category: .socialFeed),
                    siriPopup: nil,
                    island: DynamicIslandEvent(emoji: "🚫", symbolName: nil, leadingText: "Social", trailingText: "blocked", accentHex: 0xFF453A),
                    accent: 0xFF453A, important: true, dialogueMatch: nil
                )
            }
            let (mode, metric, emoji): (SocialFeedMode, String, String) = {
                if scope.matchAnyWord(["follow", "following", "follower", "followers"]) != nil { return (.follow, "Following", "✨") }
                if scope.matchAnyWord(["viral", "trending", "clout", "verified"]) != nil || scope.matchPhrase("blue check") != nil { return (.viral, "1.4M views", "🔥") }
                return (.like, "24.8K likes", "👍")
            }()
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["follow", "viral", "trending", "like", "post", "verified"], maxWords: 3, fallback: metric)
            let notif: ContextualNotification? = mode == .viral
                ? ContextualNotification(appLabel: "SOCIAL", title: "Going viral", subtitle: "\(metric) · \(key)", symbolName: "flame.fill", accentHex: 0xFF375F, emoji: "🔥", category: .socialFeed)
                : nil
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .socialFeed(handle: handle, caption: key, metric: metric, mode: mode),
                notification: notif, siriPopup: nil,
                island: DynamicIslandEvent(emoji: emoji, symbolName: nil, leadingText: mode == .follow ? "Follow" : (mode == .viral ? "Trending" : "Feed"), trailingText: metric, accentHex: 0xBF5AF2),
                accent: 0xBF5AF2, important: mode == .viral, dialogueMatch: nil
            )

        case .arcadeGame:
            if scope.matchAnyPhrase(["hide and seek", "nowhere to hide", "crawl space", "hiding spot"]) != nil {
                let detail = scope.lowerSet.contains("crawl") ? "Crawl space · 1 × 1 m" : KeyPhraseDistiller.distill(scope: scope, around: ["hide", "spot", "space"], maxWords: 3, fallback: "Hiding spot")
                return SynthesizedCue(
                    confidence: conf, triggerWordIndex: trig,
                    widget: .arcadeGame(title: "Hide & Seek", detail: detail, badge: "round 1", mode: .hideAndSeek),
                    notification: nil, siriPopup: nil,
                    island: DynamicIslandEvent(emoji: "🫣", symbolName: nil, leadingText: "Hide & Seek", trailingText: "round 1", accentHex: 0xFFD60A),
                    accent: 0xFFD60A, important: false, dialogueMatch: nil
                )
            }
            if scope.matchAnyWord(["immortality", "immortal", "invincible", "shield", "armor"]) != nil || scope.matchAnyPhrase(["block me from my", "health bar", "full health", "extra life", "nine lives", "9 lives", "god mode"]) != nil {
                let isImm = scope.matchAnyWord(["immortality", "immortal", "invincible"]) != nil || scope.matchAnyPhrase(["nine lives", "9 lives", "god mode"]) != nil
                let ttl = isImm ? "IMMORTAL HP" : "SHIELD HP"
                let det = isImm ? "GOD MODE · ∞" : "DEFENSE · MAX"
                return SynthesizedCue(
                    confidence: conf, triggerWordIndex: trig,
                    widget: .arcadeGame(title: ttl, detail: det, badge: isImm ? "∞ HP" : "safe", mode: .shieldHP),
                    notification: nil, siriPopup: nil,
                    island: DynamicIslandEvent(emoji: "🛡️", symbolName: nil, leadingText: isImm ? "Immortal" : "Shield", trailingText: isImm ? "∞ HP" : "safe", accentHex: 0xFF9F0A),
                    accent: 0xFF9F0A, important: false, dialogueMatch: nil
                )
            }
            if scope.matchAnyWord(["gamble", "dice", "casino", "poker", "blackjack", "jackpot", "roulette", "slots"]) != nil || scope.matchAnyPhrase(["roll the dice", "all in", "high stakes", "place a bet", "double or nothing"]) != nil {
                let det = KeyPhraseDistiller.distill(scope: scope, around: ["dice", "gamble", "bet", "all in", "jackpot", "casino", "poker"], maxWords: 3, fallback: "High stakes")
                return SynthesizedCue(
                    confidence: conf, triggerWordIndex: trig,
                    widget: .arcadeGame(title: "HIGH STAKES", detail: det, badge: "ALL IN", mode: .casino),
                    notification: nil, siriPopup: nil,
                    island: DynamicIslandEvent(emoji: "🎲", symbolName: nil, leadingText: "All In", trailingText: "777", accentHex: 0xFF453A),
                    accent: 0xFF453A, important: false, dialogueMatch: nil
                )
            }
            let det = KeyPhraseDistiller.distill(scope: scope, around: ["quarter", "overtime", "finals", "score", "dunk", "playoffs"], maxWords: 3, fallback: "Q4 · 00:08")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .arcadeGame(title: "LIVE MATCH", detail: det, badge: "LIVE", mode: .scoreboard),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🏀", symbolName: nil, leadingText: "Score", trailingText: "100 – 0", accentHex: 0x30D158),
                accent: 0x30D158, important: false, dialogueMatch: nil
            )

        case .scanner:
            let isOrig = scope.matchAnyPhrase(["one of one", "1 of 1", "one of a kind"]) != nil || scope.lowerSet.contains("original")
            let phrase = KeyPhraseDistiller.distill(scope: scope, around: ["imitation", "copy", "clone", "original"], maxWords: 3, fallback: isOrig ? "1 of 1 · verified" : "copies found")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .scanner(title: "Originality scan", count: isOrig ? 0 : 7, emoji: isOrig ? "💎" : "🦜", subtitle: isOrig ? "1 of 1 · original" : "copies found · \(phrase)"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: isOrig ? "💎" : "🦜", symbolName: nil, leadingText: isOrig ? "1 of 1" : "Copies", trailingText: isOrig ? "verified" : "7", accentHex: 0xFF375F),
                accent: 0xFF375F, important: false, dialogueMatch: nil
            )

        case .voiceMemo:
            let ttl = scope.matchAnyWord(["secret", "secrets"]) != nil ? "Secret.m4a" : (scope.matchAnyWord(["confess", "confession"]) != nil ? "Confession.m4a" : "Voice Memo")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .voiceMemo(title: ttl, durationLabel: "00:14"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🎙️", symbolName: nil, leadingText: "Recording", trailingText: "00:14", accentHex: 0xFF453A),
                accent: 0xFF453A, important: false, dialogueMatch: nil
            )

        case .translate:
            let isFr = scope.matchAnyWord(["bonjour", "merci", "oui"]) != nil || scope.matchAnyPhrase(["cest la vie", "au revoir", "oui oui"]) != nil
            let lang = isFr ? "French" : (scope.lowerSet.contains("ciao") ? "Italian" : "Spanish")
            let src = KeyPhraseDistiller.distill(scope: scope, around: ["mi amor", "bonjour", "merci", "hola", "oui", "mami", "papi", "ciao", "te amo"], maxWords: 3, fallback: lang)
            let tgt = scope.matchAnyPhrase(["mi amor", "te amo"]) != nil ? "My love" : (scope.lowerSet.contains("oui") ? "Yes, yes" : (scope.matchAnyWord(["bonjour", "hola", "ciao"]) != nil ? "Hello" : "Understood"))
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .translate(sourceLang: lang, sourceText: src, targetLang: "English", targetText: tgt),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🌐", symbolName: nil, leadingText: lang, trailingText: "→ EN", accentHex: 0x0A84FF),
                accent: 0x0A84FF, important: false, dialogueMatch: nil
            )

        case .compass:
            let (deg, dir): (Int, String) = scope.lower.contains("north") ? (0, "N") : (scope.lower.contains("east") ? (90, "E") : (scope.lower.contains("south") ? (180, "S") : (270, "W")))
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["north", "south", "east", "west", "way", "compass", "home"], maxWords: 3, fallback: "Heading \(dir)")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .compass(heading: deg, direction: dir, detail: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🧭", symbolName: nil, leadingText: "Compass", trailingText: "\(deg)° \(dir)", accentHex: 0xFF453A),
                accent: 0xFF453A, important: false, dialogueMatch: nil
            )

        case .calculator:
            let expr = line.firstNumber.map { "\($0) × 100" } ?? (scope.lowerSet.contains("double") ? "2 × 1,000" : "100 × 100")
            let res = line.firstNumber.map { LyricContextEngine.formatComma($0 * 100) } ?? (scope.lowerSet.contains("double") ? "2,000" : "10,000")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .calculator(expression: expr, result: res),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "🧮", symbolName: nil, leadingText: "Calc", trailingText: res, accentHex: 0xFF9F0A),
                accent: 0xFF9F0A, important: false, dialogueMatch: nil
            )

        case .radio:
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .radio(frequency: "99.7 FM", station: "\(artist.uppercased()) RADIO"),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "📻", symbolName: nil, leadingText: "99.7 FM", trailingText: "ON AIR", accentHex: 0xFF375F),
                accent: 0xFF375F, important: false, dialogueMatch: nil
            )

        case .screenTime:
            let ttl = scope.lowerSet.contains("mind") ? "On My Mind" : "Screen Time"
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["mind", "day", "phone", "screen"], maxWords: 3, fallback: "Daily average")
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .screenTime(title: ttl, hours: "24h 00m", subtitle: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: "⏳", symbolName: nil, leadingText: "Daily", trailingText: "24h", accentHex: 0x5AC8FA),
                accent: 0x5AC8FA, important: false, dialogueMatch: nil
            )

        case .faceID:
            let unlocked = scope.matchAnyPhrase(["let you in", "key to", "keys to"]) != nil || scope.lowerSet.contains("unlock")
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["unlock", "vault", "key", "lock", "passcode", "password"], maxWords: 3, fallback: unlocked ? "Access granted" : "Secured")
            let accent: UInt32 = unlocked ? 0x30D158 : 0xFF9F0A
            return SynthesizedCue(
                confidence: conf, triggerWordIndex: trig,
                widget: .faceID(isUnlocked: unlocked, title: unlocked ? "Face ID · Unlocked" : "Vault Locked", detail: key),
                notification: nil, siriPopup: nil,
                island: DynamicIslandEvent(emoji: unlocked ? "🔓" : "🔒", symbolName: nil, leadingText: "Face ID", trailingText: unlocked ? "unlocked" : "locked", accentHex: accent),
                accent: accent, important: false, dialogueMatch: nil
            )

        // =====================================================================
        // 72 EXTENDED WIDGETS (Tiered Notification Policy: ZERO Banner Spam!)
        // =====================================================================

        default:
            return synthesizeExtended(candidate: candidate, scope: scope, cast: cast)
        }
    }

    // MARK: Extended 72 Widgets Synthesizer

    private static func makeExt(
        candidate: SemanticCandidate,
        template: ExtendedWidgetTemplate,
        appName: String,
        notifApp: String?,          // nil -> Tier 2 (Widget + Dynamic Island ONLY, NO banner spam!)
        symbolName: String,
        accentHex: UInt32,
        secondaryAccentHex: UInt32? = nil,
        badge: String,
        headline: String,
        subheadline: String,
        metricValue: String,
        metricLabel: String,
        progress: Double = 0.78,
        emoji: String,
        pills: [String] = [],
        notifTitle: String? = nil,
        notifSubtitle: String? = nil,
        islandLeading: String? = nil,
        islandTrailing: String? = nil,
        important: Bool = false
    ) -> SynthesizedCue {
        let data = ExtendedWidgetData(
            category: candidate.category,
            template: template,
            appName: appName,
            symbolName: symbolName,
            accentHex: accentHex,
            secondaryAccentHex: secondaryAccentHex,
            badge: badge,
            headline: headline,
            subheadline: subheadline,
            metricValue: metricValue,
            metricLabel: metricLabel,
            progress: progress,
            emoji: emoji,
            pills: pills
        )
        let notif: ContextualNotification? = notifApp.map { app in
            ContextualNotification(
                appLabel: app,
                title: notifTitle ?? headline,
                subtitle: notifSubtitle ?? subheadline,
                symbolName: symbolName,
                accentHex: accentHex,
                emoji: emoji,
                category: candidate.category
            )
        }
        let island = DynamicIslandEvent(
            emoji: emoji,
            symbolName: nil,
            leadingText: islandLeading ?? appName,
            trailingText: islandTrailing ?? metricValue,
            accentHex: accentHex
        )
        return SynthesizedCue(
            confidence: candidate.confidence,
            triggerWordIndex: candidate.triggerWordIndex,
            widget: .extended(data),
            notification: notif,
            siriPopup: nil,
            island: island,
            accent: accentHex,
            important: important,
            dialogueMatch: nil
        )
    }

    private static func synthesizeExtended(candidate: SemanticCandidate, scope: SemanticQueryScope, cast: TrackCast) -> SynthesizedCue {
        let line = scope.line
        let artist = line.artist
        let title = line.trackTitle
        let lineID = line.line.id
        let isNeg = candidate.polarity == .negative
        let handle = "@" + artist.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).joined()

        switch candidate.category {
        // Group 1: Communication & Social
        case .mail:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["email", "inbox", "mail", "letter"], maxWords: 3, fallback: "New Email")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "Mail", notifApp: nil, symbolName: "envelope.fill", accentHex: 0x0A84FF, badge: "INBOX", headline: key, subheadline: "From: \(artist)", metricValue: "3 unread", metricLabel: "VIP", emoji: "✉️", pills: ["Reply", "Archive"], islandLeading: "Mail", islandTrailing: "3 unread")

        case .facetime:
            let contact = cast.resolveOtherParty(subjectTokens: scope.tokens, recipientTokens: scope.tokens, direction: .incoming, line: line, activeThreadSender: nil)
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["facetime", "video", "face", "camera"], maxWords: 3, fallback: "Video connected")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "FaceTime", notifApp: "FACETIME", symbolName: "video.fill", accentHex: 0x30D158, badge: "HD VIDEO", headline: contact, subheadline: key, metricValue: "04:12", metricLabel: "LIVE", emoji: "📹", pills: ["Join Video", "Audio"], notifTitle: "FaceTime Video", notifSubtitle: "\(contact) · \(key)", islandLeading: "FaceTime", islandTrailing: contact, important: true)

        case .snapchat:
            let days = 42 + (lineID * 7) % 300
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["snap", "streak", "chat", "snapchat"], maxWords: 3, fallback: "New Snap")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "Snapchat", notifApp: "SNAPCHAT", symbolName: "flame.fill", accentHex: 0xFFD60A, badge: "🔥 \(days)", headline: key, subheadline: "Tap to view · Streak active", metricValue: "\(days)d", metricLabel: "STREAK", emoji: "👻", pills: ["View Snap", "Replay"], notifTitle: "New Snap 🔥", notifSubtitle: "\(days)-day streak · \(key)", islandLeading: "Snap", islandTrailing: "🔥 \(days)d", important: true)

        case .instagram:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["instagram", "story", "close friends", "reels", "pic"], maxWords: 3, fallback: "Close Friends")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "Instagram", notifApp: nil, symbolName: "camera.aperture", accentHex: 0xFF375F, secondaryAccentHex: 0xFF9F0A, badge: "CLOSE FRIENDS", headline: handle, subheadline: key, metricValue: "14.2K ❤️", metricLabel: "STORY", emoji: "📸", pills: ["Reply", "Like Story"], islandLeading: "IG Story", islandTrailing: "Close Friends")

        case .tiktok:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["tiktok", "fyp", "trend", "dance"], maxWords: 3, fallback: "Trending sound")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "TikTok", notifApp: nil, symbolName: "music.note.tv.fill", accentHex: 0xFF2D55, secondaryAccentHex: 0x5AC8FA, badge: "FOR YOU", headline: key, subheadline: "Trending audio · #1", metricValue: "2.8M", metricLabel: "VIEWS", emoji: "🎬", pills: ["Use Sound", "Share"], islandLeading: "TikTok", islandTrailing: "2.8M views")

        case .twitterX:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["tweet", "twitter", "timeline", "trending", "hashtag"], maxWords: 3, fallback: "Trending now")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "X", notifApp: nil, symbolName: "bubble.left.and.bubble.right.fill", accentHex: 0x64D2FF, badge: "TRENDING", headline: key, subheadline: "\(handle) · just now", metricValue: "18.4K ↻", metricLabel: "REPOSTS", emoji: "𝕏", pills: ["Repost", "Quote"], islandLeading: "X", islandTrailing: "18.4K ↻")

        case .discord:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["discord", "voice", "server", "mic", "headset"], maxWords: 3, fallback: "Voice Connected")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "Discord", notifApp: nil, symbolName: "headphones", accentHex: 0x5865F2, badge: "VOICE · 5", headline: key, subheadline: "Late Night Lobby · 12 ms", metricValue: "LIVE", metricLabel: "VC", emoji: "🎧", pills: ["Speaking", "Mute"], islandLeading: "Discord", islandTrailing: "Voice Live")

        case .datingMatch:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["swipe", "match", "date", "tinder", "hinge", "situationship"], maxWords: 3, fallback: "It's a Match!")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "Match", notifApp: "MATCH", symbolName: "heart.text.square.fill", accentHex: 0xFF375F, badge: "99% MATCH", headline: key, subheadline: "Both swiped right · say hi", metricValue: "💘", metricLabel: "NEW", emoji: "💘", pills: ["Send Message", "Super Like"], notifTitle: "It's a Match! 💘", notifSubtitle: key, islandLeading: "Match", islandTrailing: "99%", important: true)

        case .groupPoll:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["vote", "poll", "hands", "majority"], maxWords: 3, fallback: "Live Poll")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "Group Poll", notifApp: nil, symbolName: "chart.bar.xaxis", accentHex: 0x30D158, badge: "LIVE VOTE", headline: key, subheadline: "94% voted Yes · 128 votes", metricValue: "94%", metricLabel: "YES", emoji: "🗳️", pills: ["Yes (94%)", "No (6%)"], islandLeading: "Poll", islandTrailing: "94% Yes")

        case .beReal:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["real", "filter", "authentic"], maxWords: 3, fallback: "Time to BeReal")
            return makeExt(candidate: candidate, template: .socialPostCard, appName: "BeReal.", notifApp: "BEREAL", symbolName: "camera.on.rectangle.fill", accentHex: 0xFFD60A, badge: "2 MIN LEFT", headline: "⚠️ Time to BeReal.", subheadline: key, metricValue: "01:58", metricLabel: "LEFT", emoji: "⚡", pills: ["Capture Dual", "On Time"], notifTitle: "⚠️ Time to BeReal.", notifSubtitle: "2 min left · \(key)", islandLeading: "BeReal", islandTrailing: "01:58", important: true)

        // Group 2: Travel, Rides & Transit
        case .rideshare:
            let app = scope.lowerSet.contains("lyft") ? "Lyft" : (scope.matchAnyWord(["maybach", "limo", "chauffeur", "sprinter"]) != nil ? "Uber Black" : "Uber")
            let vehicle = scope.lowerSet.contains("maybach") ? "Maybach" : (scope.lowerSet.contains("sprinter") ? "Sprinter Van" : (scope.lowerSet.contains("cab") ? "Cab requested" : (scope.lowerSet.contains("taxi") ? "Taxi requested" : "Driver arriving")))
            let sub = extractCityName(from: scope).map { "En route · \($0)" } ?? "Black SUV · Plate 7LW-901"
            return makeExt(candidate: candidate, template: .liveActivityBar, appName: app, notifApp: "UBER", symbolName: "car.side.fill", accentHex: 0x0A84FF, secondaryAccentHex: 0x64D2FF, badge: "EN ROUTE", headline: vehicle, subheadline: sub, metricValue: "2 min", metricLabel: "ETA", progress: 0.72, emoji: "🚘", pills: ["En route", "0.3 mi", "★ 5.0"], notifTitle: "\(app) · \(vehicle)", notifSubtitle: "Driver arriving in 2 min", islandLeading: app, islandTrailing: "2 min", important: true)

        case .subway:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["train", "subway", "metro", "station"], maxWords: 3, fallback: "Express Line")
            return makeExt(candidate: candidate, template: .liveActivityBar, appName: "Transit", notifApp: nil, symbolName: "tram.fill", accentHex: 0xFF9F0A, secondaryAccentHex: 0xFFD60A, badge: "EXPRESS", headline: key, subheadline: "Platform 4 · Next train", metricValue: "1 min", metricLabel: "ARRIVING", progress: 0.84, emoji: "🚇", pills: ["Platform 4", "On time", "Express"], islandLeading: "Transit", islandTrailing: "1 min")

        case .parking:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["valet", "parked", "garage", "driveway"], maxWords: 3, fallback: "Parked Outside")
            return makeExt(candidate: candidate, template: .gridStatusCard, appName: "Parked Car", notifApp: nil, symbolName: "parkingsign.circle.fill", accentHex: 0x0A84FF, badge: "SAVED PIN", headline: key, subheadline: "VIP Valet · Level P1", metricValue: "P1 · A4", metricLabel: "SPOT", emoji: "🅿️", pills: ["VIP Valet", "Locked", "2 min walk"], islandLeading: "Parked", islandTrailing: "Level P1")

        case .gasFuel:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["gas", "tank", "empty", "octane"], maxWords: 3, fallback: isNeg ? "Low Fuel" : "Full Tank")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Fuel & Range", notifApp: nil, symbolName: "fuelpump.fill", accentHex: isNeg ? 0xFF453A : 0x30D158, secondaryAccentHex: 0xFFD60A, badge: isNeg ? "LOW FUEL" : "93 OCTANE", headline: key, subheadline: isNeg ? "Nearest station · 0.6 mi" : "Range · 420 mi", metricValue: isNeg ? "8%" : "100%", metricLabel: "TANK", progress: isNeg ? 0.10 : 0.98, emoji: "⛽", islandLeading: "Fuel", islandTrailing: isNeg ? "8%" : "420 mi")

        case .speedometer:
            let mph = line.firstNumber.map { min(240, max(80, $0)) } ?? 148
            let rawDistilled = extractRoadOrPlace(from: scope)
                ?? extractCarBrand(from: scope).map { "\($0) · Speeding" }
                ?? KeyPhraseDistiller.distill(scope: scope, around: ["speeding", "speedin", "dash", "fast", "mph", "redline", "turbo"], maxWords: 3, fallback: "Sport+ Mode")
            let key = rawDistilled.count <= 4 ? "Sport+ Mode" : rawDistilled
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Speedometer", notifApp: nil, symbolName: "gauge.with.needle.fill", accentHex: 0xFF453A, secondaryAccentHex: 0xFF9F0A, badge: "SPORT+", headline: key, subheadline: "0–60 in 2.6s · Redline", metricValue: "\(mph) MPH", metricLabel: "VELOCITY", progress: min(0.98, Double(mph) / 200.0), emoji: "🏎️", islandLeading: "Speed", islandTrailing: "\(mph) mph")

        case .hotelKey:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["hotel", "suite", "check in", "resort", "four seasons", "roxy", "penthouse"], maxWords: 3, fallback: "Penthouse Suite")
            let room = line.firstNumber.map { "\($0)" } ?? "4208"
            return makeExt(candidate: candidate, template: .passTicketCard, appName: "Hotel Key", notifApp: "HOTEL", symbolName: "key.card.fill", accentHex: 0xFFD60A, secondaryAccentHex: 0xFF9F0A, badge: "WALLET KEY", headline: key, subheadline: "Express NFC · Hold near lock", metricValue: "RM \(room)", metricLabel: "CHECKED IN", emoji: "🛎️", pills: ["ROOM:\(room)", "FLOOR:PH", "TIER:VIP"], notifTitle: "Room Key Ready · #\(room)", notifSubtitle: key, islandLeading: "Hotel Key", islandTrailing: "Rm \(room)", important: true)

        case .carKey:
            let car = extractCarBrand(from: scope) ?? (scope.matchAnyPhrase(["suicide doors", "go up they suicide"]) != nil ? "Suicide Doors" : KeyPhraseDistiller.distill(scope: scope, around: ["push", "start", "engine", "doors", "whip"], maxWords: 3, fallback: "Engine Started"))
            return makeExt(candidate: candidate, template: .passTicketCard, appName: "Car Key", notifApp: nil, symbolName: "car.circle.fill", accentHex: 0x64D2FF, secondaryAccentHex: 0x0A84FF, badge: "UNLOCKED", headline: car, subheadline: "Express Mode · Proximity ready", metricValue: "START", metricLabel: "IGNITION", emoji: "🔑", pills: ["STATUS:Unlocked", "MODE:Sport", "DOORS:Ready"], islandLeading: "Car Key", islandTrailing: car)

        case .passport:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["passport", "overseas", "international", "worldwide", "country", "visa"], maxWords: 3, fallback: "Border Cleared")
            return makeExt(candidate: candidate, template: .passTicketCard, appName: "Passport", notifApp: nil, symbolName: "globe.americas.fill", accentHex: 0x5AC8FA, secondaryAccentHex: 0x0A84FF, badge: "STAMPED", headline: key, subheadline: "Global Entry · Verified", metricValue: "14 STAMPS", metricLabel: "CLEAR", emoji: "🛂", pills: ["ENTRY:Cleared", "CLASS:Global", "STATUS:VIP"], islandLeading: "Passport", islandTrailing: "Cleared")

        case .boatYacht:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["yacht", "sail", "anchor", "marina", "cruise", "island"], maxWords: 3, fallback: "Open Waters")
            return makeExt(candidate: candidate, template: .liveActivityBar, appName: "Marine Nav", notifApp: nil, symbolName: "ferry.fill", accentHex: 0x5AC8FA, secondaryAccentHex: 0x30D158, badge: "24 KNOTS", headline: key, subheadline: "Calm seas · Heading SW", metricValue: "24 kn", metricLabel: "SPEED", progress: 0.68, emoji: "🛥️", pills: ["Marina", "Open Sea", "Island"], islandLeading: "Yacht", islandTrailing: "24 knots")

        case .helicopter:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["helicopter", "helipad", "chopper", "sky"], maxWords: 3, fallback: "Helipad Inbound")
            return makeExt(candidate: candidate, template: .liveActivityBar, appName: "Airspace", notifApp: nil, symbolName: "airplane.circle.fill", accentHex: 0xBF5AF2, secondaryAccentHex: 0x5AC8FA, badge: "ALT 2,400 FT", headline: key, subheadline: "Rooftop Pad · Clear sky", metricValue: "4 min", metricLabel: "TOUCHDOWN", progress: 0.78, emoji: "🚁", pills: ["Takeoff", "2,400 ft", "Pad A1"], islandLeading: "Chopper", islandTrailing: "4 min")

        // Group 3: Money, Finance & Shopping
        case .venmoCashApp:
            let amt = line.extractedAmount?.displayAmount ?? (line.firstNumber.map { "$\(LyricContextEngine.formatComma($0 * 100))" } ?? "$2,500")
            let app = scope.lowerSet.contains("venmo") ? "Venmo" : (scope.lowerSet.contains("zelle") ? "Zelle" : "Cash App")
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["venmo", "cashapp", "zelle", "wire", "split", "pay"], maxWords: 3, fallback: "Instant Transfer")
            return makeExt(candidate: candidate, template: .paymentReceipt, appName: app, notifApp: "CASH APP", symbolName: "dollarsign.arrow.circlepath", accentHex: 0x00D632, badge: "INSTANT", headline: key, subheadline: "Transfer completed · \(artist)", metricValue: amt, metricLabel: "SENT", emoji: "💸", pills: ["INSTANT"], notifTitle: "Received \(amt) 💸", notifSubtitle: key, islandLeading: "Transfer", islandTrailing: amt, important: true)

        case .crypto:
            let coin = scope.matchAnyWord(["ethereum", "eth"]) != nil ? "ETH" : (scope.lowerSet.contains("solana") ? "SOL" : "BTC")
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["bitcoin", "crypto", "ethereum", "moon", "blockchain"], maxWords: 3, fallback: "\(coin) Surging")
            return makeExt(candidate: candidate, template: .paymentReceipt, appName: "Crypto", notifApp: "CRYPTO", symbolName: "bitcoinsign.circle.fill", accentHex: 0xFF9F0A, badge: "+18.4%", headline: key, subheadline: "\(coin) · All-time high", metricValue: "$98,420", metricLabel: coin, emoji: "₿", pills: ["\(coin) · 24H"], notifTitle: "\(coin) Up +18.4%", notifSubtitle: key, islandLeading: coin, islandTrailing: "+18.4%", important: true)

        case .bankVault:
            let val = scope.matchPhrase("eight figures") != nil ? "$14,200,000" : (scope.matchPhrase("seven figures") != nil ? "$2,450,000" : "$840,000")
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["bank", "figures", "deposit", "account", "offshore"], maxWords: 3, fallback: "Deposit Cleared")
            return makeExt(candidate: candidate, template: .paymentReceipt, appName: "Private Bank", notifApp: "BANKING", symbolName: "building.columns.fill", accentHex: 0x30D158, badge: "CLEARED", headline: key, subheadline: "Private Reserve · Wire settled", metricValue: val, metricLabel: "BALANCE", emoji: "🏦", pills: ["ACCT ••9012"], notifTitle: "Deposit Cleared · \(val)", notifSubtitle: key, islandLeading: "Bank", islandTrailing: val, important: true)

        case .delivery:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["doordash", "delivery", "takeout", "order"], maxWords: 3, fallback: "Order on the way")
            return makeExt(candidate: candidate, template: .liveActivityBar, appName: "DoorDash", notifApp: "DOORDASH", symbolName: "takeoutbag.and.cup.and.straw.fill", accentHex: 0xFF3B30, secondaryAccentHex: 0xFF9F0A, badge: "ON THE WAY", headline: key, subheadline: "Picked up · Heading to you", metricValue: "6 min", metricLabel: "ARRIVES", progress: 0.76, emoji: "🥡", pills: ["Ordered", "Picked up", "Arriving"], notifTitle: "Order Arriving · 6 min", notifSubtitle: key, islandLeading: "Delivery", islandTrailing: "6 min", important: true)

        case .packageTrack:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["package", "delivery", "fedex", "ups", "amazon", "shipping"], maxWords: 3, fallback: "Out for Delivery")
            return makeExt(candidate: candidate, template: .liveActivityBar, appName: "Packages", notifApp: "SHIPPING", symbolName: "shippingbox.fill", accentHex: 0xFF9F0A, secondaryAccentHex: 0x30D158, badge: "DELIVERED", headline: key, subheadline: "Priority Express · Front porch", metricValue: "TODAY", metricLabel: "TRACKING", progress: 0.94, emoji: "📦", pills: ["Shipped", "In Transit", "Delivered"], notifTitle: "Package Delivered 📦", notifSubtitle: key, islandLeading: "Package", islandTrailing: "Delivered")

        case .sneakerDrop:
            let shoe = scope.canonicalSet.contains("jordans") ? "Air Jordans"
                : (scope.canonicalSet.contains("givenchy") ? "Givenchy Kicks"
                : (scope.canonicalSet.contains("timberland") ? "Chrome Hearts Timbs"
                : (scope.canonicalSet.contains("dunks") ? "Nike Dunks"
                : (scope.canonicalSet.contains("yeezys") ? "Yeezys"
                : (scope.canonicalSet.contains("airs") || scope.matchPhrase("air forces") != nil ? "Air Force 1s"
                : KeyPhraseDistiller.distill(scope: scope, around: ["sneakers", "jordans", "dunks", "shoes", "drop"], maxWords: 3, fallback: "GOT 'EM"))))))
            return makeExt(candidate: candidate, template: .commerceOrderCard, appName: "SNKRS", notifApp: "SNKRS", symbolName: "shoe.fill", accentHex: 0xFF453A, badge: "EXCLUSIVE", headline: shoe, subheadline: "Size 10.5 · Confirmed order", metricValue: "$220", metricLabel: "GOT 'EM", emoji: "👟", pills: ["Deadstock · DS"], notifTitle: "GOT 'EM 👟", notifSubtitle: shoe, islandLeading: "SNKRS", islandTrailing: "GOT 'EM", important: true)

        case .shoppingCart:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["shopping", "mall", "rodeo", "soho", "neiman", "saks", "spree", "store"], maxWords: 3, fallback: "Shopping Spree")
            return makeExt(candidate: candidate, template: .commerceOrderCard, appName: "Shopping Bag", notifApp: "SHOPPING", symbolName: "bag.fill", accentHex: 0xBF5AF2, badge: "4 ITEMS", headline: key, subheadline: "Express Checkout · Paid", metricValue: "$8,450", metricLabel: "CHECKED OUT", emoji: "🛍️", pills: ["VIP Bag"], notifTitle: "Order Confirmed 🛍️", notifSubtitle: "\(key) · $8,450", islandLeading: "Shopping", islandTrailing: "$8.4K")

        case .jewelryVault:
            let key = scope.canonicalSet.contains("richardmille") ? "Richard Mille"
                : (scope.matchPhrase("yellow diamonds") != nil ? "Yellow Diamonds"
                : (scope.matchPhrase("flawless diamonds") != nil ? "Flawless Diamonds"
                : (scope.matchPhrase("cuban link") != nil ? "Cuban Link"
                : (scope.matchPhrase("bust down") != nil ? "Bust Down Watch"
                : KeyPhraseDistiller.distill(scope: scope, around: ["diamonds", "diamond", "chain", "watch", "baguette", "carat", "gold", "jeweler", "wrist", "froze"], maxWords: 3, fallback: "VVS1 Certified")))))
            return makeExt(candidate: candidate, template: .gridStatusCard, appName: "Jewelry Vault", notifApp: nil, symbolName: "diamond.fill", accentHex: 0x64D2FF, secondaryAccentHex: 0xFFFFFF, badge: "VVS1", headline: key, subheadline: "Diamond Tester · Passed 100%", metricValue: "24K", metricLabel: "CLARITY", emoji: "💎", pills: ["VVS1", "18K Gold", "Certified"], islandLeading: "Jewelry", islandTrailing: "VVS1")

        case .auctionBid:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["auction", "bidder", "priceless", "masterpiece", "collector"], maxWords: 3, fallback: "Highest Bid")
            return makeExt(candidate: candidate, template: .commerceOrderCard, appName: "Live Auction", notifApp: nil, symbolName: "hammer.fill", accentHex: 0xFFD60A, badge: "LOT #01", headline: key, subheadline: "Reserve met · Leading bidder", metricValue: "$1.2M", metricLabel: "SOLD", emoji: "🔨", pills: ["1 of 1"], islandLeading: "Auction", islandTrailing: "$1.2M")

        case .rentBill:
            let isFree = scope.matchPhrase("rent free") != nil
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["rent", "bills", "bill", "lease", "taxes", "landlord"], maxWords: 3, fallback: isFree ? "Rent Free" : "Bills Paid")
            return makeExt(candidate: candidate, template: .paymentReceipt, appName: "Billing", notifApp: nil, symbolName: "doc.text.fill", accentHex: isFree ? 0xBF5AF2 : 0x30D158, badge: isFree ? "$0.00 DUE" : "AUTOPAY", headline: key, subheadline: isFree ? "In your head · 0 balance" : "Monthly statement cleared", metricValue: isFree ? "$0" : "PAID", metricLabel: "STATUS", emoji: "🧾", pills: [isFree ? "RENT FREE" : "ON TIME"], islandLeading: "Billing", islandTrailing: isFree ? "$0" : "Paid")

        // Group 4: Entertainment, Media & Events
        case .shazam:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["song", "jam", "shazam", "banger", "anthem"], maxWords: 3, fallback: title)
            return makeExt(candidate: candidate, template: .mediaPlayerCard, appName: "Shazam", notifApp: "SHAZAM", symbolName: "shazam.logo.fill", accentHex: 0x0A84FF, secondaryAccentHex: 0x5AC8FA, badge: "MATCH FOUND", headline: title, subheadline: "\(artist) · \(key)", metricValue: "99%", metricLabel: "MATCH", emoji: "🎵", notifTitle: "Shazam Match Found", notifSubtitle: "\(title) — \(artist)", islandLeading: "Shazam", islandTrailing: "Matched", important: true)

        case .cinema:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["movie", "hollywood", "netflix", "cinema", "scene", "plot"], maxWords: 3, fallback: "Now Showing")
            return makeExt(candidate: candidate, template: .mediaPlayerCard, appName: "Apple TV+", notifApp: nil, symbolName: "film.fill", accentHex: 0xFF9F0A, secondaryAccentHex: 0xFF375F, badge: "4K DOLBY", headline: key, subheadline: "Starring \(artist) · Now Playing", metricValue: "2h 14m", metricLabel: "IMAX", emoji: "🎬", islandLeading: "Cinema", islandTrailing: "4K HDR")

        case .concertTicket:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["front row", "backstage", "vip", "festival", "tour", "shows", "sold out", "moshpit"], maxWords: 3, fallback: "VIP All Access")
            return makeExt(candidate: candidate, template: .passTicketCard, appName: "Tickets", notifApp: "TICKETS", symbolName: "ticket.fill", accentHex: 0xFF375F, secondaryAccentHex: 0xBF5AF2, badge: "ALL ACCESS", headline: key, subheadline: "\(artist) · Live Tour", metricValue: "VIP", metricLabel: "ROW 1", emoji: "🎟️", pills: ["SEC:PIT", "ROW:01", "PASS:VIP"], notifTitle: "Doors Open · VIP Pass 🎟️", notifSubtitle: key, islandLeading: "Tickets", islandTrailing: "VIP Pit", important: true)

        case .youtube:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["youtube", "video", "views", "subscribe", "vlog"], maxWords: 3, fallback: "Official Video")
            return makeExt(candidate: candidate, template: .mediaPlayerCard, appName: "YouTube", notifApp: nil, symbolName: "play.rectangle.fill", accentHex: 0xFF0000, secondaryAccentHex: 0xFF453A, badge: "PREMIERE", headline: key, subheadline: "\(artist) · Official 4K", metricValue: "4.6M", metricLabel: "VIEWS", emoji: "▶️", islandLeading: "YouTube", islandTrailing: "4.6M")

        case .twitch:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["live", "stream", "twitch", "chat"], maxWords: 3, fallback: "Live Stream")
            return makeExt(candidate: candidate, template: .mediaPlayerCard, appName: "Live Stream", notifApp: "LIVE", symbolName: "dot.radiowaves.left.and.right", accentHex: 0x9146FF, secondaryAccentHex: 0xBF5AF2, badge: "● LIVE", headline: key, subheadline: "\(artist) is live now", metricValue: "42.1K", metricLabel: "WATCHING", emoji: "📡", notifTitle: "\(artist) is LIVE", notifSubtitle: "42.1K watching · \(key)", islandLeading: "LIVE", islandTrailing: "42.1K", important: true)

        case .podcast:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["podcast", "interview", "interviews", "episode", "story", "mic"], maxWords: 3, fallback: "New Episode")
            return makeExt(candidate: candidate, template: .mediaPlayerCard, appName: "Podcasts", notifApp: nil, symbolName: "mic.fill", accentHex: 0xBF5AF2, secondaryAccentHex: 0xFF375F, badge: "EP. 42", headline: key, subheadline: "Hosted by \(artist)", metricValue: "38m", metricLabel: "PLAYING", emoji: "🎙️", islandLeading: "Podcast", islandTrailing: "Ep. 42")

        case .books:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["chapter", "page", "book", "story", "novel"], maxWords: 3, fallback: "New Chapter")
            return makeExt(candidate: candidate, template: .documentPreviewCard, appName: "Books", notifApp: nil, symbolName: "book.fill", accentHex: 0xFF9F0A, badge: "CH. 12", headline: key, subheadline: "\(artist) · Reading Now", metricValue: "68% read", metricLabel: "BOOKMARKED", emoji: "📖", islandLeading: "Books", islandTrailing: "Ch. 12")

        case .karaoke:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["sing", "karaoke", "chorus", "note", "duet"], maxWords: 3, fallback: "Sing Along")
            return makeExt(candidate: candidate, template: .mediaPlayerCard, appName: "Apple Music Sing", notifApp: nil, symbolName: "music.mic", accentHex: 0xFF2D55, secondaryAccentHex: 0xBF5AF2, badge: "VOCALS ON", headline: key, subheadline: "Live pitch · Mic active", metricValue: "98%", metricLabel: "PITCH", emoji: "🎤", islandLeading: "Sing", islandTrailing: "98% pitch")

        case .metronome:
            let bpm = scope.matchPhrase("double time") != nil ? 164 : (scope.matchPhrase("half time") != nil ? 76 : 128)
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["tempo", "rhythm", "beat", "cadence", "flow", "bpm"], maxWords: 3, fallback: "Locked Tempo")
            return makeExt(candidate: candidate, template: .mediaPlayerCard, appName: "Tempo", notifApp: nil, symbolName: "metronome.fill", accentHex: 0x30D158, secondaryAccentHex: 0x5AC8FA, badge: "\(bpm) BPM", headline: key, subheadline: "4/4 Time · Locked in pocket", metricValue: "\(bpm)", metricLabel: "BPM", emoji: "🥁", islandLeading: "Tempo", islandTrailing: "\(bpm) BPM")

        case .newsAlert:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["news", "headline", "front page", "rumor", "gossip", "street"], maxWords: 3, fallback: "Breaking Story")
            return makeExt(candidate: candidate, template: .documentPreviewCard, appName: "Apple News", notifApp: "NEWS", symbolName: "newspaper.fill", accentHex: 0xFF2D55, badge: "BREAKING", headline: key, subheadline: "Top Story · Developing right now", metricValue: "LIVE COVERAGE", metricLabel: "JUST IN", emoji: "🗞️", notifTitle: "BREAKING NEWS 🗞️", notifSubtitle: key, islandLeading: "News", islandTrailing: "Breaking", important: true)

        // Group 5: Gaming & Sports
        case .basketball:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["kobe", "lebron", "jordan", "curry", "nba", "wilt", "carter", "dellavedova", "courtside", "shot", "hoops", "swish"], maxWords: 3, fallback: "Buzzer Beater")
            return makeExt(candidate: candidate, template: .liveScoreCard, appName: "NBA Live", notifApp: "NBA", symbolName: "basketball.fill", accentHex: 0xFF9F0A, secondaryAccentHex: 0xFF453A, badge: "Q4 · 0:04", headline: key, subheadline: "Courtside · Game 7", metricValue: "112", metricLabel: "WIN", emoji: "🏀", pills: ["HOME", "FINAL"], notifTitle: "🏀 Game Winner!", notifSubtitle: "\(key) · 112–109", islandLeading: "NBA", islandTrailing: "112–109", important: true)

        case .football:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["touchdown", "hail mary", "super bowl", "quarterback", "blitz", "red zone"], maxWords: 3, fallback: "Touchdown!")
            return makeExt(candidate: candidate, template: .liveScoreCard, appName: "NFL Live", notifApp: "NFL", symbolName: "football.fill", accentHex: 0x30D158, secondaryAccentHex: 0x0A84FF, badge: "4TH & 1", headline: key, subheadline: "Red Zone · Playoff Drive", metricValue: "28–21", metricLabel: "TD", emoji: "🏈", pills: ["DRIVE", "RESULT"], notifTitle: "🏈 Touchdown!", notifSubtitle: key, islandLeading: "NFL", islandTrailing: "28–21", important: true)

        case .soccer:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["messi", "ronaldo", "world cup", "soccer", "hat trick", "goal"], maxWords: 3, fallback: "GOLAZO!")
            return makeExt(candidate: candidate, template: .liveScoreCard, appName: "Match Day", notifApp: "SOCCER", symbolName: "soccerball", accentHex: 0x30D158, secondaryAccentHex: 0xFFD60A, badge: "90+3'", headline: key, subheadline: "Stoppage Time · World Cup", metricValue: "3 – 1", metricLabel: "GOAL", emoji: "⚽", pills: ["SCORE", "EVENT"], notifTitle: "⚽ GOAL! 90+3'", notifSubtitle: key, islandLeading: "Soccer", islandTrailing: "3–1", important: true)

        case .boxingUFC:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["knock", "ring", "heavyweight", "uppercut", "belt", "tyson", "ufc"], maxWords: 3, fallback: "Main Event KO")
            return makeExt(candidate: candidate, template: .liveScoreCard, appName: "Fight Night", notifApp: "FIGHT", symbolName: "figure.boxing", accentHex: 0xFF453A, secondaryAccentHex: 0xFF9F0A, badge: "RD 12", headline: key, subheadline: "Championship Main Event", metricValue: "KO", metricLabel: "29–0", emoji: "🥊", pills: ["DECISION", "RECORD"], notifTitle: "🥊 Knockout Victory", notifSubtitle: key, islandLeading: "Fight", islandTrailing: "KO · 29–0", important: true)

        case .racingF1:
            let key = scope.matchPhrase("finish line") != nil ? "Finish Line" : KeyPhraseDistiller.distill(scope: scope, around: ["pole", "lap", "pit", "formula", "grand prix", "checkered", "nascar"], maxWords: 3, fallback: "Fastest Lap")
            return makeExt(candidate: candidate, template: .liveScoreCard, appName: "Track Telemetry", notifApp: nil, symbolName: "flag.checkered", accentHex: 0xFF3B30, secondaryAccentHex: 0xFFD60A, badge: "LAP 58/58", headline: key, subheadline: "Sector 3 · Purple fastest lap", metricValue: "P1", metricLabel: "1:18.4", emoji: "🏁", pills: ["POS", "FAST LAP"], islandLeading: "F1", islandTrailing: "P1 · 1:18.4")

        case .chess:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["checkmate", "chess", "strategic", "move", "steps", "grandmaster"], maxWords: 3, fallback: "Checkmate")
            return makeExt(candidate: candidate, template: .liveScoreCard, appName: "Chess", notifApp: nil, symbolName: "crown.fill", accentHex: 0xFFD60A, secondaryAccentHex: 0x30D158, badge: "ELO 2850", headline: key, subheadline: "White to move · Brilliant !!", metricValue: "1 – 0", metricLabel: "MATE", emoji: "♟️", pills: ["MATCH", "MOVE"], islandLeading: "Chess", islandTrailing: "Checkmate")

        case .esports:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["cheat", "boss", "playstation", "xbox", "nintendo", "gta", "glitch", "respawn"], maxWords: 3, fallback: "Cheat Code On")
            return makeExt(candidate: candidate, template: .liveScoreCard, appName: "Console", notifApp: nil, symbolName: "arcade.stick.console.fill", accentHex: 0x0A84FF, secondaryAccentHex: 0xBF5AF2, badge: "ONLINE", headline: key, subheadline: "Squad Ready · 0 ms Ping", metricValue: "LVL 99", metricLabel: "WIN", emoji: "🎮", pills: ["PLAYER 1", "RANK"], islandLeading: "Gaming", islandTrailing: "LVL 99")

        case .trophyCase:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["grammy", "plaque", "platinum", "medal", "oscar", "dynasty"], maxWords: 3, fallback: "Multi-Platinum")
            return makeExt(candidate: candidate, template: .gridStatusCard, appName: "Awards", notifApp: "AWARDS", symbolName: "medal.fill", accentHex: 0xFFD60A, secondaryAccentHex: 0xFF9F0A, badge: "CERTIFIED", headline: key, subheadline: "RIAA Certified · Hall of Fame", metricValue: "10× PLAT", metricLabel: "AWARD", emoji: "🏅", pills: ["💎 Diamond", "🏆 Grammy", "🥇 #1"], notifTitle: "🏅 Certified Multi-Platinum", notifSubtitle: key, islandLeading: "Awards", islandTrailing: "10× Plat", important: true)

        // Group 6: Health, Wellness & Mood (ALL Tier 2 — clean calm widgets, ZERO banner spam!)
        case .sleep:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["dream", "sleep", "awake", "nightmare", "pillow", "nap"], maxWords: 3, fallback: isNeg ? "Wide Awake" : "Deep Sleep")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Sleep", notifApp: nil, symbolName: "bed.double.fill", accentHex: 0x5E5CE6, secondaryAccentHex: 0xBF5AF2, badge: isNeg ? "AWAKE" : "REM CYCLE", headline: key, subheadline: isNeg ? "0h 45m · Restless night" : "8h 12m · Restorative", metricValue: isNeg ? "22%" : "94%", metricLabel: "SLEEP SCORE", progress: isNeg ? 0.22 : 0.94, emoji: "😴", islandLeading: "Sleep", islandTrailing: isNeg ? "Awake" : "8h 12m")

        case .mindfulness:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["breath", "breathe", "peace", "calm", "anxiety", "therapy"], maxWords: 3, fallback: "Breathe In")
            return makeExt(candidate: candidate, template: .gridStatusCard, appName: "Mindfulness", notifApp: nil, symbolName: "wind", accentHex: 0x64D2FF, secondaryAccentHex: 0x30D158, badge: "1 MIN", headline: key, subheadline: "Inhale 4s · Hold 4s · Exhale 4s", metricValue: "CALM", metricLabel: "BREATHE", emoji: "🫧", pills: ["Inhale", "Hold", "Exhale"], islandLeading: "Breathe", islandTrailing: "1 min")

        case .hydration:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["water", "thirsty", "hydrated", "fiji", "voss"], maxWords: 3, fallback: "Stay Hydrated")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Hydration", notifApp: nil, symbolName: "drop.fill", accentHex: 0x5AC8FA, secondaryAccentHex: 0x0A84FF, badge: "DAILY GOAL", headline: key, subheadline: "64 / 80 oz logged today", metricValue: "80%", metricLabel: "WATER", progress: 0.80, emoji: "💧", islandLeading: "Water", islandTrailing: "64 oz")

        case .steps:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["walk", "step", "footsteps", "mile", "pacing"], maxWords: 3, fallback: "Daily Steps")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Steps", notifApp: nil, symbolName: "figure.walk", accentHex: 0x30D158, secondaryAccentHex: 0x64D2FF, badge: "GOAL MET", headline: key, subheadline: "5.2 mi · Active pace", metricValue: "10,420", metricLabel: "STEPS", progress: 0.92, emoji: "👟", islandLeading: "Steps", islandTrailing: "10.4K")

        case .caffeine:
            let key = scope.lowerSet.contains("espresso") ? "That Me Espresso" : KeyPhraseDistiller.distill(scope: scope, around: ["espresso", "coffee", "caffeine", "starbucks", "red bull"], maxWords: 3, fallback: "Double Shot")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Caffeine", notifApp: nil, symbolName: "cup.and.saucer.fill", accentHex: 0xAC7F5E, secondaryAccentHex: 0xFF9F0A, badge: "240 MG", headline: key, subheadline: "Peak focus · Wide awake", metricValue: "240 mg", metricLabel: "BOOST", progress: 0.82, emoji: "☕", islandLeading: "Brew", islandTrailing: "240 mg")

        case .pharmacy:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["medicine", "remedy", "antidote", "cure", "meds", "mri"], maxWords: 3, fallback: "Daily Remedy")
            return makeExt(candidate: candidate, template: .documentPreviewCard, appName: "Medications", notifApp: nil, symbolName: "cross.case.fill", accentHex: 0x5AC8FA, badge: "RX · LOGGED", headline: key, subheadline: "Health · Taken on schedule", metricValue: "100% adherence", metricLabel: "WELLNESS", emoji: "🩺", islandLeading: "Health", islandTrailing: "Logged")

        case .moodCheck:
            let isHigh = !isNeg
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["cloud", "lonely", "alone", "paranoid", "numb", "euphoric", "vibes", "mood", "mind", "mesmerized"], maxWords: 3, fallback: isHigh ? "Euphoric" : "Reflective")
            return makeExt(candidate: candidate, template: .gridStatusCard, appName: "State of Mind", notifApp: nil, symbolName: "brain.head.profile", accentHex: isHigh ? 0x30D158 : 0xBF5AF2, secondaryAccentHex: 0x5AC8FA, badge: isHigh ? "PLEASANT" : "HEAVY", headline: key, subheadline: "Logged to Health · Right now", metricValue: isHigh ? "HIGH" : "DEEP", metricLabel: "MOOD", emoji: isHigh ? "✨" : "🌊", pills: isHigh ? ["Euphoric", "Locked In", "Peaceful"] : ["Reflective", "Quiet", "Deep"], islandLeading: "Mood", islandTrailing: isHigh ? "Elevated" : "Reflective")

        case .journal:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["memory", "memories", "remember", "nostalgia", "flashback", "throwback"], maxWords: 3, fallback: "Core Memory")
            return makeExt(candidate: candidate, template: .documentPreviewCard, appName: "Journal", notifApp: nil, symbolName: "book.closed.fill", accentHex: 0xBF5AF2, badge: "MEMORY", headline: key, subheadline: "Saved reflection · On this day", metricValue: "Core Memory", metricLabel: "PINNED", emoji: "📔", islandLeading: "Journal", islandTrailing: "Memory")

        // Group 7: Devices, Network & System
        case .airpods:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["airpods", "headphones", "noise", "aux", "ears"], maxWords: 3, fallback: "AirPods Pro")
            return makeExt(candidate: candidate, template: .systemBannerCard, appName: "AirPods Pro", notifApp: nil, symbolName: "airpodspro", accentHex: 0x30D158, badge: "CONNECTED", headline: key, subheadline: "Noise Cancellation · On", metricValue: "100%", metricLabel: "L · R · Case", progress: 1.0, emoji: "🎧", islandLeading: "AirPods", islandTrailing: "ANC On")

        case .findMy:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["location", "radar", "airtag", "track", "find", "missing"], maxWords: 3, fallback: isNeg ? "Location Off" : "Live Location")
            return makeExt(candidate: candidate, template: .systemBannerCard, appName: "Find My", notifApp: "FIND MY", symbolName: "location.circle.fill", accentHex: isNeg ? 0xFF9F0A : 0x30D158, badge: isNeg ? "GHOST MODE" : "LIVE PIN", headline: key, subheadline: isNeg ? "Sharing paused · Untracked" : "Precision Finding · 12 ft away", metricValue: isNeg ? "HIDDEN" : "12 FT", metricLabel: "SIGNAL", progress: isNeg ? 0.15 : 0.90, emoji: "📡", notifTitle: isNeg ? "Location Sharing Paused" : "Find My · Live Location", notifSubtitle: key, islandLeading: "Find My", islandTrailing: isNeg ? "Hidden" : "12 ft", important: true)

        case .emergencySOS:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["sos", "mayday", "siren", "alert", "rescue", "save", "emergency"], maxWords: 3, fallback: "Emergency Alert")
            return makeExt(candidate: candidate, template: .systemBannerCard, appName: "Emergency SOS", notifApp: "SOS", symbolName: "sos.circle.fill", accentHex: 0xFF3B30, badge: "CODE RED", headline: key, subheadline: "Satellite SOS · Standing by", metricValue: "ALERT", metricLabel: "PRIORITY 1", progress: 1.0, emoji: "🚨", notifTitle: "🚨 Emergency Alert", notifSubtitle: key, islandLeading: "SOS", islandTrailing: "Code Red", important: true)

        case .wifiSignal:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["signal", "service", "wifi", "connection", "5g", "bars"], maxWords: 3, fallback: isNeg ? "No Service" : "5G Ultra Wide")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Cellular & Wi-Fi", notifApp: nil, symbolName: "antenna.radiowaves.left.and.right", accentHex: isNeg ? 0xFF453A : 0x0A84FF, secondaryAccentHex: 0x30D158, badge: isNeg ? "OFFLINE" : "5G UW", headline: key, subheadline: isNeg ? "Searching for signal…" : "1.4 Gbps · Low latency", metricValue: isNeg ? "0 BARS" : "5G UW", metricLabel: "SIGNAL", progress: isNeg ? 0.12 : 0.96, emoji: "📶", islandLeading: "Network", islandTrailing: isNeg ? "No Signal" : "5G UW")

        case .vpnShield:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["incognito", "undercover", "anonymous", "silence", "encrypted", "mask", "lowkey"], maxWords: 3, fallback: "Stealth Active")
            return makeExt(candidate: candidate, template: .systemBannerCard, appName: "Private Relay", notifApp: nil, symbolName: "lock.shield.fill", accentHex: 0x30D158, badge: "ENCRYPTED", headline: key, subheadline: "IP Masked · Zero trace", metricValue: "AES-256", metricLabel: "PROTECTED", progress: 1.0, emoji: "🛡️", islandLeading: "VPN", islandTrailing: "Encrypted")

        case .screenRecord:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["4k", "screenshot", "receipts", "camera", "tape", "footage"], maxWords: 3, fallback: "Caught in 4K")
            return makeExt(candidate: candidate, template: .systemBannerCard, appName: "Screen Record", notifApp: "REC", symbolName: "record.circle.fill", accentHex: 0xFF3B30, badge: "● REC 4K", headline: key, subheadline: "Saved to Photos · Receipts secured", metricValue: "00:24", metricLabel: "60 FPS", progress: 0.72, emoji: "🔴", notifTitle: "🔴 Screen Recording Saved", notifSubtitle: key, islandLeading: "REC", islandTrailing: "4K · 00:24", important: true)

        case .softwareUpdate:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["upgrade", "version", "reboot", "evolve", "brand new"], maxWords: 3, fallback: "v2.0 Ready")
            return makeExt(candidate: candidate, template: .systemBannerCard, appName: "System Update", notifApp: nil, symbolName: "arrow.triangle.2.circlepath.circle.fill", accentHex: 0x0A84FF, badge: "v2.0", headline: key, subheadline: "Major Upgrade · Installing now", metricValue: "96%", metricLabel: "COMPLETE", progress: 0.96, emoji: "⚡", islandLeading: "Update", islandTrailing: "v2.0")

        case .storageAlert:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["camera roll", "cloud", "delete", "archive", "backup", "space"], maxWords: 3, fallback: "iCloud Synced")
            return makeExt(candidate: candidate, template: .systemBannerCard, appName: "iCloud+", notifApp: nil, symbolName: "icloud.fill", accentHex: 0x5AC8FA, badge: "2 TB", headline: key, subheadline: "All memories backed up safely", metricValue: "98%", metricLabel: "SYNCED", progress: 0.98, emoji: "☁️", islandLeading: "iCloud", islandTrailing: "Synced")

        // Group 8: Home, Nature & Utilities (ALL Tier 2 — clean calm widgets!)
        case .moonPhase:
            let key = scope.matchPhrase("night sky") != nil ? "Night Sky" : (scope.matchPhrase("date with the moon") != nil ? "Moonlight" : KeyPhraseDistiller.distill(scope: scope, around: ["moon", "galaxy", "universe", "stars", "space", "eclipse", "orbit"], maxWords: 3, fallback: "Full Moon"))
            return makeExt(candidate: candidate, template: .fortuneOrbCard, appName: "Astronomy", notifApp: nil, symbolName: "moon.stars.fill", accentHex: 0x5E5CE6, secondaryAccentHex: 0x64D2FF, badge: "99% ILLUM", headline: key, subheadline: "Clear skies · Orbit locked", metricValue: "Full Moon", metricLabel: "384,400 km", emoji: "🌕", islandLeading: "Space", islandTrailing: "Full Moon")

        case .airQuality:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["smoke", "fire", "burn", "ashes", "hazy", "wildfire"], maxWords: 3, fallback: "Heavy Smoke")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Air Quality", notifApp: nil, symbolName: "aqi.medium", accentHex: 0xFF9F0A, secondaryAccentHex: 0xFF453A, badge: "AQI 188", headline: key, subheadline: "Hazy · High heat detected", metricValue: "188 AQI", metricLabel: "SMOKY", progress: 0.88, emoji: "🔥", islandLeading: "AQI", islandTrailing: "188 · Smoky")

        case .uvSunrise:
            let isSunset = scope.matchAnyWord(["sunset", "dusk", "sundown"]) != nil || scope.matchAnyPhrase(["sun goes down", "golden hour"]) != nil
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["golden", "sunset", "sunrise", "dawn", "dusk", "horizon"], maxWords: 3, fallback: isSunset ? "Golden Hour" : "Sunrise")
            return makeExt(candidate: candidate, template: .meterGaugeCard, appName: "Sunlight", notifApp: nil, symbolName: "sun.horizon.fill", accentHex: 0xFF9F0A, secondaryAccentHex: 0xFF375F, badge: isSunset ? "GOLDEN HR" : "FIRST LIGHT", headline: key, subheadline: isSunset ? "Sunset · 7:42 PM" : "Sunrise · 6:18 AM", metricValue: isSunset ? "7:42 PM" : "6:18 AM", metricLabel: "HORIZON", progress: 0.78, emoji: isSunset ? "🌅" : "🌄", islandLeading: isSunset ? "Sunset" : "Sunrise", islandTrailing: isSunset ? "7:42 PM" : "6:18 AM")

        case .magicEightBall:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["destiny", "fate", "meant", "coin", "odds", "miracle"], maxWords: 3, fallback: "Signs Point Yes")
            return makeExt(candidate: candidate, template: .fortuneOrbCard, appName: "Magic 8-Ball", notifApp: nil, symbolName: "8.circle.fill", accentHex: 0xBF5AF2, secondaryAccentHex: 0x5E5CE6, badge: "SHAKEN", headline: key, subheadline: "“Without a doubt.”", metricValue: "100%", metricLabel: "FATE", emoji: "🎱", islandLeading: "8-Ball", islandTrailing: "Certain")

        case .horoscope:
            let signs = ["scorpio", "leo", "gemini", "libra", "pisces", "aries", "taurus", "virgo", "sagittarius", "capricorn", "aquarius"]
            let sign = signs.first { scope.lowerSet.contains($0) }?.capitalized ?? "Aligned"
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["zodiac", "stars", "sign", "retrograde", "tarot", "11:11"] + signs, maxWords: 3, fallback: "\(sign) Energy")
            return makeExt(candidate: candidate, template: .fortuneOrbCard, appName: "Astrology", notifApp: nil, symbolName: "sparkles", accentHex: 0xBF5AF2, secondaryAccentHex: 0xFFD60A, badge: sign.uppercased(), headline: key, subheadline: "Daily Reading · Stars aligned", metricValue: "11:11", metricLabel: "COSMIC", emoji: "🔮", islandLeading: "Zodiac", islandTrailing: sign)

        case .dictionary:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["define", "definition", "mean", "spell", "metaphor"], maxWords: 3, fallback: "Defined")
            return makeExt(candidate: candidate, template: .documentPreviewCard, appName: "Dictionary", notifApp: nil, symbolName: "character.book.closed.fill", accentHex: 0x64D2FF, badge: "NOUN", headline: key, subheadline: "1. Unmatched aura; impossible to replicate.", metricValue: "/ˈlɪr.ɪk/", metricLabel: "EXACT", emoji: "📚", islandLeading: "Define", islandTrailing: key)

        case .safariTab:
            let key = KeyPhraseDistiller.distill(scope: scope, around: ["website", "link", "bio", "browser", "wikipedia", "history"], maxWords: 3, fallback: "lyricwall.app")
            return makeExt(candidate: candidate, template: .documentPreviewCard, appName: "Safari", notifApp: nil, symbolName: "safari.fill", accentHex: 0x0A84FF, badge: "HTTPS 🔒", headline: key, subheadline: "Reader View · Loaded in 0.2s", metricValue: "Top Result", metricLabel: "BOOKMARK", emoji: "🌐", islandLeading: "Safari", islandTrailing: "Loaded")

        case .flashlight:
            let lightsOff = isNeg || scope.matchAnyPhrase(["turn off the lights", "turn off all these lights", "lights go out", "dark room"]) != nil
            let key = lightsOff ? "Lights Dimmed" : KeyPhraseDistiller.distill(scope: scope, around: ["blinding", "lights", "spotlight", "flashlight", "neon", "glow", "headlights"], maxWords: 3, fallback: "Max Brightness")
            return makeExt(candidate: candidate, template: .fortuneOrbCard, appName: "Spotlight", notifApp: nil, symbolName: lightsOff ? "flashlight.off.fill" : "flashlight.on.fill", accentHex: lightsOff ? 0x5E5CE6 : 0xFFD60A, secondaryAccentHex: 0xFFFFFF, badge: lightsOff ? "LIGHTS OFF" : "100% LUMEN", headline: key, subheadline: lightsOff ? "Ambient dark mode" : "High Beam · Illuminating", metricValue: lightsOff ? "OFF" : "MAX", metricLabel: "BRIGHT", emoji: lightsOff ? "🌙" : "🔦", islandLeading: "Light", islandTrailing: lightsOff ? "Off" : "Max")

        default:
            return SynthesizedCue(confidence: 0, triggerWordIndex: candidate.triggerWordIndex, widget: .ambientAudio, notification: nil, siriPopup: nil, island: nil, accent: nil, important: false, dialogueMatch: nil)
        }
    }

    // MARK: Entity Extractors (Brands, Amounts, Routes, Roads, Cars, Times)

    private struct WalletDetails {
        let cardTitle: String
        let balance: String
        let merchant: String
        let amount: String
        let isSpecific: Bool
    }

    private static func extractWalletDetails(scope: SemanticQueryScope) -> WalletDetails {
        let brandMap: [(String, String)] = [
            ("chrome hearts", "Chrome Hearts"), ("louis vuitton", "Louis Vuitton"), ("rick owens", "Rick Owens"),
            ("saint laurent", "Saint Laurent"), ("balenciaga", "Balenciaga"), ("cartier", "Cartier"),
            ("rolex", "Rolex"), ("patek", "Patek Philippe"), ("audemars", "Audemars Piguet"),
            ("richardmille", "Richard Mille"), ("gucci", "Gucci"), ("prada", "Prada"),
            ("dior", "Dior"), ("chanel", "Chanel"), ("birkin", "Hermès"), ("hermes", "Hermès"),
            ("goyard", "Goyard"), ("versace", "Versace"), ("givenchy", "Givenchy"),
            ("moncler", "Moncler"), ("amiri", "Amiri"), ("bottega", "Bottega Veneta")
        ]
        let matchedBrand = brandMap.first { scope.matchPhrase($0.0) != nil || scope.canonicalSet.contains($0.0) }?.1

        let amount: String
        let balance: String
        var specific = (matchedBrand != nil)

        if let extracted = scope.line.extractedAmount {
            amount = extracted.displayAmount
            balance = extracted.displayBalance
            specific = true
        } else if scope.matchAnyPhrase(["blue hundreds", "blue faces", "dead presidents"]) != nil {
            amount = "$10,000"; balance = "$125,000"; specific = true
        } else if scope.matchPhrase("in my safe") != nil {
            amount = "$50,000"; balance = "$250,000"; specific = true
        } else if scope.matchPhrase("make it rain") != nil || scope.matchPhrase("making it rain") != nil {
            amount = "$5,000"; balance = "$84,500"; specific = true
        } else {
            amount = "$1,250.00"; balance = "$24,850.00"
        }

        let cardTitle = (matchedBrand != nil || scope.matchAnyPhrase(["black card", "credit card"]) != nil || scope.lowerSet.contains("expense")) ? "Apple Card" : "Apple Cash"
        let merchant = matchedBrand ?? (scope.matchPhrase("in my safe") != nil ? "Vault Safe" : "Apple Cash")
        return WalletDetails(cardTitle: cardTitle, balance: balance, merchant: merchant, amount: amount, isSpecific: specific)
    }

    private static func extractFashionBrand(from scope: SemanticQueryScope) -> String? {
        let brands: [(String, String)] = [
            ("balenciaga", "Balenciaga"), ("givenchy", "Givenchy"), ("chanel", "Chanel"),
            ("calvin klein", "Calvin Klein"), ("saint laurent", "Saint Laurent"), ("rick owens", "Rick Owens"),
            ("chrome hearts", "Chrome Hearts"), ("amiri", "Amiri"), ("ysl", "Saint Laurent"),
            ("versace", "Versace"), ("fendi", "Fendi"), ("burberry", "Burberry"),
            ("bottega", "Bottega Veneta"), ("celine", "Celine"), ("louboutin", "Louboutin"),
            ("moncler", "Moncler"), ("margiela", "Margiela"), ("vetements", "Vetements")
        ]
        return brands.first { scope.matchPhrase($0.0) != nil || scope.canonicalSet.contains($0.0) }?.1
    }

    private static func extractCarBrand(from scope: SemanticQueryScope) -> String? {
        let cars: [(String, String)] = [
            ("bugatti", "Bugatti"), ("ferrari", "Ferrari"), ("lamborghini", "Lamborghini"),
            ("mercedes", "Mercedes-AMG"), ("maybach", "Maybach"), ("rollsroyce", "Rolls-Royce"),
            ("bentley", "Bentley"), ("mclaren", "McLaren"), ("porsche", "Porsche"),
            ("delorean", "DeLorean"), ("hellcat", "Hellcat"), ("trackhawk", "Trackhawk"),
            ("corvette", "Corvette"), ("bmw", "BMW"), ("tesla", "Tesla")
        ]
        return cars.first { scope.canonicalSet.contains($0.0) }?.1
    }

    private static func extractRoadOrPlace(from scope: SemanticQueryScope) -> String? {
        let toks = scope.tokens
        // 1. "<Name> Road / Street / Ave / Blvd" (e.g. "Candler Road")
        for i in 1..<toks.count {
            if ["road", "street", "avenue", "ave", "boulevard", "blvd", "drive", "lane", "parkway"].contains(toks[i].lower) {
                let prev = toks[i - 1]
                if prev.raw.count >= 3 && !["the", "this", "that", "my", "your", "down", "on"].contains(prev.lower) {
                    return "\(prev.raw.capitalized) \(toks[i].raw.capitalized)"
                }
            }
        }
        // 2. "pull up to/at/in <place>"
        let preps = ["pull up to ", "pull up at ", "pulled up to ", "pulling up to ", "to the ", "at the ", "to my ", "at my ", "to your ", "at your "]
        let low = scope.cleanText.lowercased()
        for prep in preps {
            if let r = low.range(of: prep) {
                let tail = String(scope.cleanText[r.upperBound...])
                let words = tail.split(separator: " ").prefix(2).map { String($0).trimmingCharacters(in: CharacterSet.alphanumerics.inverted) }.filter { !$0.isEmpty }
                if let first = words.first, !["the", "a", "my", "your", "fuck", "shit"].contains(first.lowercased()) {
                    let joined = words.joined(separator: " ")
                    return joined.prefix(1).uppercased() + joined.dropFirst()
                }
            }
        }
        return nil
    }

    private static func extractCityName(from scope: SemanticQueryScope) -> String? {
        let cities: [(String, String)] = [
            ("miami", "Miami"), ("paris", "Paris"), ("london", "London"), ("tokyo", "Tokyo"),
            ("dubai", "Dubai"), ("atlanta", "Atlanta"), ("nyc", "New York"), ("new york", "New York"),
            ("chicago", "Chicago"), ("houston", "Houston"), ("dallas", "Dallas"), ("vegas", "Las Vegas"),
            ("seattle", "Seattle"), ("toronto", "Toronto"), ("vancouver", "Vancouver"), ("turks", "Turks & Caicos"),
            ("rome", "Rome"), ("milan", "Milan"), ("ibiza", "Ibiza"), ("cancun", "Cancún"),
            ("cabo", "Cabo"), ("bali", "Bali"), ("hawaii", "Hawaii"), ("jamaica", "Jamaica"),
            ("bahamas", "Bahamas"), ("monaco", "Monaco"), ("amsterdam", "Amsterdam"), ("france", "France")
        ]
        return cities.first { scope.matchPhrase($0.0) != nil || scope.canonicalSet.contains($0.0) }?.1
    }

    private static func extractFlightRoute(from scope: SemanticQueryScope) -> (String, String) {
        let routes: [(String, String, String)] = [
            ("turks", "MIA", "PLS"), ("seaside", "YYZ", "SEA"), ("miami", "LAX", "MIA"),
            ("paris", "JFK", "CDG"), ("france", "JFK", "CDG"), ("tokyo", "LAX", "HND"),
            ("japan", "LAX", "HND"), ("london", "JFK", "LHR"), ("dubai", "LAX", "DXB"),
            ("atlanta", "LAX", "ATL"), ("nyc", "LAX", "JFK"), ("new york", "LAX", "JFK"),
            ("chicago", "LAX", "ORD"), ("houston", "LAX", "IAH"), ("dallas", "LAX", "DFW"),
            ("vegas", "LAX", "LAS"), ("seattle", "LAX", "SEA"), ("toronto", "LAX", "YYZ"),
            ("vancouver", "LAX", "YVR"), ("rome", "JFK", "FCO"), ("milan", "JFK", "MXP"),
            ("barcelona", "JFK", "BCN"), ("ibiza", "LHR", "IBZ"), ("cancun", "DFW", "CUN"),
            ("cabo", "LAX", "SJD"), ("bali", "LAX", "DPS"), ("hawaii", "LAX", "HNL"),
            ("maui", "LAX", "OGG"), ("lagos", "JFK", "LOS"), ("jamaica", "MIA", "MBJ"),
            ("bahamas", "MIA", "NAS"), ("bermuda", "JFK", "BDA"), ("monaco", "JFK", "NCE"),
            ("amsterdam", "JFK", "AMS")
        ]
        for (city, orig, dest) in routes {
            if scope.matchPhrase(city) != nil || scope.canonicalSet.contains(city) {
                return (orig, dest)
            }
        }
        return ("HOME", "AWAY")
    }

    private static func extractTimeLabel(from scope: SemanticQueryScope) -> String? {
        if scope.lower.contains("24/7") { return "24/7" }
        if scope.lowerSet.contains("midnight") { return "12:00 AM" }
        let times: [(String, String)] = [
            ("1 am", "1:00 AM"), ("1am", "1:00 AM"),
            ("2 am", "2:00 AM"), ("2am", "2:00 AM"), ("2 in the morning", "2:00 AM"),
            ("3 am", "3:00 AM"), ("3am", "3:00 AM"), ("3 in the morning", "3:00 AM"),
            ("4 am", "4:00 AM"), ("4am", "4:00 AM"), ("4 in the morning", "4:00 AM"),
            ("5 am", "5:00 AM"), ("5am", "5:00 AM"), ("5 in the morning", "5:00 AM"),
            ("6 am", "6:00 AM"), ("6am", "6:00 AM"),
            ("7 am", "7:00 AM"), ("7am", "7:00 AM"),
            ("12 am", "12:00 AM"), ("12am", "12:00 AM")
        ]
        for (needle, label) in times where scope.matchPhrase(needle) != nil || scope.lowerSet.contains(needle) {
            return label
        }
        return nil
    }

    // MARK: Context-Aware & Negation-Aware Inline Emojis

    private static let emojiMap: [String: String] = [
        "money": "💸", "cash": "💵", "rich": "💰", "million": "💰", "billion": "💎",
        "dollars": "💵", "dollar": "💵", "bands": "💵", "racks": "💵", "bank": "🏦",
        "gold": "🥇", "diamond": "💎", "diamonds": "💎", "ice": "🧊", "crown": "👑",
        "king": "👑", "queen": "👑", "trophy": "🏆", "champ": "🏆", "champion": "🏆",
        "win": "🏆", "winning": "🏆", "won": "🏆", "boss": "😎", "goat": "🐐",
        "star": "⭐️", "stars": "✨", "shine": "✨", "shining": "✨", "invest": "📈",
        "investment": "📈", "stocks": "📈", "profit": "📈", "paid": "💳", "wallet": "💳",
        "mansion": "🏰", "house": "🏠", "home": "🏠", "crib": "🏡", "castle": "🏰",
        "hotel": "🏨", "ocean": "🌊", "beach": "🏖️", "island": "🏝️", "city": "🌆",
        "world": "🌍", "doorbell": "🔔", "relocate": "🚚", "plane": "✈️", "jet": "✈️",
        "jets": "✈️", "flight": "✈️", "flying": "✈️", "flew": "✈️", "passport": "🛂",
        "car": "🚗", "whip": "🏎️", "coupe": "🏎️", "ferrari": "🏎️", "lamborghini": "🏎️",
        "bugatti": "🏎️", "porsche": "🏎️", "maybach": "🚘", "speeding": "⚡️", "fast": "⚡️",
        "location": "📍", "pin": "📍", "map": "🗺️", "space": "🚀", "rocket": "🚀",
        "moon": "🌙", "midnight": "🌙", "love": "❤️", "heart": "❤️", "heartbreak": "💔",
        "broken": "💔", "crying": "😭", "tears": "💧", "smile": "😊", "laughing": "😂",
        "peace": "☮️", "mama": "🫶", "mom": "🫶", "kiss": "💋", "angel": "😇",
        "devil": "😈", "ghost": "👻", "dream": "💭", "dreams": "💭", "eyes": "👀",
        "sleep": "😴", "pray": "🙏", "blessed": "🙏", "blessing": "🙏", "fire": "🔥",
        "flame": "🔥", "flames": "🔥", "smoke": "💨", "snow": "❄️", "rain": "🌧️",
        "raining": "🌧️", "storm": "⛈️", "thunder": "⚡️", "lightning": "⚡️", "sun": "☀️",
        "sunny": "☀️", "sunshine": "☀️", "rose": "🌹", "roses": "🌹", "flowers": "🌸",
        "bloom": "🌺", "soil": "🌱", "texting": "💬", "texted": "💬", "message": "💬",
        "phone": "📱", "calling": "📞", "hotline": "📞", "music": "🎵", "song": "🎶",
        "party": "🎉", "club": "🪩", "loud": "🔊", "screaming": "📢", "target": "🎯",
        "locked": "🔒", "shield": "🛡️", "alarm": "⏰", "clock": "🕰️", "camera": "📷",
        "cameras": "📸", "photo": "📸", "paparazzi": "📸", "movie": "🎬", "champagne": "🍾",
        "tequila": "🥂", "coffee": "☕️", "espresso": "☕️", "water": "💧", "secret": "🤫",
        "butterflies": "🦋", "siri": "✨", "battery": "🔋", "gym": "💪", "birthday": "🎂",
        "halloween": "🎃", "jordans": "👟", "sneakers": "👟", "dunks": "👟", "yacht": "🛥️"
    ]

    static func extractEmojis(for parsed: ParsedLyricLine) -> [LyricWordEmoji] {
        var result: [LyricWordEmoji] = []
        var usedIndices = Set<Int>()

        for tok in parsed.tokens {
            if tok.isNegated { continue }
            guard !usedIndices.contains(tok.displayWordIndex) else { continue }

            // Sense-aware exclusions so emojis NEVER contradict semantic meaning!
            if (tok.canonical == "calling" || tok.lemma == "call") && tok.maskedSenses.contains(.nonPhoneCall) { continue }
            if (tok.canonical == "love" || tok.canonical == "heart" || tok.canonical == "kiss") && tok.maskedSenses.contains(.nonRomanticLove) { continue }
            if (tok.canonical == "rain" || tok.canonical == "ice" || tok.canonical == "cold") && tok.maskedSenses.contains(.nonWeatherCold) { continue }
            if tok.canonical == "sleep" && tok.maskedSenses.contains(.nonSleepIdiom) { continue }
            if tok.lower == "ring" && tok.index > 0 && ["diamond", "wedding", "gold"].contains(parsed.tokens[tok.index - 1].lower) {
                result.append(LyricWordEmoji(wordIndex: tok.displayWordIndex, emoji: "💍"))
                usedIndices.insert(tok.displayWordIndex)
                continue
            }
            if tok.lower == "watch" && tok.pos == .verb { continue }

            if let e = emojiMap[tok.lower] ?? emojiMap[tok.canonical] {
                result.append(LyricWordEmoji(wordIndex: tok.displayWordIndex, emoji: e))
                usedIndices.insert(tok.displayWordIndex)
                if result.count >= 2 { break }
            }
        }
        return result
    }
}

// MARK: - Song-Level Notification Pacing Director

struct NotificationPacingState {
    private var lastLineByCategory: [LiveOSWidgetCategory: Int] = [:]
    private var lastTimeByCategory: [LiveOSWidgetCategory: TimeInterval] = [:]
    private var lastTitleByCategory: [LiveOSWidgetCategory: String] = [:]
    private var lastNotifTime: TimeInterval = -99
    private var lastNotifSignature: String = ""

    mutating func filter(
        _ notif: ContextualNotification?,
        category: LiveOSWidgetCategory?,
        lineIndex: Int,
        triggerTime: TimeInterval,
        isDistinctNewMessage: Bool
    ) -> ContextualNotification? {
        guard let notif else { return nil }
        let cat = notif.category ?? category
        let sig = "\(notif.appLabel)|\(notif.title)|\(notif.subtitle)"

        // Suppress identical repeat notifications within 6 lines / 15s (e.g. repeated chorus!)
        if sig == lastNotifSignature && (triggerTime - lastNotifTime) < 15.0 {
            return nil
        }

        if let c = cat {
            let prevLine = lastLineByCategory[c] ?? -99
            let prevTime = lastTimeByCategory[c] ?? -99
            let prevTitle = lastTitleByCategory[c] ?? ""
            let isPhoneStateChange = (c == .phone && notif.title != prevTitle)
            // Distinct incoming text messages or Phone state transitions (Incoming -> Missed Call) can fire cleanly
            let minLines = (isDistinctNewMessage || isPhoneStateChange) ? 1 : 5
            let minSeconds = (isDistinctNewMessage || isPhoneStateChange) ? 2.0 : 12.0
            if (lineIndex - prevLine) < minLines && (triggerTime - prevTime) < minSeconds {
                return nil
            }
            lastLineByCategory[c] = lineIndex
            lastTimeByCategory[c] = triggerTime
            lastTitleByCategory[c] = notif.title
        }

        // Prevent non-critical banners from colliding within 1.5s of another banner
        let isUrgent = ["PHONE", "MESSAGES", "FACETIME", "TIMER", "SOS"].contains(notif.appLabel)
        if !isUrgent && (triggerTime - lastNotifTime) < 1.5 {
            return nil
        }

        lastNotifTime = triggerTime
        lastNotifSignature = sig
        return notif
    }
}
