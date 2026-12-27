import Foundation
import NaturalLanguage

// MARK: - Song-Level Character & Contact Graph

struct TrackCast {
    let artist: String
    let trackTitle: String
    let namedContacts: [String]         // Real people named in the song OUTSIDE quotes (e.g. "Emiliana", "Angel")
    let addressedProtagonist: String?   // Only set when the song EXPLICITLY addresses/introduces a contact ("Emiliana, ...", "Her name is Angel")
    let defaultFemaleContact: String
    let defaultMaleContact: String
    let defaultContact: String

    static let femalePool = ["Maya", "Chloe", "Zoe", "Aria", "Naomi", "Jade", "Elena"]
    static let malePool = ["Marcus", "Jay", "Devon", "Chris", "Dre", "Trey", "Miles"]

    private static let nonContactNames: Set<String> = [
        // Common lyric vocatives / slang / pronouns / exclamations / producer tags
        "girl", "boy", "baby", "babe", "bae", "shawty", "shorty", "nigga", "niggas", "bitch", "bitches",
        "siri", "alexa", "google", "god", "lord", "jesus", "christ", "allah", "astaghfirullah",
        "mashaallah", "inshallah", "amen", "hallelujah", "booyah", "skrrt", "grrah", "shabang",
        "iceman", "freebandz", "homixide", "cashmoneyap", "clayco", "maneesh", "opium",
        "bnyx", "snypes", "snypesnoir", "rision", "metro", "boomin", "wheezy", "tay", "keith",
        "murda", "southside", "zaytoven", "mike", "will", "mustard", "alchemist", "hit", "pharell",
        // Luxury brands, fashion, art, cars & products
        "gucci", "prada", "dior", "chanel", "chanelly", "cartier", "rolex", "patek", "audemars",
        "balenciaga", "balencis", "goyard", "givenchy", "amiri", "celine", "versace", "fendi",
        "burberry", "hermes", "birkin", "louis", "vuitton", "louboutin", "rick", "owens",
        "calvin", "klein", "nike", "jordan", "jordans", "chrome", "hearts", "neiman", "dover",
        "saks", "nordstrom", "moncler", "margiela", "vetements", "bottega", "baccarat", "timbs",
        "swisher", "grabba", "backwood", "wockhardt", "tris", "roxies", "roxy", "hennessy", "henny",
        "murakami", "takashi", "cayenne", "tonka", "number", "nine", "oxy", "perc", "percs",
        "delorean", "mercedes", "bentley", "ferrari", "bugatti", "mclaren", "porsche", "maybach",
        "lambo", "lamborghini", "hellcat", "trackhawk", "corvette", "tesla", "sprinter", "harley",
        // Pop-culture, cartoons, fictional characters, athletes & celebrities (NEVER a phone contact!)
        "bob", "builder", "spongebob", "patrick", "squidward", "donkey", "kong", "mario", "luigi",
        "sonic", "pikachu", "naruto", "goku", "vegeta", "luffy", "shrek", "simba", "tarzan",
        "aladdin", "cinderella", "barbie", "ken", "romeo", "juliet", "cupid", "satan", "lucifer",
        "superman", "batman", "joker", "spiderman", "thor", "thanos", "zeus", "hercules",
        "kobe", "lebron", "curry", "messi", "ronaldo", "neymar", "mbappe", "tyson", "mayweather",
        "wilt", "shaq", "brady", "mahomes", "dellavedova", "vince", "carter", "james", "bond",
        "mary", "kate", "danny", "glover", "hannah", "montana", "rolling", "stone", "john",
        "baptist", "laurie", "lynn", "stark", "hendrix", "pluto", "molly", "santana", "bryson",
        "pierre", "marley", "ross", "dylan", "pablo", "escobar", "chapo", "tony", "scarface",
        "einstein", "picasso", "mozart", "beethoven", "elvis", "madonna", "michael", "jackson",
        "drake", "kanye", "yeat", "carti", "future", "travis", "uzi", "kendrick", "tyler",
        "taylor", "billie", "adele", "sza", "rihanna", "beyonce", "frank", "ocean", "bieber",
        "kylie", "kendall", "kim", "bella", "gigi", "zendaya", "elon", "bezos", "trump", "obama",
        "tupac", "biggie", "eminem", "snoop", "wayne", "nas", "hov", "pac", "pop", "smoke",
        "nintendo", "playstation", "xbox", "fortnite", "minecraft", "netflix", "uber", "lyft",
        "doordash", "starbucks", "bumblebee", "build", "bear",
        // Places / Cities / Months / Holidays / Zodiac
        "atlanta", "miami", "paris", "london", "tokyo", "dubai", "toronto", "vancouver", "chicago",
        "houston", "dallas", "vegas", "seattle", "rome", "milan", "ibiza", "cancun", "cabo",
        "turks", "hawaii", "maui", "bali", "jamaica", "bahamas", "bermuda", "france", "santos",
        "candler", "road", "halloween", "christmas", "valentine", "friday", "saturday", "sunday",
        "monday", "tuesday", "wednesday", "thursday", "january", "february", "march", "april",
        "may", "june", "july", "august", "september", "october", "november", "december",
        "mars", "saturn", "jupiter", "scorpio", "gemini", "libra", "pisces", "aries", "taurus",
        "virgo", "aquarius", "capricorn", "sagittarius", "leo"
    ]

    static func build(from lines: [ParsedLyricLine], track: TrackInfo?) -> TrackCast {
        let artist = track?.cleanedArtist ?? "Artist"
        let title = track?.cleanedTitle ?? "Track"
        let artistWords = Set(artist.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))

        let nerTagger = NLTagger(tagSchemes: [.nameType])
        let posTagger = NLTagger(tagSchemes: [.lexicalClass])
        var nameCounts: [String: Int] = [:]
        var firstSeenOrder: [String] = []
        var addressedProtagonist: String? = nil

        for pl in lines {
            // ONLY scan text OUTSIDE quotation marks so foreign/exclamation words inside quotes
            // (like `She said, "Astaghfirullah"`) NEVER pollute the contact roster!
            let outsideQuoteText = stripQuotedSpans(from: pl.cleanText)
            guard !outsideQuoteText.isEmpty else { continue }

            nerTagger.string = outsideQuoteText
            let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation, .joinNames]
            nerTagger.enumerateTags(in: outsideQuoteText.startIndex..<outsideQuoteText.endIndex, unit: .word, scheme: .nameType, options: options) { tag, range in
                guard tag == .personalName else { return true }
                let candidate = String(outsideQuoteText[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                let words = candidate.split(separator: " ")
                guard words.count == 1, candidate.count >= 3, candidate.count <= 14 else { return true }
                let low = candidate.lowercased()
                guard !nonContactNames.contains(low),
                      !artistWords.contains(low),
                      !LyricLinguisticParser.stopWords.contains(low),
                      !LyricLinguisticParser.slangCanonicalMap.keys.contains(low) else { return true }
                guard let first = candidate.first, first.isUppercase,
                      candidate.allSatisfy({ $0.isLetter || $0 == "'" }) else { return true }

                // Reject common English verbs/adjectives/adverbs/nouns mistagged when capitalized at line start
                let isLineStart = (range.lowerBound == outsideQuoteText.startIndex)
                if isLineStart {
                    posTagger.string = "they \(low) it"
                    let checkIdx = posTagger.string!.index(posTagger.string!.startIndex, offsetBy: 5)
                    let (lowPos, _) = posTagger.tag(at: checkIdx, unit: .word, scheme: .lexicalClass)
                    if lowPos == .verb || lowPos == .adjective || lowPos == .adverb || lowPos == .preposition || lowPos == .conjunction || lowPos == .interjection {
                        return true
                    }
                }

                // Reject pop-culture punchline similes ("like Bob the Build...", "Bob the...")
                let prefixLow = String(outsideQuoteText[..<range.lowerBound]).lowercased()
                let suffixLow = String(outsideQuoteText[range.upperBound...]).lowercased()
                if prefixLow.hasSuffix("like ") || suffixLow.hasPrefix(" the ") {
                    return true
                }

                if nameCounts[candidate] == nil {
                    firstSeenOrder.append(candidate)
                }
                nameCounts[candidate, default: 0] += 1

                // Only promote to song-wide protagonist if explicitly addressed vocatively (`Emiliana, ...`)
                // OR explicitly introduced (`Her name is Angel`, `His name is ...`)!
                if addressedProtagonist == nil {
                    let isVocativeStart = isLineStart && suffixLow.hasPrefix(",")
                    let isExplicitNameIntro = prefixLow.hasSuffix("name is ") || prefixLow.hasSuffix("name's ")
                    if isVocativeStart || isExplicitNameIntro {
                        addressedProtagonist = candidate
                    }
                }
                return true
            }
        }

        let seed = abs((artist + "|" + title).unicodeScalars.reduce(5381) { (($0 << 5) &+ $0) &+ Int($1.value) })
        let fallbackFemale = femalePool[seed % femalePool.count]
        let fallbackMale = malePool[seed % malePool.count]

        return TrackCast(
            artist: artist,
            trackTitle: title,
            namedContacts: firstSeenOrder,
            addressedProtagonist: addressedProtagonist,
            defaultFemaleContact: addressedProtagonist ?? fallbackFemale,
            defaultMaleContact: fallbackMale,
            defaultContact: addressedProtagonist ?? fallbackFemale
        )
    }

    private static func stripQuotedSpans(from text: String) -> String {
        guard text.contains("\"") else { return text }
        var out = ""
        var inside = false
        for ch in text {
            if ch == "\"" {
                inside.toggle()
                out.append(" ")
            } else if !inside {
                out.append(ch)
            }
        }
        return out
    }

    /// Hyper-contextual Caller Identity & Subtitle Resolver for Phone Calls!
    /// Matches explicit callers on the line FIRST (`labels` -> `Record Label 💿`, `old friends` -> `Old Friends`,
    /// `demons` -> `My Demons 😈`, `money` -> `The Bag 💰`, `agents` -> `Talent Agent 💼`, `lot of bitches` -> `Unknown Caller`)
    /// so every single call feels custom-crafted for the exact lyric being sung!
    func resolveCallerIdentity(
        in scope: SemanticQueryScope,
        direction: PhoneCallDirection,
        activeThreadSender: String?
    ) -> (contact: String, subtitleHint: String?) {
        let outsideTokens = scope.tokens.filter { !$0.isInsideQuote }
        let canonSet = Set(outsideTokens.map(\.canonical))
        let lowerSet = Set(outsideTokens.map(\.lower))
        let text = outsideTokens.map(\.lower).joined(separator: " ")

        // 1. Music industry, business & hustle callers
        if lowerSet.contains("label") || lowerSet.contains("labels") {
            return ("Record Label 💿", "New deal · calling")
        }
        if lowerSet.contains("agent") || lowerSet.contains("agents") {
            return ("Talent Agent 💼", "Booking · calling")
        }
        if canonSet.contains("manager") || lowerSet.contains("management") {
            return ("Manager 💼", "Business line")
        }
        if canonSet.contains("lawyer") || lowerSet.contains("attorney") {
            return ("Lawyer ⚖️", "Urgent call")
        }
        if lowerSet.contains("bank") || lowerSet.contains("banker") || lowerSet.contains("accountant") {
            return ("Private Bank 🏦", "Account alert")
        }
        if lowerSet.contains("doctor") || lowerSet.contains("therapist") {
            return ("Doctor 🩺", "Clinic")
        }
        if lowerSet.contains("police") || lowerSet.contains("cops") || lowerSet.contains("feds") || lowerSet.contains("911") {
            return ("911 Dispatch 🚨", "Emergency")
        }
        if lowerSet.contains("press") || lowerSet.contains("media") || lowerSet.contains("paparazzi") || lowerSet.contains("tmz") {
            return ("Press / Media 🗞️", "Interview request")
        }
        if canonSet.contains("plug") {
            return ("The Plug 🔌", "Incoming call")
        }
        if lowerSet.contains("boss") || lowerSet.contains("ceo") {
            return ("Boss 💼", "Work")
        }

        // 2. Poetic / iconic rap & pop callers ("my demons callin' me", "this money callin' me", "the streets callin'")
        if lowerSet.contains("demons") || lowerSet.contains("demon") || lowerSet.contains("devil") || lowerSet.contains("voices") {
            return ("My Demons 😈", "Do not answer")
        }
        if lowerSet.contains("money") || lowerSet.contains("bag") || canonSet.contains("bands") || canonSet.contains("racks") || canonSet.contains("cash") || lowerSet.contains("riches") {
            return ("The Bag 💰", "Money calling")
        }
        if lowerSet.contains("heaven") || lowerSet.contains("angels") {
            return ("Heaven ✨", "Calling")
        }
        if lowerSet.contains("past") || lowerSet.contains("karma") || lowerSet.contains("destiny") {
            return ("The Past ⏳", "Calling back")
        }
        if lowerSet.contains("streets") || lowerSet.contains("hometown") || scope.matchPhrase("call up the block") != nil {
            return ("The Streets 📍", "Incoming call")
        }

        // 3. Nuanced social / relationship callers ("old friends", "old bitches", "a lot of bitches", "my love")
        if scope.matchAnyPhrase(["old friends", "old friend"]) != nil {
            return ("Old Friends", "Been a while")
        }
        if scope.matchAnyPhrase(["old bitches", "old hoes", "old flame", "old fling", "old girl"]) != nil || canonSet.contains("ex") {
            return ("Old Flame 🚩", "From the past")
        }
        if scope.matchAnyPhrase(["lot of bitches", "lots of bitches", "all these bitches", "all these hoes", "all these girls", "too many girls", "they call me a lot", "everybody calling"]) != nil {
            return ("Unknown Caller", "Calling nonstop")
        }
        if scope.matchPhrase("my love") != nil {
            return ("My Love ❤️", "Incoming call")
        }
        if lowerSet.contains("opps") || lowerSet.contains("haters") || lowerSet.contains("enemies") {
            return ("Blocked Caller 🚫", "Spam Likely")
        }
        if lowerSet.contains("fans") {
            return ("Fans ✨", "Incoming call")
        }
        if lowerSet.contains("friends") || scope.matchAnyPhrase(["the gang", "the crew", "the squad", "the team", "the boys"]) != nil {
            return ("The Squad", "Group Audio")
        }

        // 4. Explicit relationship roles (Mom, Dad, Wifey, Bestie, Shawty, Babe, Bro)
        if let rel = detectRole(text: text, canonSet: canonSet, rawTokens: outsideTokens) {
            return (rel, nil)
        }

        // 5. Real named person explicitly mentioned on THIS line (outside quotes)
        for tok in outsideTokens {
            if let hit = namedContacts.first(where: { $0.lowercased() == tok.lower }) {
                return (hit, nil)
            }
        }

        // 6. Anonymous chorus hook ("Callin' (brr) yeah, callin'") with no subject/pronoun -> realistic iOS "Unknown Caller"
        let hasAnyPersonRef = canonSet.contains("you") || canonSet.contains("she") || canonSet.contains("her")
            || canonSet.contains("he") || canonSet.contains("him") || canonSet.contains("girl") || canonSet.contains("boy")
        if !hasAnyPersonRef && direction == .incoming {
            return ("Unknown Caller", "Mobile")
        }

        // 7. Fall back to standard contact resolution (never returns artist's own name!)
        let resolved = resolveOtherParty(
            subjectTokens: direction == .outgoing ? [] : outsideTokens,
            recipientTokens: direction == .outgoing ? outsideTokens : [],
            direction: direction == .outgoing ? .outgoing : .incoming,
            line: scope.line,
            activeThreadSender: activeThreadSender
        )
        return (resolved, nil)
    }

    /// Resolves the OTHER PERSON in a conversation (never returns the artist's own name!).
    func resolveOtherParty(
        subjectTokens: [RichToken],
        recipientTokens: [RichToken],
        direction: MessageDirection,
        line: ParsedLyricLine,
        activeThreadSender: String?
    ) -> String {
        // Choose which syntactic role represents the OTHER party:
        // - If outgoing ("I told my slime..."), the OTHER party is the RECIPIENT!
        // - If incoming ("He said, 'Son,...'"), the OTHER party is the SUBJECT!
        let primaryRole = direction == .outgoing ? recipientTokens : subjectTokens
        let primaryText = primaryRole.map(\.lower).joined(separator: " ")
        let primaryCanon = Set(primaryRole.map(\.canonical))

        // 1. Explicit relationship in the primary role (subject for incoming, recipient for outgoing)
        if let rel = detectRole(text: primaryText, canonSet: primaryCanon, rawTokens: primaryRole) {
            return rel
        }

        // 2. Real named person in the primary role (e.g., "Emiliana" in "Emiliana, it's been so long since you texted me")
        for tok in primaryRole {
            if let hit = namedContacts.first(where: { $0.lowercased() == tok.lower }) {
                return hit
            }
        }

        // 3. Explicit quoted vocative clues (e.g., `He said, "Son, ..."` + previous line `"Me and my old man"` -> Dad!)
        let quoteLow = line.quotedSpans.first?.text.lowercased() ?? ""
        if direction == .incoming && (quoteLow.hasPrefix("son,") || quoteLow.hasPrefix("son ")) &&
           (line.prevCleanLower.contains("old man") || line.prevCleanLower.contains("dad") || line.prevCleanLower.contains("pops") || line.prevCleanLower.contains("father")) {
            return "Dad"
        }

        // 4. Context from the immediately preceding line (e.g., line N-1: "Me and my old man", line N: "He said...")
        if direction == .incoming && (primaryCanon.contains("he") || primaryCanon.contains("him")) {
            if line.prevCleanLower.contains("old man") || line.prevCleanLower.contains("dad") || line.prevCleanLower.contains("pops") || line.prevCleanLower.contains("father") {
                return "Dad"
            }
            if line.prevCleanLower.contains("bro") || line.prevCleanLower.contains("slime") || line.prevCleanLower.contains("homie") || line.prevCleanLower.contains("brother") {
                return "Bro"
            }
            return defaultMaleContact
        }

        // 5. Plural group subject/recipient ("they told me...", "I told them...")
        if primaryCanon.contains("they") || primaryCanon.contains("them") || primaryCanon.contains("everybody") || primaryCanon.contains("people") || primaryCanon.contains("yall") {
            return "Group Chat"
        }

        // 6. Named person vocatively addressed on this line outside quotes (e.g. "Emiliana, ...")
        let outsideTokens = line.tokens.filter { !$0.isInsideQuote }
        for tok in outsideTokens {
            if let hit = namedContacts.first(where: { $0.lowercased() == tok.lower }) {
                return hit
            }
        }

        // 7. If we are continuing an active conversation thread (e.g. Dad spoke on line 11, then "I said..." on line 12),
        //    ALWAYS preserve the active conversation partner instead of flipping to a random name or the artist!
        if let active = activeThreadSender, !active.isEmpty {
            let isExplicitFemale = primaryCanon.contains("she") || primaryCanon.contains("her") || primaryCanon.contains("girl") || primaryCanon.contains("shawty") || primaryCanon.contains("babe") || primaryCanon.contains("baby")
            let isExplicitMale = primaryCanon.contains("he") || primaryCanon.contains("him") || primaryCanon.contains("bro") || primaryCanon.contains("dad")
            if direction == .outgoing && recipientTokens.isEmpty {
                return active
            }
            if !isExplicitFemale && !isExplicitMale {
                return active
            }
            if isExplicitFemale && !Self.malePool.contains(active) && active != "Dad" && active != "Bro" {
                return active
            }
            if isExplicitMale && (Self.malePool.contains(active) || active == "Dad" || active == "Bro") {
                return active
            }
        }

        // 8. Check non-quoted tokens on the current line (e.g. "Girl, why you keep callin'?" or "Call my phone, baby")
        let nonQuoteCanon = Set(outsideTokens.map(\.canonical))
        let nonQuoteText = outsideTokens.map(\.lower).joined(separator: " ")
        if let rel = detectRole(text: nonQuoteText, canonSet: nonQuoteCanon, rawTokens: outsideTokens) {
            if !(rel == "Bestie" && line.cleanText.lowercased().contains("her bestie")) {
                return rel
            }
        }

        if primaryCanon.contains("she") || primaryCanon.contains("her") || primaryCanon.contains("girl") {
            return defaultFemaleContact
        }
        if primaryCanon.contains("he") || primaryCanon.contains("him") {
            return defaultMaleContact
        }

        return defaultContact
    }

    private func detectRole(text: String, canonSet: Set<String>, rawTokens: [RichToken]) -> String? {
        if text.contains("old man") || canonSet.contains("dad") { return "Dad" }
        if canonSet.contains("mom") { return "Mom ❤️" }
        if canonSet.contains("wifey") || text.contains("my wife") { return "Wifey 💍" }
        if canonSet.contains("ex") { return "Ex 🚩" }
        if canonSet.contains("bestie") || text.contains("best friend") { return "Bestie" }
        if canonSet.contains("sister") { return "Sis" }
        if canonSet.contains("shawty") { return "Shawty" }
        if canonSet.contains("babe") || canonSet.contains("baby") || canonSet.contains("boo") { return "Babe 💕" }
        if canonSet.contains("bro") { return "Bro" }
        if canonSet.contains("lawyer") { return "Lawyer ⚖️" }
        if canonSet.contains("manager") { return "Manager 💼" }
        if canonSet.contains("plug") { return "The Plug 🔌" }
        return nil
    }
}

// MARK: - Stage 2: Grammatical Speech-Act & Dialogue Engine

struct DialogueMatch {
    let bubbles: [String]
    let direction: MessageDirection
    let contact: String
    let isCallComplaint: Bool
    let isReadHint: Bool
    let hasUnclosedQuote: Bool
    let confidence: Double
    let triggerWordIndex: Int
}

struct DialogueThreadState {
    var thread: [ChatBubbleItem] = []
    var contact: String = ""
    var lastMessageLineIndex: Int = -99
    var lastDialogueLineIndex: Int = -99
    var lastDialogueDirection: MessageDirection = .incoming
    var hasUnclosedQuote: Bool = false
}

enum DialogueAnalysisEngine {

    private static let speechVerbs: Set<String> = [
        "say", "said", "says", "saying",
        "tell", "told", "tells", "telling",
        "ask", "asked", "asks", "asking",
        "text", "texted", "texts", "texting",
        "reply", "replied", "replies", "replying",
        "answer", "answered", "answers",
        "whisper", "whispered", "whispering",
        "scream", "screamed", "screaming",
        "holler", "hollered", "hollering",
        "wrote", "write"
    ]

    private static let firstPersonSubjects: Set<String> = ["i", "imma", "finna", "we"]
    private static let femaleSubjects: Set<String> = ["she", "girl", "shawty", "babe", "baby", "wifey", "mom", "sister", "bitch", "ho", "hoe"]
    private static let maleSubjects: Set<String> = ["he", "bro", "dad", "boy", "man", "guy", "nigga"]
    private static let secondPersonSubjects: Set<String> = ["you"]
    private static let pluralSubjects: Set<String> = ["they", "everybody", "everyone", "people", "yall"]

    private static let nonSpeechQuoteVerbs: Set<String> = [
        "named", "name", "called", "titled", "spelled", "spell", "labeled", "tattooed",
        "engraved", "nicknamed", "dubbed", "reads", "read"
    ]

    private static let proverbTopics: Set<String> = [
        "truth", "karma", "money", "time", "love", "life", "god", "devil", "fortune",
        "history", "nature", "hell", "heaven", "nightmares", "dreams", "diamonds", "power"
    ]

    private static let trailingAdlibRegex = try! NSRegularExpression(
        pattern: #"(?:,\s*|\s+)(?:yeah|yea|yuh|uh|uhh|ayy|aye|oh|ooh|woah|whoa|huh|skrrt|what|let's go|lets go|for real|fr)[!.,?\s]*$"#,
        options: [.caseInsensitive]
    )

    // MARK: Primary Dialogue Analysis Entrypoint

    static func analyze(
        scope: SemanticQueryScope,
        cast: TrackCast,
        threadState: DialogueThreadState
    ) -> DialogueMatch? {
        let line = scope.line
        let activeContact: String? = (line.lineIndex - threadState.lastMessageLineIndex <= 5 && !threadState.contact.isEmpty)
            ? threadState.contact
            : nil

        // 0. Hard veto on non-dialogue idioms & proverbs
        if scope.hasSense(.nonTextSpeech) || scope.hasSense(.nonProverbSpeech) {
            return nil
        }

        // 1. Call Complaint ("Girl, why you keep callin'?", "stop calling my phone")
        //    STRICTLY vetoed if Stage 1 detected a naming construction ("quit callin' them breaks celibacy")!
        if !scope.hasSense(.nonPhoneCall), let complaint = detectCallComplaint(scope: scope, cast: cast, activeContact: activeContact) {
            return complaint
        }

        // 2. Grammatical Speech-Act Parser: Subject + [Aux/Adv/Verb] + SpeechVerb + [Recipient] + Payload
        if let speech = parseGrammaticalSpeechAct(scope: scope, cast: cast, activeContact: activeContact) {
            return speech
        }

        // 3. Quotative "be like / was like / 'm like / just to be like" (e.g. `She like, "Fuck it..."`, `Just to be like, "Nigga, you ain't up on this"`)
        if let quotative = parseQuotativeLike(scope: scope, cast: cast, activeContact: activeContact) {
            return quotative
        }

        // 4. Standalone quotation marks WITHOUT explicit speech verb (strictly guarded!)
        if let standalone = parseStandaloneQuote(scope: scope, cast: cast, activeContact: activeContact) {
            return standalone
        }

        // 5. Explicit texting / messaging keywords ("text me", "left on read", "double text", "dm me", "it's been so long since you texted me")
        if let explicit = parseExplicitTexting(scope: scope, cast: cast, activeContact: activeContact) {
            return explicit
        }

        return nil
    }

    // MARK: 1. Call Complaint Detection

    private static let callComplaintPatterns: [String] = [
        "why you keep calling", "why you still calling", "why you keep ringing",
        "why you blowing up", "why she keep calling", "why he keep calling",
        "why they keep calling", "keep calling my phone", "calling me back to back",
        "stop calling my phone", "quit calling my phone", "wont stop calling",
        "not stop calling"
    ]

    private static func detectCallComplaint(
        scope: SemanticQueryScope,
        cast: TrackCast,
        activeContact: String?
    ) -> DialogueMatch? {
        // Also catch "stop calling" / "quit calling" ONLY if NOT followed by a naming construction!
        var hit = scope.matchAnyPhrase(callComplaintPatterns)
        if hit == nil {
            if let stopHit = scope.matchAnyPhrase(["stop calling", "quit calling"]) {
                // Verify "calling" token is NOT part of naming ("quit callin' them breaks celibacy")
                let callTokIdx = stopHit.tokenIndex + 1
                if callTokIdx < scope.tokens.count &&
                   !scope.tokens[callTokIdx].maskedSenses.contains(.nonPhoneCall) &&
                   !LyricLinguisticParser.isNamingConstruction(tokens: scope.tokens, callIndex: callTokIdx) {
                    // Must end clause OR be followed by me/my phone/back/us
                    let nextCanon = callTokIdx + 1 < scope.tokens.count ? scope.tokens[callTokIdx + 1].canonical : ""
                    if nextCanon.isEmpty || ["me", "my", "us", "here", "now", "baby", "girl"].contains(nextCanon) {
                        hit = stopHit
                    }
                }
            }
        }
        guard let complaintHit = hit else { return nil }

        // Extract clean quoted or spoken payload
        let payload: String
        if let q = scope.quotedSpans.first, q.text.split(separator: " ").count >= 3 {
            payload = q.text
        } else {
            // Strip leading "I said," if present
            payload = stripLeadingAttribution(from: scope.cleanText)
        }

        let cleaned = cleanBubbleText(payload)
        guard !cleaned.isEmpty else { return nil }

        let contact = cast.resolveOtherParty(
            subjectTokens: [],
            recipientTokens: scope.tokens.filter { !$0.isInsideQuote },
            direction: .outgoing,
            line: scope.line,
            activeThreadSender: activeContact
        )

        return DialogueMatch(
            bubbles: [cleaned],
            direction: .outgoing,
            contact: contact,
            isCallComplaint: true,
            isReadHint: false,
            hasUnclosedQuote: false,
            confidence: 0.97,
            triggerWordIndex: complaintHit.displayWordIndex
        )
    }

    // MARK: 2. Grammatical Speech-Act Parser

    private static func parseGrammaticalSpeechAct(
        scope: SemanticQueryScope,
        cast: TrackCast,
        activeContact: String?
    ) -> DialogueMatch? {
        let tokens = scope.tokens
        guard tokens.count >= 3 else { return nil }

        for i in 0..<tokens.count {
            let tok = tokens[i]
            // Speech verb MUST be outside quotation marks and NOT negated ("didn't say", "can't vent", "don't tell")
            guard !tok.isInsideQuote, !tok.isNegated else { continue }
            guard speechVerbs.contains(tok.lower) || speechVerbs.contains(tok.canonical) else { continue }

            // Special guard: "write"/"wrote" only counts with "back" ("wrote back")
            if (tok.lower == "write" || tok.lower == "wrote") && (i + 1 >= tokens.count || tokens[i + 1].lower != "back") {
                continue
            }

            // Special guard: "text"/"texted"/"texting" followed by NO speech payload is handled by parseExplicitTexting instead
            let isTextVerb = ["text", "texted", "texts", "texting"].contains(tok.lower) || tok.canonical == "texting"

            // 1. Walk backwards (up to 5 tokens in this clause) to find the grammatical SUBJECT!
            //    Handles: "I'ma tell...", "But I just nod and say...", "Girl, said...", "Lately you say...", "She just text me, like..."
            var subjectTok: RichToken? = nil
            var subjectLocalIdx: Int? = nil
            var subjectSlice: [RichToken] = []
            let lookbackStart = max(0, i - 5)
            for j in stride(from: i - 1, through: lookbackStart, by: -1) {
                let cand = tokens[j]
                if cand.isInsideQuote { break }
                // Stop if we hit a negated auxiliary right before our speech verb ("I didn't say", "don't tell")
                if cand.isNegated {
                    subjectTok = nil
                    subjectLocalIdx = nil
                    break
                }
                let c = cand.canonical
                if firstPersonSubjects.contains(c) || femaleSubjects.contains(c) || maleSubjects.contains(c) || secondPersonSubjects.contains(c) || pluralSubjects.contains(c) {
                    subjectTok = cand
                    subjectLocalIdx = j
                    subjectSlice = Array(tokens[j..<i])
                    break
                }
                // Named person as subject ("Emiliana said...")
                if cast.namedContacts.contains(where: { $0.lowercased() == cand.lower }) {
                    subjectTok = cand
                    subjectLocalIdx = j
                    subjectSlice = Array(tokens[j..<i])
                    break
                }
            }

            // Allow elided-subject "Told her ..." / "Told that girl ..." ONLY at clause start (i <= 1)!
            let isElidedOutgoing: Bool = {
                guard subjectTok == nil, i <= 1, ["told", "asked", "texted"].contains(tok.lower), i + 1 < tokens.count else { return false }
                let nxt = tokens[i + 1].canonical
                return ["her", "him", "them", "that", "my"].contains(nxt)
            }()

            guard subjectTok != nil || isElidedOutgoing else { continue }

            // Reject rhetorical "you know what I'm sayin'" / "when I say this" / "what you said"
            if let subj = subjectTok, let sLocal = subjectLocalIdx {
                let prevBeforeSubj = sLocal > 0 ? tokens[sLocal - 1].lower : ""
                if ["what", "whatever", "how", "when", "if", "since", "because", "as"].contains(prevBeforeSubj) && scope.quotedSpans.isEmpty {
                    // Exception: "Lately you say..." has "lately" (allowed!), "since you texted me" handled by explicit texting
                    continue
                }
                if subj.canonical == "we" && ((i + 1 < tokens.count && tokens[i + 1].lower == "always") || (sLocal + 1 < i && tokens[sLocal + 1].lower == "always")) {
                    continue // "We always say, 'Some other time'" -> habitual/generic!
                }
            }

            // Determine direction: 1st-person subject ("I", "I'ma", "I'm gonna") -> OUTGOING; else -> INCOMING!
            let direction: MessageDirection = {
                if isElidedOutgoing { return .outgoing }
                if let s = subjectTok, firstPersonSubjects.contains(s.canonical) {
                    return .outgoing
                }
                return .incoming
            }()

            // 2. Scan immediately after the speech verb for an optional RECIPIENT ("me", "her", "him", "them", "my slime", "that girl", "to me")
            var payloadStartTokIdx = i + 1
            var recipientTokens: [RichToken] = []
            if payloadStartTokIdx < tokens.count && !tokens[payloadStartTokIdx].isInsideQuote {
                // Skip optional "back" ("texted back", "wrote back") or "to" ("said to me")
                if tokens[payloadStartTokIdx].lower == "back" || tokens[payloadStartTokIdx].lower == "to" {
                    payloadStartTokIdx += 1
                }
                if payloadStartTokIdx < tokens.count && !tokens[payloadStartTokIdx].isInsideQuote {
                    let r0 = tokens[payloadStartTokIdx]
                    let simpleRecipients: Set<String> = ["me", "you", "her", "him", "them", "us"]
                    if simpleRecipients.contains(r0.canonical) {
                        recipientTokens.append(r0)
                        payloadStartTokIdx += 1
                    } else if ["my", "that", "this", "the", "your", "lil", "little"].contains(r0.lower),
                              payloadStartTokIdx + 1 < tokens.count,
                              !tokens[payloadStartTokIdx + 1].isInsideQuote {
                        let r1 = tokens[payloadStartTokIdx + 1]
                        let personNouns: Set<String> = ["girl", "boy", "shawty", "babe", "baby", "mom", "dad", "bro", "wifey", "ex", "bestie", "bitch", "ho", "hoe", "nigga", "man", "woman", "friend", "lawyer", "manager", "plug"]
                        if personNouns.contains(r1.canonical) || personNouns.contains(r1.lower) {
                            recipientTokens = [r0, r1]
                            payloadStartTokIdx += 2
                        }
                    } else if cast.namedContacts.contains(where: { $0.lowercased() == r0.lower }) {
                        recipientTokens = [r0]
                        payloadStartTokIdx += 1
                    }
                }
                // Optional "like" or complementizer "that" right before payload (`She just text me, like, "Oui..."`, `I told that girl that I'm...`)
                if payloadStartTokIdx < tokens.count && !tokens[payloadStartTokIdx].isInsideQuote &&
                   (tokens[payloadStartTokIdx].lower == "like" || tokens[payloadStartTokIdx].lower == "that") {
                    payloadStartTokIdx += 1
                }
            }

            // 3. Extract the speech payload!
            var rawPayload: String? = nil
            var hadQuotes = false
            var unclosedQuote = false

            // Case A: There is a QuotedSpan starting at or shortly after the speech verb!
            if let q = scope.quotedSpans.first(where: { $0.startTokenIndex >= tok.index }) {
                rawPayload = q.text
                hadQuotes = true
                unclosedQuote = q.isUnclosed
            } else if !isTextVerb && payloadStartTokIdx < tokens.count {
                // Case B: Unquoted reported speech right after the speech verb + recipient!
                // Extract the raw substring from cleanText starting at payloadStartTokIdx
                rawPayload = extractTextFromTokenIndex(payloadStartTokIdx, in: scope)
            }

            guard var payload = rawPayload?.trimmingCharacters(in: .whitespacesAndNewlines), !payload.isEmpty else {
                continue
            }

            // Guard against generic proverbs ("They say the truth will set you free", "Some say nightmares...")
            if let s = subjectTok, pluralSubjects.contains(s.canonical), !hadQuotes || subjectSlice.contains(where: { $0.lower == "some" }) {
                let firstContent = payload.lowercased().split(separator: " ").prefix(4).map { String($0).trimmingCharacters(in: CharacterSet.alphanumerics.inverted) }
                if firstContent.contains(where: { proverbTopics.contains($0) }) {
                    continue
                }
            }

            // Reject tiny non-speech tails ("so", "it", "nothing", "goodbye", "too much", "before", "that")
            let nonSpeechTails: Set<String> = ["so", "it", "nothing", "anything", "everything", "too much", "before", "already", "goodbye", "hello", "no", "yes", "this", "that", "what"]
            if nonSpeechTails.contains(payload.lowercased()) { continue }

            // Guard weak unquoted cues so casual narration doesn't falsely trigger Messages
            let isWeakUnquoted: Bool = {
                guard !hadQuotes else { return false }
                let sCanon = subjectTok?.canonical ?? ""
                return (sCanon == "you" || sCanon == "they" || (sCanon == "i" && recipientTokens.first?.canonical == "you"))
            }()

            // Stop unquoted payload before trailing narrative contrast clauses like `, I know that's impossible` or `, and I just think...`
            if !hadQuotes {
                payload = trimNarrativeContinuation(from: payload, direction: direction)
            }

            // Reject bare noun-phrase objects after "ask/asking" ("Shorty keep askin' the date", "asking for money")
            if !hadQuotes && ["ask", "asked", "asks", "asking"].contains(tok.canonical) {
                let pWords = payload.lowercased().split(separator: " ").map(String.init)
                let questionStarters: Set<String> = ["what", "where", "when", "why", "who", "how", "if", "can", "could", "will", "would", "do", "did", "are", "is", "you", "we", "i"]
                if pWords.count <= 3 && !questionStarters.contains(pWords.first ?? "") {
                    continue
                }
            }

            // 4. Split bubbles & run Bidirectional Deictic Perspective Conversion on EACH bubble!
            let subjectCanon = subjectTok?.canonical ?? (isElidedOutgoing ? "i" : "")
            let recipientCanon = recipientTokens.last?.canonical ?? ""
            let rawBubbles = splitIntoBubbles(payload)
            let bubbles: [String] = hadQuotes ? rawBubbles : rawBubbles.map { b in
                cleanBubbleText(convertIndirectToDirect(
                    payload: b,
                    direction: direction,
                    subjectCanon: subjectCanon,
                    recipientCanon: recipientCanon
                ))
            }.filter { !$0.isEmpty }

            let wordCount = bubbles.joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).count
            if !hadQuotes {
                if isWeakUnquoted && wordCount < 4 { continue }
                if wordCount < 2 { continue }
                if subjectCanon == "i" && recipientCanon == "you" && !payload.lowercased().contains("i ") && !payload.lowercased().contains("you") && wordCount < 4 {
                    continue
                }
            }

            guard !bubbles.isEmpty else { continue }

            let contact = cast.resolveOtherParty(
                subjectTokens: subjectSlice,
                recipientTokens: recipientTokens,
                direction: direction,
                line: scope.line,
                activeThreadSender: activeContact
            )

            let triggerIdx: Int = {
                if hadQuotes, let q = scope.quotedSpans.first(where: { $0.startTokenIndex >= tok.index }),
                   q.startTokenIndex < scope.line.tokens.count {
                    return scope.line.tokens[q.startTokenIndex].displayWordIndex
                }
                if payloadStartTokIdx < tokens.count {
                    return tokens[payloadStartTokIdx].displayWordIndex
                }
                return tok.displayWordIndex
            }()

            let conf = hadQuotes ? 0.96 : (isWeakUnquoted ? 0.89 : 0.93)
            return DialogueMatch(
                bubbles: bubbles,
                direction: direction,
                contact: contact,
                isCallComplaint: false,
                isReadHint: false,
                hasUnclosedQuote: unclosedQuote,
                confidence: conf,
                triggerWordIndex: triggerIdx
            )
        }

        return nil
    }

    // MARK: 3. Quotative "be like / was like / 'm like / she like"

    private static func parseQuotativeLike(
        scope: SemanticQueryScope,
        cast: TrackCast,
        activeContact: String?
    ) -> DialogueMatch? {
        guard let q = scope.quotedSpans.first else { return nil }
        let prefixTokens = scope.tokens.filter { $0.index < q.startTokenIndex }
        guard let lastPrefix = prefixTokens.last, lastPrefix.lower == "like" else { return nil }

        // Determine subject before "like"
        var direction: MessageDirection = .incoming
        var subjectSlice: [RichToken] = []
        let lookStart = max(0, prefixTokens.count - 5)
        for idx in stride(from: prefixTokens.count - 1, through: lookStart, by: -1) {
            let c = prefixTokens[idx].canonical
            if firstPersonSubjects.contains(c) {
                direction = .outgoing
                subjectSlice = Array(prefixTokens[idx...])
                break
            } else if femaleSubjects.contains(c) || maleSubjects.contains(c) || pluralSubjects.contains(c) || secondPersonSubjects.contains(c) {
                direction = .incoming
                subjectSlice = Array(prefixTokens[idx...])
                break
            }
        }
        // "just to be like, \"...\"" with no she/he/they before it -> outgoing (artist speaking!)
        if subjectSlice.isEmpty && scope.matchPhrase("just to be like") != nil {
            direction = .outgoing
        }

        let bubbles = splitIntoBubbles(q.text)
        guard !bubbles.isEmpty else { return nil }
        let contact = cast.resolveOtherParty(
            subjectTokens: subjectSlice,
            recipientTokens: [],
            direction: direction,
            line: scope.line,
            activeThreadSender: activeContact
        )
        let trigIdx = q.startTokenIndex < scope.line.tokens.count ? scope.line.tokens[q.startTokenIndex].displayWordIndex : scope.wordOffset
        return DialogueMatch(
            bubbles: bubbles,
            direction: direction,
            contact: contact,
            isCallComplaint: false,
            isReadHint: false,
            hasUnclosedQuote: q.isUnclosed,
            confidence: 0.94,
            triggerWordIndex: trigIdx
        )
    }

    // MARK: 4. Standalone Quote Without Explicit Speech Verb

    private static func parseStandaloneQuote(
        scope: SemanticQueryScope,
        cast: TrackCast,
        activeContact: String?
    ) -> DialogueMatch? {
        guard let q = scope.quotedSpans.first else { return nil }
        // Require genuine conversational phrase (>= 2 words) for standalone quotes!
        guard q.text.split(whereSeparator: { $0.isWhitespace }).count >= 2 else { return nil }

        // Veto naming/labeling verbs before the quote ("so she named her daughter, \"Alexus\"")
        let prefixTokens = scope.tokens.filter { $0.index < q.startTokenIndex }
        if prefixTokens.contains(where: { nonSpeechQuoteVerbs.contains($0.lower) || nonSpeechQuoteVerbs.contains($0.lemma) }) {
            return nil
        }

        // Veto Siri/Alexa quotes (handled by Siri evaluator!)
        if scope.lower.contains("siri") || scope.lower.contains("alexa") { return nil }

        // Check if preceding clause belongs to first-person speaker
        let hasFirstPerson = prefixTokens.contains { firstPersonSubjects.contains($0.canonical) }
        let hasThirdPerson = prefixTokens.contains { femaleSubjects.contains($0.canonical) || maleSubjects.contains($0.canonical) || pluralSubjects.contains($0.canonical) }
        let direction: MessageDirection = (hasFirstPerson && !hasThirdPerson) ? .outgoing : .incoming

        let bubbles = splitIntoBubbles(q.text)
        guard !bubbles.isEmpty else { return nil }

        let contact = cast.resolveOtherParty(
            subjectTokens: prefixTokens,
            recipientTokens: [],
            direction: direction,
            line: scope.line,
            activeThreadSender: activeContact
        )
        let trigIdx = q.startTokenIndex < scope.line.tokens.count ? scope.line.tokens[q.startTokenIndex].displayWordIndex : scope.wordOffset
        return DialogueMatch(
            bubbles: bubbles,
            direction: direction,
            contact: contact,
            isCallComplaint: false,
            isReadHint: false,
            hasUnclosedQuote: q.isUnclosed,
            confidence: 0.87,
            triggerWordIndex: trigIdx
        )
    }

    // MARK: 5. Explicit Texting / Messaging Cues

    private static let explicitTextPhrases: [String] = [
        "text me", "text you", "texted me", "texted you", "texting me", "texting you",
        "hit me up", "hmu", "double text", "read receipt", "on read", "left me on read",
        "leave on read", "left on read", "new message", "sent a text", "dm me", "in my dm",
        "no reply", "group chat", "green bubble", "blue bubble", "read your message",
        "typing a paragraph", "since you texted me", "text back", "texted back"
    ]

    private static let explicitTextWords: [String] = [
        "imessage", "ghosted"
    ]

    private static func parseExplicitTexting(
        scope: SemanticQueryScope,
        cast: TrackCast,
        activeContact: String?
    ) -> DialogueMatch? {
        // Veto negated texting ("I can't vent to you through no text message and reply")
        let hit = scope.matchAnyPhrase(explicitTextPhrases, allowNegated: false)
            ?? scope.matchAnyWord(explicitTextWords, allowNegated: false)
        guard let matched = hit else { return nil }

        let isOutgoing = scope.matchAnyPhrase(["text you", "texted you", "texting you", "sent a text", "typing a paragraph", "imma text", "gonna text", "double text", "text back", "texted back", "leave you on read", "left you on read", "leave her on read", "left her on read"]) != nil
        let isRead = scope.matchAnyPhrase(["on read", "no reply", "read receipt"]) != nil || scope.matchWord("ghosted") != nil
        let direction: MessageDirection = isOutgoing ? .outgoing : .incoming

        let contact = cast.resolveOtherParty(
            subjectTokens: scope.tokens.filter { !$0.isInsideQuote },
            recipientTokens: scope.tokens.filter { !$0.isInsideQuote },
            direction: direction,
            line: scope.line,
            activeThreadSender: activeContact
        )

        let body: String
        if scope.matchPhrase("double text") != nil {
            return DialogueMatch(
                bubbles: ["Hey you up?", "Just checking in"],
                direction: .outgoing,
                contact: contact,
                isCallComplaint: false,
                isReadHint: isRead,
                hasUnclosedQuote: false,
                confidence: 0.88,
                triggerWordIndex: matched.displayWordIndex
            )
        } else if scope.matchPhrase("since you texted me") != nil {
            body = "Long time no talk"
        } else if isRead {
            body = "Read · no reply"
        } else {
            body = cleanBubbleText(KeyPhraseDistiller.distill(scope: scope, around: ["text", "texted", "texting", "message", "dm", "reply", "chat"], maxWords: 4, fallback: "New message"))
        }

        return DialogueMatch(
            bubbles: [body],
            direction: direction,
            contact: contact,
            isCallComplaint: false,
            isReadHint: isRead,
            hasUnclosedQuote: false,
            confidence: 0.86,
            triggerWordIndex: matched.displayWordIndex
        )
    }

    // MARK: Multi-Line Continuation Detector

    static func isContinuationLine(_ cleanText: String, previousBubbleText: String) -> Bool {
        let trimmed = LyricLinguisticParser.normalizeQuotes(cleanText).trimmingCharacters(in: .whitespacesAndNewlines)
        let low = trimmed.lowercased()
        let strippedLead = low.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))

        // 1. Closing quote finishing previous line's open quote
        if trimmed.hasSuffix("\"") && !trimmed.hasPrefix("\"") && trimmed.filter({ $0 == "\"" }).count == 1 {
            return true
        }

        // 2. Direct conversational continuation ("'Cause I know that you still ballin'")
        let directStarters = ["'cause i ", "cause i ", "cuz i ", "because i "]
        if directStarters.contains(where: { low.hasPrefix($0) || strippedLead.hasPrefix($0) }) &&
           (low.contains(" you") || low.contains(" your") || low.contains(" ya ")) {
            return true
        }

        // 3. Continuing a 3rd-person complaint ("He keeps on playin' games" -> "And his lovin' ain't the same")
        let prevLow = previousBubbleText.lowercased()
        if prevLow.hasPrefix("he ") || prevLow.contains(" he ") || prevLow.contains(" his ") {
            let thirdPersonCont = ["and his ", "and he ", "'cause he ", "cause he ", "'cause his ", "cause his ", "but he ", "but his "]
            if thirdPersonCont.contains(where: { low.hasPrefix($0) || strippedLead.hasPrefix($0) }) {
                return true
            }
        }

        return false
    }

    // MARK: Bidirectional Indirect-to-Direct Perspective Shifter

    private static func convertIndirectToDirect(
        payload: String,
        direction: MessageDirection,
        subjectCanon: String,
        recipientCanon: String
    ) -> String {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        let low = trimmed.lowercased()
        var result = trimmed

        if direction == .outgoing {
            // Case 1: Infinitive imperative ("I tell her to take a picture" -> "Take a picture")
            if low.hasPrefix("to ") && trimmed.split(separator: " ").count >= 3 {
                return String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            }
            // Case 2: Outgoing talking about recipient in 3rd-person ("I told her she a superstar" -> "You're a superstar")
            let targetIsFemale = ["her", "girl", "shawty", "babe", "baby", "wifey", "bitch"].contains(recipientCanon)
            let targetIsMale = ["him", "bro", "dad", "boy", "man"].contains(recipientCanon)
            if targetIsFemale {
                let rules: [(String, String)] = [
                    ("she's ", "You're "), ("shes ", "You're "), ("she is ", "You're "),
                    ("she a ", "You're a "), ("she an ", "You're an "), ("she the ", "You're the "),
                    ("she so ", "You're so "), ("she too ", "You're too "), ("she my ", "You're my "),
                    ("she pretty", "You're pretty"), ("she fine", "You're fine"), ("she bad", "You're bad"),
                    ("she got ", "You got "), ("she need ", "You need "), ("she can ", "You can "),
                    ("she look ", "You look "), ("she looks ", "You look ")
                ]
                for (from, to) in rules where low.hasPrefix(from) {
                    return to + String(trimmed.dropFirst(from.count))
                }
            } else if targetIsMale {
                let rules: [(String, String)] = [
                    ("he's ", "You're "), ("hes ", "You're "), ("he is ", "You're "),
                    ("he a ", "You're a "), ("he the ", "You're the "), ("he got ", "You got "),
                    ("he need ", "You need "), ("he can ", "You can ")
                ]
                for (from, to) in rules where low.hasPrefix(from) {
                    return to + String(trimmed.dropFirst(from.count))
                }
            }
            return result
        }

        // INCOMING speech conversion
        // Strip leading infinitive "to " on commands ("told me to speed it up" -> "Speed it up")
        if low.hasPrefix("to ") && trimmed.split(separator: " ").count >= 3 {
            return String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }
        var convertedSelf = false
        if femaleSubjects.contains(subjectCanon) {
            let rules: [(String, String)] = [
                ("she's ", "I'm "), ("shes ", "I'm "), ("she is ", "I'm "),
                ("she a ", "I'm a "), ("she an ", "I'm an "), ("she the ", "I'm the "),
                ("she in ", "I'm in "), ("she on ", "I'm on "), ("she at ", "I'm at "),
                ("she so ", "I'm so "), ("she too ", "I'm too "), ("she not ", "I'm not "),
                ("she ready", "I'm ready"), ("she tired", "I'm tired"), ("she lonely", "I'm lonely"),
                ("she single", "I'm single"), ("she sorry", "I'm sorry"), ("she done", "I'm done"),
                ("she comin", "I'm comin"), ("she coming", "I'm coming"),
                ("she leavin", "I'm leavin"), ("she leaving", "I'm leaving"),
                ("she wants ", "I want "), ("she want ", "I want "), ("she wanna ", "I wanna "),
                ("she needs ", "I need "), ("she need ", "I need "),
                ("she loves ", "I love "), ("she love ", "I love "),
                ("she misses ", "I miss "), ("she miss ", "I miss "),
                ("she hates ", "I hate "), ("she hate ", "I hate "),
                ("she likes ", "I like "), ("she like ", "I like "),
                ("she got ", "I got "), ("she gotta ", "I gotta "), ("she has ", "I have "),
                ("she can't ", "I can't "), ("she cant ", "I can't "), ("she can ", "I can "),
                ("she don't ", "I don't "), ("she dont ", "I don't "), ("she doesn't ", "I don't "),
                ("she didn't ", "I didn't "), ("she didnt ", "I didn't "),
                ("she ain't ", "I ain't "), ("she aint ", "I ain't "),
                ("she won't ", "I won't "), ("she wont ", "I won't "),
                ("she been ", "I been "), ("she was ", "I was "), ("she had ", "I had "), ("she never ", "I never "),
                ("her bestie ", "My bestie "), ("her friend ", "My friend "), ("her mom ", "My mom "),
                ("her heart ", "My heart "), ("her phone ", "My phone "), ("her car ", "My car ")
            ]
            for (from, to) in rules where low.hasPrefix(from) {
                result = to + String(trimmed.dropFirst(from.count))
                convertedSelf = true
                break
            }
        } else if maleSubjects.contains(subjectCanon) {
            let rules: [(String, String)] = [
                ("he's ", "I'm "), ("hes ", "I'm "), ("he is ", "I'm "),
                ("he a ", "I'm a "), ("he an ", "I'm an "), ("he the ", "I'm the "),
                ("he in ", "I'm in "), ("he on ", "I'm on "), ("he at ", "I'm at "),
                ("he wants ", "I want "), ("he want ", "I want "), ("he wanna ", "I wanna "),
                ("he needs ", "I need "), ("he need ", "I need "),
                ("he loves ", "I love "), ("he love ", "I love "),
                ("he misses ", "I miss "), ("he miss ", "I miss "),
                ("he got ", "I got "), ("he gotta ", "I gotta "),
                ("he can't ", "I can't "), ("he don't ", "I don't "), ("he ain't ", "I ain't "),
                ("he been ", "I been "), ("he was ", "I was "), ("he never ", "I never ")
            ]
            for (from, to) in rules where low.hasPrefix(from) {
                result = to + String(trimmed.dropFirst(from.count))
                convertedSelf = true
                break
            }
        } else if pluralSubjects.contains(subjectCanon) || secondPersonSubjects.contains(subjectCanon) {
            // "They tell me I switched up" -> "You switched up"
            // "You say what my work means to me..." -> "Your work..."
            if low.hasPrefix("i ") || low.hasPrefix("i'm ") || low.hasPrefix("im ") || low.hasPrefix("i've ") {
                result = result
                    .replacingOccurrences(of: #"(?i)^i'm\b"#, with: "You're", options: .regularExpression)
                    .replacingOccurrences(of: #"(?i)^im\b"#, with: "You're", options: .regularExpression)
                    .replacingOccurrences(of: #"(?i)^i've\b"#, with: "You've", options: .regularExpression)
                    .replacingOccurrences(of: #"(?i)^i\b"#, with: "You", options: .regularExpression)
                return result
            }
            if pluralSubjects.contains(subjectCanon) {
                let rules: [(String, String)] = [
                    ("they're ", "We're "), ("theyre ", "We're "), ("they are ", "We're "),
                    ("they got ", "We got "), ("they want ", "We want "), ("they need ", "We need "),
                    ("they can't ", "We can't "), ("they don't ", "We don't "), ("they ain't ", "We ain't ")
                ]
                for (from, to) in rules where low.hasPrefix(from) {
                    result = to + String(trimmed.dropFirst(from.count))
                    convertedSelf = true
                    break
                }
            }
        }

        if convertedSelf {
            result = result
                .replacingOccurrences(of: #"(?i)\bme\b"#, with: "you", options: .regularExpression)
                .replacingOccurrences(of: #"(?i)\bmy\b"#, with: "your", options: .regularExpression)
        }

        return result
    }

    // MARK: Bubble Splitting & Text Cleanup

    static func splitIntoBubbles(_ payload: String) -> [String] {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let keepRightDividers: [(needle: String, prefix: String)] = [
            (", 'cause ", "Cause "), (", cause ", "Cause "), (", cuz ", "Cause "),
            (", because ", "Because "), (" 'cause ", "Cause "), (" cause ", "Cause "),
            (" because ", "Because "), (", and then ", "And then "),
            (", so ", "So "), (", but ", "But "), (", then ", "Then ")
        ]

        let low = trimmed.lowercased()
        for div in keepRightDividers {
            if let r = low.range(of: div.needle) {
                let left = String(trimmed[..<r.lowerBound])
                let right = div.prefix + String(trimmed[r.upperBound...])
                if left.split(separator: " ").count >= 2 && right.split(separator: " ").count >= 2 {
                    let b1 = cleanBubbleText(left)
                    let b2 = cleanBubbleText(right)
                    if !b1.isEmpty && !b2.isEmpty { return [b1, b2] }
                }
            }
        }

        for sep in ["? ", "! ", "; "] {
            if let r = trimmed.range(of: sep) {
                let keepPunct = sep == "; " ? "" : String(sep.prefix(1))
                let left = String(trimmed[..<r.lowerBound]) + keepPunct
                let right = String(trimmed[r.upperBound...])
                if left.split(separator: " ").count >= 2 && right.split(separator: " ").count >= 2 {
                    let b1 = cleanBubbleText(left)
                    let b2 = cleanBubbleText(right)
                    if !b1.isEmpty && !b2.isEmpty { return [b1, b2] }
                }
            }
        }

        if let r = trimmed.range(of: ", ") {
            let left = String(trimmed[..<r.lowerBound])
            let right = String(trimmed[r.upperBound...])
            if left.split(separator: " ").count >= 3 && right.split(separator: " ").count >= 3 {
                let b1 = cleanBubbleText(left)
                let b2 = cleanBubbleText(right)
                if !b1.isEmpty && !b2.isEmpty { return [b1, b2] }
            }
        }

        let single = cleanBubbleText(trimmed)
        return single.isEmpty ? [] : [single]
    }

    static func cleanBubbleText(_ text: String, maxChars: Int = 38) -> String {
        var s = LyricLinguisticParser.normalizeQuotes(text)
            .replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ",;:—–-"))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let range = NSRange(s.startIndex..., in: s)
        let candidate = trailingAdlibRegex.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ",;:"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.split(separator: " ").count >= 2 {
            s = candidate
        }

        if s.lowercased().hasPrefix("'cause ") {
            s = "Cause " + s.dropFirst(7)
        } else if s.lowercased().hasPrefix("'cuz ") {
            s = "Cause " + s.dropFirst(5)
        } else if s.hasPrefix("'") {
            s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
        }

        if s.hasSuffix("''") {
            s = String(s.dropLast(2))
        } else if s.hasSuffix("'") && !s.lowercased().hasSuffix("in'") {
            s = String(s.dropLast())
        }

        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }

        if s.count > maxChars {
            let prefix = String(s.prefix(maxChars - 1))
            if let lastSpace = prefix.lastIndex(of: " "),
               lastSpace > (prefix.index(prefix.startIndex, offsetBy: 12, limitedBy: prefix.endIndex) ?? prefix.startIndex) {
                s = String(prefix[..<lastSpace]).trimmingCharacters(in: .whitespaces) + "…"
            } else {
                s = prefix.trimmingCharacters(in: .whitespaces) + "…"
            }
        }

        return s.prefix(1).uppercased() + s.dropFirst()
    }

    static func cleanContinuationText(_ cleanText: String) -> String {
        let norm = LyricLinguisticParser.normalizeQuotes(cleanText)
        var out = norm.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.hasPrefix("\"") { out.removeFirst() }
        if out.hasSuffix("\"") { out.removeLast() }
        return cleanBubbleText(out)
    }

    // MARK: Internal Text Slicing Helpers

    private static func extractTextFromTokenIndex(_ startIdx: Int, in scope: SemanticQueryScope) -> String? {
        guard startIdx < scope.tokens.count else { return nil }
        let startRaw = scope.tokens[startIdx].raw
        let clean = scope.cleanText
        // Find the occurrence of startRaw roughly proportional to startIdx
        var searchStart = clean.startIndex
        if startIdx > 0 {
            let prevRaw = scope.tokens[startIdx - 1].raw
            if let r = clean.range(of: prevRaw, options: .caseInsensitive) {
                searchStart = r.upperBound
            }
        }
        if let r = clean[searchStart...].range(of: startRaw, options: .caseInsensitive) {
            return String(clean[r.lowerBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return scope.tokens[startIdx...].map(\.raw).joined(separator: " ")
    }

    private static func trimNarrativeContinuation(from payload: String, direction: MessageDirection) -> String {
        let low = payload.lowercased()
        let narrativeBreaks = [
            ", i know ", ", i just ", ", and i just ", ", now she ", ", now he ",
            ", i tell her ", ", i told her ", ", but i ", ", so i "
        ]
        for brk in narrativeBreaks {
            if let r = low.range(of: brk) {
                let left = String(payload[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if left.split(separator: " ").count >= 2 {
                    return left
                }
            }
        }
        return payload
    }

    private static func stripLeadingAttribution(from text: String) -> String {
        let low = text.lowercased()
        let prefixes = ["i said,", "i said ", "she said,", "she said ", "he said,", "he said "]
        for p in prefixes where low.hasPrefix(p) {
            return String(text.dropFirst(p.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }
}
