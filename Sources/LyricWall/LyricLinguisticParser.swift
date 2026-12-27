import Foundation
import NaturalLanguage

// MARK: - Semantic Sense Tags (Used by Idiom Masker & Disambiguator)

enum SemanticSense: String, Hashable {
    case nonPhoneCall       // "call me selfish", "quit callin' it celibacy", "call it quits"
    case nonHotelCheck      // "check out how she walk", "check it out"
    case nonSneakerGotEm    // "got 'em in a trance", "go get 'em"
    case nonCasinoAllIn     // "all in her...", "all in Miami"
    case nonSocialBlock     // "down the block", "try to block me" (physical), "block me from my blessing"
    case nonWeatherCold     // "cold heart", "cold world", "ice on my wrist", "make it rain"
    case nonRomanticLove    // "love my pistol", "kiss a double cup", "love it here", "love to see"
    case nonMoneyBroke      // "broke bread", "broke down", "broke up", "broke my heart"
    case nonMoneyPay        // "pay attention", "pay respect", "pay no mind", "don't pay well"
    case nonGameBetter      // "get better than that", "know better than", "play with my heart", "playing games"
    case nonSleepIdiom      // "sleep on me", "slept on us", "thought they had me in a deep sleep"
    case nonAlarmWake       // "woke up and got rich", "woke up like this" (casual narrative, not alarm)
    case nonFlightCity      // city mention without air-travel verb
    case nonFlashlightLaser // weapon laser sight ("FN loaded with a laser", "red dot")
    case nonHelicopterGun   // "chopper" with weapon/shooting context
    case nonConsoleSwitch   // "switch" with weapon/clip context
    case nonJewelryPlaque   // "platinum plaque", "diamond plaque", "went platinum"
    case nonSafariTab       // "open a tab" at a bar
    case nonBasketballShoe  // "Jordans" as sneakers, not basketball
    case nonProverbSpeech   // "some say", "they say the truth", "they say karma", "we always say"
    case nonTextSpeech      // "easier said", "like I said", "know what I'm sayin'", "named her daughter"
    case weaponContext      // clause has firearm / violence context
    case moneySlang         // "make it rain", "blue hundreds", "50 thou", "a milli", "dead presidents"
    case sharedMealIdiom    // "broke bread", "break bread"
    case jewelryFreeze      // "diamonds on froze", "wrist frozen", "ice on my neck"
}

// MARK: - Rich Parsed Linguistic Structures

struct RichToken {
    let index: Int              // Index within this parsed text
    let displayWordIndex: Int   // Aligned index in original line's displayWords (for exact word-timed triggers!)
    let raw: String
    let lower: String           // Alphanumeric lowercased token
    let canonical: String       // Slang & contraction normalized canonical form
    let lemma: String           // NLTagger lemma (or normalized fallback)
    let pos: NLTag?
    let isNegated: Bool         // Inside active negation scope ("not", "don't", "never", "ain't", "no", "can't")
    let isInsideQuote: Bool     // Inside "..." quotation span
    let maskedSenses: Set<SemanticSense>
}

struct QuotedSpan {
    let text: String
    let startCharOffset: Int
    let endCharOffset: Int
    let startTokenIndex: Int
    let endTokenIndex: Int
    let isUnclosed: Bool
    let isDoubleQuote: Bool
    let prefixText: String      // Text immediately preceding this quote
}

struct ExtractedAmount {
    let numericValue: Double
    let displayAmount: String
    let displayBalance: String
    let wordIndex: Int
    let isExplicitMoney: Bool
}

struct ParsedClauseSlice {
    let text: String
    let cleanText: String
    let wordOffset: Int
    let tokens: [RichToken]
    let tokenRange: Range<Int>
    let hasWeaponContext: Bool
    let maskedSenses: Set<SemanticSense>
    let idiomOverrides: [IdiomHit]
}

struct IdiomHit {
    let sense: SemanticSense
    let startTokenIndex: Int
    let endTokenIndex: Int
    let displayWordIndex: Int
    let matchedPhrase: String
}

struct ParsedLyricLine {
    let line: LyricLine
    let lineIndex: Int
    let rawText: String
    let cleanText: String           // Parenthetical ad-libs removed
    let normalizedQuotesText: String
    let displayWords: [String]
    let displayWordsLower: [String]
    let timedWords: [LyricTimedWord]
    let tokens: [RichToken]
    let clauses: [ParsedClauseSlice]
    let quotedSpans: [QuotedSpan]
    let idiomHits: [IdiomHit]
    let maskedSenses: Set<SemanticSense>
    let hasWeaponContext: Bool
    let firstNumber: Int?
    let extractedAmount: ExtractedAmount?
    let artist: String
    let trackTitle: String
    let prevRawText: String
    let prevCleanLower: String

    // Fast lookup sets (only non-masked/active tokens available via helpers)
    let lowerSet: Set<String>
    let canonicalSet: Set<String>
    let lemmaSet: Set<String>
}

// MARK: - Clause / Line Match View (Exact Word-Boundary Sequence Matching!)

struct SemanticQueryScope {
    let line: ParsedLyricLine
    let text: String
    let cleanText: String
    let lower: String
    let wordOffset: Int
    let tokens: [RichToken]
    let maskedSenses: Set<SemanticSense>
    let hasWeaponContext: Bool
    let idiomHits: [IdiomHit]
    let quotedSpans: [QuotedSpan]

    let lowerSet: Set<String>
    let canonicalSet: Set<String>
    let lemmaSet: Set<String>

    init(fullLine: ParsedLyricLine) {
        self.line = fullLine
        self.text = fullLine.rawText
        self.cleanText = fullLine.cleanText
        self.lower = fullLine.cleanText.lowercased()
        self.wordOffset = 0
        self.tokens = fullLine.tokens
        self.maskedSenses = fullLine.maskedSenses
        self.hasWeaponContext = fullLine.hasWeaponContext
        self.idiomHits = fullLine.idiomHits
        self.quotedSpans = fullLine.quotedSpans
        self.lowerSet = fullLine.lowerSet
        self.canonicalSet = fullLine.canonicalSet
        self.lemmaSet = fullLine.lemmaSet
    }

    init(line: ParsedLyricLine, clause: ParsedClauseSlice) {
        self.line = line
        self.text = clause.text
        self.cleanText = clause.cleanText
        self.lower = clause.cleanText.lowercased()
        self.wordOffset = clause.wordOffset
        self.tokens = clause.tokens
        self.maskedSenses = clause.maskedSenses
        self.hasWeaponContext = clause.hasWeaponContext
        self.idiomHits = clause.idiomOverrides
        // Filter quotes overlapping this clause
        self.quotedSpans = line.quotedSpans.filter { q in
            q.startTokenIndex < clause.tokenRange.upperBound && q.endTokenIndex >= clause.tokenRange.lowerBound
        }
        self.lowerSet = Set(clause.tokens.map(\.lower))
        self.canonicalSet = Set(clause.tokens.map(\.canonical))
        self.lemmaSet = Set(clause.tokens.map(\.lemma))
    }

    struct TokenHit {
        let tokenIndex: Int
        let displayWordIndex: Int
        let isNegated: Bool
        let matchedText: String
    }

    /// Exact token-boundary sequence match on pre-tokenized words! Zero allocations at query time!
    func matchTokens(_ parts: [String], rawPhrase: String = "", allowNegated: Bool = true) -> TokenHit? {
        guard !parts.isEmpty, parts.count <= tokens.count else { return nil }

        // Fast reject on first token
        let first = parts[0]
        if !lowerSet.contains(first) && !canonicalSet.contains(first) && !lemmaSet.contains(first) {
            return nil
        }

        let limit = tokens.count - parts.count
        for i in 0...limit {
            var matched = true
            var anyNeg = false
            for j in 0..<parts.count {
                let tok = tokens[i + j]
                let p = parts[j]
                if tok.lower != p && tok.canonical != p && tok.lemma != p {
                    matched = false
                    break
                }
                if tok.isNegated { anyNeg = true }
            }
            if matched {
                if !allowNegated && anyNeg { continue }
                return TokenHit(
                    tokenIndex: i,
                    displayWordIndex: tokens[i].displayWordIndex,
                    isNegated: anyNeg,
                    matchedText: rawPhrase.isEmpty ? parts.joined(separator: " ") : rawPhrase
                )
            }
        }
        return nil
    }

    /// Exact token-boundary sequence match! NEVER matches substrings inside unrelated words (e.g. "swish" will NEVER match "swisher"!).
    func matchPhrase(_ phrase: String, allowNegated: Bool = true) -> TokenHit? {
        let parts = LyricLinguisticParser.tokenizeQueryPhrase(phrase)
        return matchTokens(parts, rawPhrase: phrase, allowNegated: allowNegated)
    }

    func matchAnyPhrase(_ phrases: [String], allowNegated: Bool = true) -> TokenHit? {
        var best: TokenHit? = nil
        for p in phrases {
            if let hit = matchPhrase(p, allowNegated: allowNegated) {
                if best == nil || hit.displayWordIndex < best!.displayWordIndex {
                    best = hit
                }
            }
        }
        return best
    }

    /// Exact word match with optional POS constraint & negation check!
    func matchWord(
        _ word: String,
        requiredPOS: Set<NLTag>? = nil,
        allowNegated: Bool = true,
        excludingSense: SemanticSense? = nil
    ) -> TokenHit? {
        guard lowerSet.contains(word) || canonicalSet.contains(word) || lemmaSet.contains(word) else { return nil }
        for (i, tok) in tokens.enumerated() {
            guard tok.lower == word || tok.canonical == word || tok.lemma == word else { continue }
            if !allowNegated && tok.isNegated { continue }
            if let sense = excludingSense, tok.maskedSenses.contains(sense) { continue }
            if let req = requiredPOS, let pos = tok.pos, !req.contains(pos) { continue }
            return TokenHit(tokenIndex: i, displayWordIndex: tok.displayWordIndex, isNegated: tok.isNegated, matchedText: tok.raw)
        }
        return nil
    }

    func matchAnyWord(
        _ words: [String],
        requiredPOS: Set<NLTag>? = nil,
        allowNegated: Bool = true,
        excludingSense: SemanticSense? = nil
    ) -> TokenHit? {
        var best: TokenHit? = nil
        for w in words {
            if let hit = matchWord(w, requiredPOS: requiredPOS, allowNegated: allowNegated, excludingSense: excludingSense) {
                if best == nil || hit.displayWordIndex < best!.displayWordIndex {
                    best = hit
                }
            }
        }
        return best
    }

    func hasSense(_ sense: SemanticSense) -> Bool {
        maskedSenses.contains(sense)
    }

    /// Returns content tokens (nouns, verbs, adjectives) suitable for semantic embedding similarity!
    var contentWords: [String] {
        var out: [String] = []
        out.reserveCapacity(tokens.count)
        for tok in tokens {
            if tok.isNegated { continue }
            let w = tok.canonical
            if w.count < 3 || LyricLinguisticParser.stopWords.contains(w) { continue }
            out.append(w)
        }
        return out
    }
}

// MARK: - Stage 1: Linguistic Parser, Slang Dictionary & Idiom Masker

enum LyricLinguisticParser {

    // MARK: Slang & Canonical Normalization Lexicon (Hip-Hop / R&B / Pop / Rock / Country)

    static let slangCanonicalMap: [String: String] = [
        // G-dropping & lyric verb contractions
        "callin": "calling", "textin": "texting", "speedin": "speeding", "pullin": "pulling",
        "ballin": "balling", "drippin": "dripping", "sippin": "sipping", "pourin": "pouring",
        "cryin": "crying", "flyin": "flying", "drivin": "driving", "rollin": "rolling",
        "runnin": "running", "walkin": "walking", "shoppin": "shopping", "spendin": "spending",
        "talkin": "talking", "tellin": "telling", "sayin": "saying", "playin": "playing",
        "missin": "missing", "lovin": "loving", "kissin": "kissing", "slidin": "sliding",
        "ridin": "riding", "swervin": "swerving", "flexin": "flexing", "schemin": "scheming",
        "dreamin": "dreaming", "sleepin": "sleeping", "breathin": "breathing", "screamin": "screaming",
        "ringin": "ringing", "blowin": "blowing", "chillin": "chilling", "killin": "killing",
        "feelin": "feeling", "thinkin": "thinking", "lookin": "looking", "waitin": "waiting",
        "comin": "coming", "leavin": "leaving", "goin": "going", "doin": "doing",
        "gettin": "getting", "makin": "making", "takin": "taking", "givin": "giving",
        "movin": "moving", "losin": "losing", "findin": "finding", "tryin": "trying",
        "dyin": "dying", "lyin": "lying", "buyin": "buying", "payin": "paying",
        "stayin": "staying", "prayin": "praying", "dancin": "dancing", "singin": "singing",
        "shinin": "shining", "rainin": "raining", "snowin": "snowing", "burnin": "burning",
        "smokin": "smoking", "drinkin": "drinking", "eatin": "eating", "workin": "working",
        "fightin": "fighting", "shootin": "shooting", "trappin": "trapping", "poppin": "popping",
        "rockin": "rocking", "droppin": "dropping", "stoppin": "stopping", "hoppin": "hopping",
        "pickin": "picking", "checkn": "checking", "checkin": "checking", "bookin": "booking",
        "texted": "texted", "called": "called", "fucked": "fucked", "fuckin": "fucking",
        "scannin": "scanning", "countin": "counting", "spittin": "spitting", "hollerin": "hollering",
        "askn": "asking", "askin": "asking", "turnin": "turning", "starin": "staring",
        "chasin": "chasing", "racin": "racing", "driftin": "drifting", "cruisin": "cruising",
        "zoomin": "zooming", "parkin": "parking", "flashing": "flashing", "flashin": "flashing",
        "watchin": "watching", "scrollin": "scrolling", "postin": "posting", "taggin": "tagging",
        "hatin": "hating", "fakin": "faking", "trippin": "tripping", "slippin": "slipping",
        "switchin": "switching", "flippin": "flipping", "dippin": "dipping", "whippin": "whipping",
        "cookin": "cooking", "stackin": "stacking", "packin": "packing", "lackin": "lacking",
        "actn": "acting", "actin": "acting", "frontin": "fronting", "stuntin": "stunting",
        "hurtin": "hurting", "healin": "healing", "dealin": "dealing", "stealin": "stealing",
        "chokin": "choking", "broken": "broken", "tuckin": "tucking", "cuttin": "cutting",
        "standin": "standing", "handin": "handing", "sendin": "sending", "spendn": "spending",
        "trought": "through",

        // Pronouns, modals, AAVE contractions
        "im": "i", "i'm": "i", "imma": "imma", "i'ma": "imma", "ima": "imma", "finna": "finna",
        "boutta": "about", "gonna": "gonna", "gon": "gonna", "wanna": "wanna", "gotta": "gotta",
        "tryna": "tryna", "kinda": "kinda", "sorta": "sorta", "outta": "outta",
        "ya": "you", "yo": "your", "yall": "yall", "y'all": "yall", "u": "you", "ur": "your",
        "em": "them", "til": "until", "till": "until", "cuz": "because", "cause": "because",
        "cos": "because", "tho": "though", "prolly": "probably", "lil": "little",
        "aint": "not", "ain't": "not", "dont": "not", "don't": "not", "cant": "not", "can't": "not",
        "wont": "not", "won't": "not", "didnt": "not", "didn't": "not", "doesnt": "not", "doesn't": "not",
        "isnt": "not", "isn't": "not", "wasnt": "not", "wasn't": "not", "werent": "not", "weren't": "not",
        "havent": "not", "haven't": "not", "hasnt": "not", "hasn't": "not", "shouldnt": "not", "wouldnt": "not",
        "couldnt": "not", "never": "never",

        // Luxury Brands & Fashion Slang
        "balencis": "balenciaga", "balenci": "balenciaga", "balenciagas": "balenciaga",
        "chanelly": "chanel", "lv": "louis", "ysl": "ysl", "amiris": "amiri",
        "rick": "rick", "timbs": "timberland", "bape": "bape", "goyard": "goyard",
        "givenchy": "givenchy", "margiela": "margiela", "vetements": "vetements",
        "moncler": "moncler", "bottega": "bottega", "celine": "celine", "fendi": "fendi",
        "versace": "versace", "burberry": "burberry", "cartier": "cartier", "birkin": "birkin",
        "hermes": "hermes", "louboutin": "louboutin", "loubs": "louboutin",
        "rolex": "rolex", "rollie": "rolex", "roly": "rolex", "patek": "patek",
        "audemars": "audemars", "richie": "richardmille", "bustdown": "bustdown",
        "vvs": "vvs", "baguettes": "baguettes", "baguette": "baguette", "iced": "iced",
        "jordans": "jordans", "dunks": "dunks", "yeezys": "yeezys", "airs": "airs",
        "kicks": "sneakers", "sneakers": "sneakers", "drip": "drip", "fitted": "fitted",

        // Cars & Vehicles Slang
        "rari": "ferrari", "ferrari": "ferrari", "lam": "lamborghini", "lambo": "lamborghini",
        "urus": "lamborghini", "benz": "mercedes", "amg": "mercedes", "mercedes": "mercedes",
        "maybach": "maybach", "bimmer": "bmw", "beemer": "bmw", "porsche": "porsche",
        "bentley": "bentley", "mclaren": "mclaren", "bugatti": "bugatti", "rolls": "rollsroyce",
        "wraith": "rollsroyce", "cullinan": "rollsroyce", "phantom": "rollsroyce",
        "hellcat": "hellcat", "trackhawk": "trackhawk", "tracky": "trackhawk",
        "corvette": "corvette", "vette": "corvette", "delorean": "delorean",
        "tesla": "tesla", "sprinter": "sprinter", "coupe": "coupe", "whip": "whip",
        "sedan": "sedan", "suv": "suv", "convertible": "convertible", "chopper": "chopper",
        "cayenne": "porsche", "tonka": "suv",

        // Money & Finance Slang
        "milli": "million", "millie": "million", "mil": "million", "mills": "million",
        "thou": "thousand", "bands": "bands", "racks": "racks", "rackies": "racks", "guap": "cash",
        "bucks": "dollars", "digits": "digits", "bankroll": "cash", "benjamins": "cash",
        "hundreds": "hundreds", "hunnids": "hundreds", "figures": "figures",
        "cashapp": "cashapp", "venmo": "venmo", "zelle": "zelle", "paypal": "paypal",

        // Tech, Social & Places Slang
        "stu": "studio", "addy": "address", "crib": "crib", "mansion": "mansion", "telly": "hotel",
        "ig": "instagram", "gram": "instagram", "insta": "instagram", "dms": "dm",
        "snap": "snapchat", "snaps": "snapchat", "facetime": "facetime", "ft": "facetime",
        "fyp": "fyp", "tiktok": "tiktok", "twitter": "twitter", "discord": "discord",
        "vc": "voicechat", "airpods": "airpods", "wifi": "wifi", "iphone": "phone",
        "cellphone": "cellphone", "hotline": "hotline", "voicemail": "voicemail",
        "siri": "siri", "alexa": "alexa", "google": "google", "shazam": "shazam",
        "uber": "uber", "lyft": "lyft", "doordash": "doordash", "netflix": "netflix",
        "youtube": "youtube", "twitch": "twitch", "spotify": "spotify",

        // People & Relationships
        "shawty": "shawty", "shorty": "shawty", "babe": "babe", "bae": "babe", "baby": "baby",
        "boo": "boo", "wifey": "wifey", "bestie": "bestie", "mama": "mom", "moms": "mom",
        "momma": "mom", "mother": "mom", "pops": "dad", "father": "dad",
        "broski": "bro", "homie": "bro", "homies": "bro", "slime": "bro", "dawg": "bro",
        "twin": "bro", "bros": "bro", "brother": "bro", "sister": "sister",
        "exes": "ex", "lawyer": "lawyer", "manager": "manager", "plug": "plug",

        // Cities & Destinations Slang
        "atl": "atlanta", "nyc": "nyc", "chi": "chicago", "chitown": "chicago",
        "la": "la", "vegas": "vegas", "miami": "miami", "paris": "paris",
        "london": "london", "tokyo": "tokyo", "dubai": "dubai", "toronto": "toronto",
        "vancouver": "vancouver", "turks": "turks", "cabo": "cabo", "cancun": "cancun",
        "ibiza": "ibiza", "milan": "milan", "rome": "rome", "hawaii": "hawaii",
        "maui": "maui", "bali": "bali", "jamaica": "jamaica", "bahamas": "bahamas",
        "houston": "houston", "dallas": "dallas", "seattle": "seattle", "seaside": "seaside",
        "france": "france", "italy": "italy", "spain": "spain", "japan": "japan",
        "lagos": "lagos", "bermuda": "bermuda", "monaco": "monaco", "amsterdam": "amsterdam"
    ]

    static let negationTokens: Set<String> = [
        "not", "no", "never", "neither", "nor", "without", "hardly", "barely",
        "nt", "n't",
        "dont", "don't", "cant", "can't", "wont", "won't", "didnt", "didn't",
        "doesnt", "doesn't", "isnt", "isn't", "wasnt", "wasn't", "werent", "weren't",
        "aint", "ain't", "havent", "haven't", "hasnt", "hasn't", "wouldnt", "wouldn't",
        "shouldnt", "shouldn't", "couldnt", "couldn't", "none", "nothing", "nowhere"
    ]

    static let negationScopeBreakers: Set<String> = [
        "but", "though", "although", "yet", "except", "instead", "however", "unless", "until", "so"
    ]

    static let weaponLexicon: Set<String> = [
        "glock", "pistol", "draco", "choppa", "fn", "arp", "uzi", "mac", "beretta",
        "rifle", "shotgun", "trigger", "bullets", "ammo", "clip", "extendo", "mag",
        "opps", "opp", "shooters", "shooter", "strapped", "tucked", "stick", "sticks",
        "blam", "baow", "grrah", "homixide", "murda", "murder", "kill", "dead",
        "firearm", "smith", "wesson", "k", "ak", "hollows", "shells", "barrel", "scope"
    ]

    static let stopWords: Set<String> = [
        "the", "and", "for", "that", "this", "with", "you", "your", "from", "have",
        "has", "had", "was", "were", "are", "but", "not", "all", "can", "will",
        "just", "like", "know", "yeah", "yea", "uhh", "ayy", "aye", "ooh", "woah",
        "whoa", "huh", "what", "when", "where", "who", "why", "how", "got", "get",
        "out", "off", "back", "down", "into", "over", "then", "than", "them", "they",
        "she", "him", "her", "his", "our", "its", "it's", "too", "very", "now", "here",
        "there", "been", "being", "some", "more", "most", "much", "many", "only", "still",
        "even", "really", "actually", "gonna", "wanna", "gotta", "tryna", "imma", "finna",
        "nigga", "niggas", "bitch", "bitches", "shit", "fuck", "fucking", "damn", "man", "bro"
    ]

    private static let adlibRegex = try! NSRegularExpression(pattern: #"\s*\([^)]*\)\s*"#)
    private static let multiSpaceRegex = try! NSRegularExpression(pattern: #"\s+"#)

    static func normalizeQuotes(_ text: String) -> String {
        text
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "’", with: "'")
    }

    static func stripAdlibs(_ text: String) -> String {
        guard text.contains("(") else { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var cleaned = adlibRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        cleaned = multiSpaceRegex.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: " ")
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let phraseCacheLock = NSLock()
    private static var phraseTokenCache: [String: [String]] = [:]

    /// Tokenizes a query phrase into canonical lowercased tokens for exact sequence matching (memoized!).
    static func tokenizeQueryPhrase(_ phrase: String) -> [String] {
        phraseCacheLock.lock()
        if let cached = phraseTokenCache[phrase] {
            phraseCacheLock.unlock()
            return cached
        }
        phraseCacheLock.unlock()

        let tokens = phrase
            .lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { $0.isWhitespace })
            .map { raw -> String in
                let s = String(raw).trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
                return slangCanonicalMap[s] ?? s
            }
            .filter { !$0.isEmpty }

        phraseCacheLock.lock()
        phraseTokenCache[phrase] = tokens
        phraseCacheLock.unlock()
        return tokens
    }

    // MARK: Full Line Parse Pipeline

    static func parseLine(
        line: LyricLine,
        lineIndex: Int,
        prevRawText: String,
        track: TrackInfo?,
        tagger: NLTagger
    ) -> ParsedLyricLine {
        let rawText = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let normQuotes = normalizeQuotes(rawText)
        let stripped = stripAdlibs(normQuotes)
        let cleanText = stripped.isEmpty ? normQuotes : stripped
        let timedWords = LyricContextEngine.wordTimings(for: line)
        let displayWords = rawText.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let displayWordsLower = displayWords.map {
            $0.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        }

        // 1. Detect quotation spans on cleanText BEFORE tagging so every token knows if it's inside quotes
        let rawQuotes = extractQuotedSpans(from: cleanText)

        // 2. Run NLTagger once on cleanText for POS + lemma + exact token alignment
        tagger.string = cleanText
        var preliminaryTokens: [(raw: String, lower: String, canonical: String, lemma: String, pos: NLTag?, charStart: Int, charEnd: Int, isQuoted: Bool)] = []
        let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation]

        tagger.enumerateTags(in: cleanText.startIndex..<cleanText.endIndex, unit: .word, scheme: .lexicalClass, options: options) { posTag, range in
            let raw = String(cleanText[range])
            // Handle apostrophe-clean lowercasing ("callin'" -> "callin", "don't" -> "don't" checked before stripping)
            let rawLower = raw.lowercased()
            let alnum = rawLower.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            let strippedApostrophe = alnum.replacingOccurrences(of: "'", with: "")
            guard !strippedApostrophe.isEmpty else { return true }

            let (lemmaTag, _) = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma)
            let rawLemma = lemmaTag?.rawValue.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted) ?? strippedApostrophe
            let canonical = slangCanonicalMap[rawLower]
                ?? slangCanonicalMap[alnum]
                ?? slangCanonicalMap[strippedApostrophe]
                ?? strippedApostrophe
            let lemma = rawLemma.isEmpty ? canonical : rawLemma

            let cStart = cleanText.distance(from: cleanText.startIndex, to: range.lowerBound)
            let cEnd = cleanText.distance(from: cleanText.startIndex, to: range.upperBound)
            let inQuote = rawQuotes.contains { cStart >= $0.startCharOffset && cEnd <= $0.endCharOffset }

            preliminaryTokens.append((raw, strippedApostrophe, canonical, lemma, posTag, cStart, cEnd, inQuote))
            return true
        }

        // 3. Map each token cleanly to its displayWordIndex in original line.text
        var displayCursor = 0
        var displayIndices: [Int] = []
        displayIndices.reserveCapacity(preliminaryTokens.count)
        for pt in preliminaryTokens {
            var matchedDisp = min(displayCursor, max(0, displayWordsLower.count - 1))
            var found = false
            for d in displayCursor..<displayWordsLower.count {
                let dw = displayWordsLower[d]
                if dw == pt.lower || dw.contains(pt.lower) || pt.lower.contains(dw) {
                    matchedDisp = d
                    displayCursor = d
                    found = true
                    break
                }
            }
            if !found && !displayWordsLower.isEmpty {
                matchedDisp = min(displayCursor, displayWordsLower.count - 1)
            }
            displayIndices.append(matchedDisp)
        }

        // 4. Compute clause-aware negation scopes across tokens
        //    Tracks punctuation boundaries in cleanText so negation in clause 1 never bleeds into clause 2!
        var negationFlags = Array(repeating: false, count: preliminaryTokens.count)
        var negRemaining = 0
        for i in 0..<preliminaryTokens.count {
            let pt = preliminaryTokens[i]
            // Reset negation across comma/semicolon/question/exclamation/period between previous token and current token
            if i > 0 {
                let prevEnd = preliminaryTokens[i - 1].charEnd
                let curStart = pt.charStart
                if curStart > prevEnd {
                    let sIdx = cleanText.index(cleanText.startIndex, offsetBy: prevEnd)
                    let eIdx = cleanText.index(cleanText.startIndex, offsetBy: curStart)
                    let between = cleanText[sIdx..<eIdx]
                    if between.contains(",") || between.contains(";") || between.contains("?") || between.contains("!") || between.contains(".") || between.contains("—") {
                        negRemaining = 0
                    }
                }
            }

            if negationScopeBreakers.contains(pt.lower) {
                negRemaining = 0
            }

            let isNegWord = negationTokens.contains(pt.lower) || negationTokens.contains(pt.raw.lowercased())
            if isNegWord {
                // "not only" / "no cap" / "no lie" / "no doubt" are emphatic, NOT negative!
                let nextLow = i + 1 < preliminaryTokens.count ? preliminaryTokens[i + 1].lower : ""
                if (pt.lower == "no" && ["cap", "lie", "lies", "doubt", "wonder", "kidding", "joke"].contains(nextLow)) ||
                   (pt.lower == "not" && nextLow == "only") {
                    continue
                }
                negRemaining = 5
                negationFlags[i] = true
            } else if negRemaining > 0 {
                negationFlags[i] = true
                negRemaining -= 1
            }
        }

        // 5. Build initial RichTokens (before idiom masking)
        var tokens: [RichToken] = preliminaryTokens.enumerated().map { idx, pt in
            RichToken(
                index: idx,
                displayWordIndex: displayIndices[idx],
                raw: pt.raw,
                lower: pt.lower,
                canonical: pt.canonical,
                lemma: pt.lemma,
                pos: pt.pos,
                isNegated: negationFlags[idx],
                isInsideQuote: pt.isQuoted,
                maskedSenses: []
            )
        }

        // 6. Run Idiom, Metaphor & Weapon-Context Masker over tokens!
        let (idiomHits, perTokenSenses, hasWeaponContext) = detectIdiomsAndMaskSenses(tokens: tokens, cleanText: cleanText)
        if !perTokenSenses.isEmpty {
            tokens = tokens.enumerated().map { idx, t in
                if let senses = perTokenSenses[idx], !senses.isEmpty {
                    return RichToken(
                        index: t.index,
                        displayWordIndex: t.displayWordIndex,
                        raw: t.raw,
                        lower: t.lower,
                        canonical: t.canonical,
                        lemma: t.lemma,
                        pos: t.pos,
                        isNegated: t.isNegated,
                        isInsideQuote: t.isInsideQuote,
                        maskedSenses: senses
                    )
                }
                return t
            }
        }

        // Resolve token indices for QuotedSpans
        let resolvedQuotes: [QuotedSpan] = rawQuotes.map { q in
            let sTok = preliminaryTokens.firstIndex(where: { $0.charStart >= q.startCharOffset }) ?? 0
            let eTok = preliminaryTokens.lastIndex(where: { $0.charEnd <= q.endCharOffset }) ?? max(0, preliminaryTokens.count - 1)
            return QuotedSpan(
                text: q.text,
                startCharOffset: q.startCharOffset,
                endCharOffset: q.endCharOffset,
                startTokenIndex: sTok,
                endTokenIndex: max(sTok, eTok),
                isUnclosed: q.isUnclosed,
                isDoubleQuote: q.isDoubleQuote,
                prefixText: q.prefixText
            )
        }

        // 7. Split into timed semantic clauses (protecting quotes, speech cues, and Siri/Google lines!)
        let clauses = buildClauseSlices(
            rawText: rawText,
            cleanText: cleanText,
            tokens: tokens,
            preliminaryTokens: preliminaryTokens,
            idiomHits: idiomHits,
            hasWeaponContext: hasWeaponContext
        )

        let allMaskedSenses = Set(idiomHits.map(\.sense)).union(hasWeaponContext ? [.weaponContext] : [])
        let firstNum = extractFirstNumber(in: cleanText, tokens: tokens)
        let moneyAmount = extractMoneyAmount(tokens: tokens)

        return ParsedLyricLine(
            line: line,
            lineIndex: lineIndex,
            rawText: rawText,
            cleanText: cleanText,
            normalizedQuotesText: normQuotes,
            displayWords: displayWords,
            displayWordsLower: displayWordsLower,
            timedWords: timedWords,
            tokens: tokens,
            clauses: clauses,
            quotedSpans: resolvedQuotes,
            idiomHits: idiomHits,
            maskedSenses: allMaskedSenses,
            hasWeaponContext: hasWeaponContext,
            firstNumber: firstNum,
            extractedAmount: moneyAmount,
            artist: track?.cleanedArtist ?? "Artist",
            trackTitle: track?.cleanedTitle ?? "Track",
            prevRawText: prevRawText,
            prevCleanLower: stripAdlibs(normalizeQuotes(prevRawText)).lowercased(),
            lowerSet: Set(tokens.map(\.lower)),
            canonicalSet: Set(tokens.map(\.canonical)),
            lemmaSet: Set(tokens.map(\.lemma))
        )
    }

    // MARK: Idiom, Metaphor & Figurative Sense Masker (130+ Curated Music Idioms)

    private struct IdiomPattern {
        let sequence: [String]
        let sense: SemanticSense
    }

    private static let idiomPatterns: [IdiomPattern] = [
        // Dining / Shared Meal ("broke bread") vs Financial Broke
        IdiomPattern(sequence: ["broke", "bread"], sense: .sharedMealIdiom),
        IdiomPattern(sequence: ["break", "bread"], sense: .sharedMealIdiom),
        IdiomPattern(sequence: ["breaking", "bread"], sense: .sharedMealIdiom),
        IdiomPattern(sequence: ["broke", "bread"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["break", "bread"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "down"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["break", "down"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "up"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["break", "up"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "my"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "her"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "his"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "your"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "the"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "out"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "into"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "free"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broke", "even"], sense: .nonMoneyBroke),
        IdiomPattern(sequence: ["broken", "heart"], sense: .nonMoneyBroke),

        // Weather metaphors ("make it rain", "cold heart", "ice on my wrist")
        IdiomPattern(sequence: ["make", "it", "rain"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["making", "it", "rain"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["make", "it", "rain"], sense: .moneySlang),
        IdiomPattern(sequence: ["making", "it", "rain"], sense: .moneySlang),
        IdiomPattern(sequence: ["cold", "shoulder"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["cold", "heart"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["cold", "world"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["cold", "blooded"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["cold", "as", "ice"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["ice", "cold"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["storm", "out"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["brainstorm"], sense: .nonWeatherCold),

        // Jewelry Freeze ("diamonds stuck on froze", "ice on my neck/wrist")
        IdiomPattern(sequence: ["stuck", "on", "froze"], sense: .jewelryFreeze),
        IdiomPattern(sequence: ["on", "froze"], sense: .jewelryFreeze),
        IdiomPattern(sequence: ["wrist", "frozen"], sense: .jewelryFreeze),
        IdiomPattern(sequence: ["neck", "frozen"], sense: .jewelryFreeze),
        IdiomPattern(sequence: ["ice", "on", "my"], sense: .jewelryFreeze),
        IdiomPattern(sequence: ["iced", "out"], sense: .jewelryFreeze),
        IdiomPattern(sequence: ["ice", "on", "my"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["iced", "out"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["wrist", "frozen"], sense: .nonWeatherCold),
        IdiomPattern(sequence: ["neck", "frozen"], sense: .nonWeatherCold),

        // Money Slang ("blue hundreds", "blue faces", "dead presidents")
        IdiomPattern(sequence: ["blue", "hundreds"], sense: .moneySlang),
        IdiomPattern(sequence: ["blue", "faces"], sense: .moneySlang),
        IdiomPattern(sequence: ["dead", "presidents"], sense: .moneySlang),
        IdiomPattern(sequence: ["dollar", "signs"], sense: .moneySlang),
        IdiomPattern(sequence: ["in", "my", "safe"], sense: .moneySlang),

        // Non-Hotel "check out" ("check out how", "check out my", "check it out")
        IdiomPattern(sequence: ["check", "out", "how"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "out", "my"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "out", "this"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "out", "the"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "out", "that"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "out", "her"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "out", "his"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "it", "out"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "in", "on"], sense: .nonHotelCheck),
        IdiomPattern(sequence: ["check", "in", "with"], sense: .nonHotelCheck),

        // Non-Sneaker "got 'em" ("got 'em in", "go get 'em")
        IdiomPattern(sequence: ["got", "them", "in"], sense: .nonSneakerGotEm),
        IdiomPattern(sequence: ["got", "them", "all"], sense: .nonSneakerGotEm),
        IdiomPattern(sequence: ["got", "them", "mad"], sense: .nonSneakerGotEm),
        IdiomPattern(sequence: ["go", "get", "them"], sense: .nonSneakerGotEm),

        // Non-Casino "all in" ("all in her", "all in my", "all in the", "all in here")
        IdiomPattern(sequence: ["all", "in", "her"], sense: .nonCasinoAllIn),
        IdiomPattern(sequence: ["all", "in", "his"], sense: .nonCasinoAllIn),
        IdiomPattern(sequence: ["all", "in", "my"], sense: .nonCasinoAllIn),
        IdiomPattern(sequence: ["all", "in", "your"], sense: .nonCasinoAllIn),
        IdiomPattern(sequence: ["all", "in", "the"], sense: .nonCasinoAllIn),
        IdiomPattern(sequence: ["all", "in", "this"], sense: .nonCasinoAllIn),
        IdiomPattern(sequence: ["all", "in", "here"], sense: .nonCasinoAllIn),
        IdiomPattern(sequence: ["all", "in", "there"], sense: .nonCasinoAllIn),

        // Non-Social "block" (physical / street block / blessing)
        IdiomPattern(sequence: ["in", "my", "way", "and", "try", "to", "block"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["try", "to", "block", "me"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["block", "me", "from", "my"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["down", "the", "block"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["on", "the", "block"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["on", "your", "block"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["spin", "the", "block"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["whole", "block"], sense: .nonSocialBlock),
        IdiomPattern(sequence: ["slide", "on", "your", "block"], sense: .nonSocialBlock),

        // Non-Money "pay"
        IdiomPattern(sequence: ["pay", "attention"], sense: .nonMoneyPay),
        IdiomPattern(sequence: ["pay", "respect"], sense: .nonMoneyPay),
        IdiomPattern(sequence: ["pay", "respects"], sense: .nonMoneyPay),
        IdiomPattern(sequence: ["pay", "no", "mind"], sense: .nonMoneyPay),
        IdiomPattern(sequence: ["pay", "the", "price"], sense: .nonMoneyPay),
        IdiomPattern(sequence: ["paid", "my", "dues"], sense: .nonMoneyPay),
        IdiomPattern(sequence: ["pay", "well", "to"], sense: .nonMoneyPay),

        // Non-GameCenter "better than" / "playing games"
        IdiomPattern(sequence: ["get", "better", "than"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["gets", "better", "than"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["got", "better", "than"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["know", "better", "than"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["feel", "better", "than"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["do", "better", "than"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["aim", "better", "than"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["better", "than", "that"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["better", "than", "this"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["playing", "games"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["mind", "games"], sense: .nonGameBetter),
        IdiomPattern(sequence: ["play", "with", "my", "heart"], sense: .nonGameBetter),

        // Non-Phone "call" idioms
        IdiomPattern(sequence: ["call", "it", "quits"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "it", "a", "day"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "it", "love"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "it", "fate"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "it", "even"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "it", "off"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["called", "it", "off"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "my", "bluff"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "your", "bluff"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["close", "call"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["curtain", "call"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["roll", "call"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["wake", "up", "call"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "of", "duty"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "the", "shots"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["calling", "shots"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["what", "do", "you", "call"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["what", "you", "call"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["so", "called"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "me", "names"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "you", "names"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "you", "mine"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "me", "yours"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "me", "out"], sense: .nonPhoneCall),
        IdiomPattern(sequence: ["call", "you", "out"], sense: .nonPhoneCall),

        // Non-Romantic Love / Heart Idioms
        IdiomPattern(sequence: ["would", "love", "to"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "to", "see"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "to", "hate"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "it", "here"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "this", "shit"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "that", "shit"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "my", "pistol"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "my", "glock"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "my", "draco"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "my", "money"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["love", "the", "money"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["words", "to", "the", "heart"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["take", "it", "to", "heart"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["by", "heart"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["kiss", "my", "ass"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["kiss", "it", "goodbye"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["double", "cup", "and", "i", "kiss"], sense: .nonRomanticLove),
        IdiomPattern(sequence: ["cup", "and", "i", "kiss"], sense: .nonRomanticLove),

        // Non-Sleep idioms
        IdiomPattern(sequence: ["sleep", "on", "me"], sense: .nonSleepIdiom),
        IdiomPattern(sequence: ["slept", "on", "me"], sense: .nonSleepIdiom),
        IdiomPattern(sequence: ["sleeping", "on", "me"], sense: .nonSleepIdiom),
        IdiomPattern(sequence: ["sleep", "on", "us"], sense: .nonSleepIdiom),
        IdiomPattern(sequence: ["slept", "on", "us"], sense: .nonSleepIdiom),
        IdiomPattern(sequence: ["thought", "they", "had", "me", "in", "a", "deep", "sleep"], sense: .nonSleepIdiom),

        // Non-Jewelry Plaques
        IdiomPattern(sequence: ["platinum", "plaque"], sense: .nonJewelryPlaque),
        IdiomPattern(sequence: ["diamond", "plaque"], sense: .nonJewelryPlaque),
        IdiomPattern(sequence: ["went", "platinum"], sense: .nonJewelryPlaque),
        IdiomPattern(sequence: ["go", "platinum"], sense: .nonJewelryPlaque),
        IdiomPattern(sequence: ["platinum", "album"], sense: .nonJewelryPlaque),
        IdiomPattern(sequence: ["platinum", "record"], sense: .nonJewelryPlaque),

        // Non-Basketball Sneakers ("Jordans")
        IdiomPattern(sequence: ["air", "jordan"], sense: .nonBasketballShoe),
        IdiomPattern(sequence: ["buy", "jordans"], sense: .nonBasketballShoe),
        IdiomPattern(sequence: ["new", "jordans"], sense: .nonBasketballShoe),
        IdiomPattern(sequence: ["pair", "of", "jordans"], sense: .nonBasketballShoe),
        IdiomPattern(sequence: ["fresh", "jordans"], sense: .nonBasketballShoe),

        // Non-Dialogue Proverb / Rhetorical Speech Idioms
        IdiomPattern(sequence: ["know", "what", "i", "saying"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["you", "know", "what", "i", "saying"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["easier", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["enough", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["like", "i", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["like", "you", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["like", "she", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["like", "he", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["like", "they", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["what", "i", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["what", "you", "said"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["what", "you", "say"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["what", "did", "you", "say"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["what", "they", "say"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["hard", "to", "say"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["safe", "to", "say"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["needless", "to", "say"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["nothing", "to", "say"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["said", "goodbye"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["say", "goodbye"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["said", "hello"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["told", "a", "lie"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["telling", "lies"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["told", "no", "lies"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["told", "you", "so"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["some", "say"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["they", "say", "the", "truth"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["they", "say", "karma"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["they", "say", "that", "karma"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["they", "say", "money"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["they", "say", "time"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["we", "always", "say"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["people", "always", "say"], sense: .nonProverbSpeech),
        IdiomPattern(sequence: ["ask", "siri"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["hey", "siri"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["ask", "alexa"], sense: .nonTextSpeech),
        IdiomPattern(sequence: ["hey", "alexa"], sense: .nonTextSpeech)
    ]

    private static func detectIdiomsAndMaskSenses(
        tokens: [RichToken],
        cleanText: String
    ) -> (hits: [IdiomHit], tokenSenses: [Int: Set<SemanticSense>], hasWeaponContext: Bool) {
        var hits: [IdiomHit] = []
        var tokenSenses: [Int: Set<SemanticSense>] = [:]

        func mark(range: Range<Int>, sense: SemanticSense, label: String) {
            let clampedStart = max(0, min(range.lowerBound, max(0, tokens.count - 1)))
            let clampedEnd = max(clampedStart, min(range.upperBound, tokens.count))
            for idx in clampedStart..<clampedEnd {
                tokenSenses[idx, default: []].insert(sense)
            }
            if clampedStart < tokens.count {
                hits.append(IdiomHit(
                    sense: sense,
                    startTokenIndex: clampedStart,
                    endTokenIndex: clampedEnd,
                    displayWordIndex: tokens[clampedStart].displayWordIndex,
                    matchedPhrase: label
                ))
            }
        }

        // 1. Pattern-based idioms (exact token-sequence matching!)
        let count = tokens.count
        for pat in idiomPatterns {
            let pLen = pat.sequence.count
            guard pLen <= count else { continue }
            for i in 0...(count - pLen) {
                var ok = true
                for j in 0..<pLen {
                    let t = tokens[i + j]
                    let p = pat.sequence[j]
                    if t.lower != p && t.canonical != p && t.lemma != p {
                        ok = false
                        break
                    }
                }
                if ok {
                    mark(range: i..<(i + pLen), sense: pat.sense, label: pat.sequence.joined(separator: " "))
                }
            }
        }

        // 2. Weapon / Firearm context detection
        let hasWeapon = tokens.contains { weaponLexicon.contains($0.lower) || weaponLexicon.contains($0.canonical) }
        if hasWeapon {
            for (i, t) in tokens.enumerated() {
                if t.lower == "laser" || t.lower == "beam" || t.lower == "dot" {
                    mark(range: i..<(i + 1), sense: .nonFlashlightLaser, label: "weapon laser")
                }
                if t.lower == "chopper" || t.lower == "choppa" {
                    mark(range: i..<(i + 1), sense: .nonHelicopterGun, label: "weapon chopper")
                }
                if t.lower == "switch" || t.lower == "switches" {
                    mark(range: i..<(i + 1), sense: .nonConsoleSwitch, label: "weapon switch")
                }
            }
        }

        // 3. Structural "all in <ProperNoun/Place>" non-casino guard (e.g. "We all in Santos")
        for i in 0..<max(0, count - 2) {
            if tokens[i].lower == "all" && tokens[i + 1].lower == "in" {
                let nextTok = tokens[i + 2]
                let isPlaceOrPerson = nextTok.raw.first?.isUppercase == true || nextTok.pos == .placeName || nextTok.pos == .personalName || nextTok.pos == .pronoun || nextTok.pos == .determiner
                if isPlaceOrPerson {
                    mark(range: i..<(i + 3), sense: .nonCasinoAllIn, label: "all in <place>")
                }
            }
        }

        // 4. Structural "love/kiss + inanimate object" guard ("love my pistol", "kiss it" after cup/blunt)
        let inanimateObjects: Set<String> = [
            "pistol", "glock", "gun", "draco", "cup", "bottle", "blunt", "wood", "backwood",
            "money", "cash", "car", "whip", "coupe", "game", "life", "city", "hood", "job", "work"
        ]
        for i in 0..<count {
            let t = tokens[i]
            if t.lemma == "love" || t.lower == "love" || t.lemma == "kiss" || t.lower == "kiss" {
                // Check next 1-3 words for inanimate object
                let lookAhead = min(count, i + 4)
                for j in (i + 1)..<lookAhead {
                    if inanimateObjects.contains(tokens[j].lower) || inanimateObjects.contains(tokens[j].canonical) {
                        mark(range: i..<(j + 1), sense: .nonRomanticLove, label: "object love/kiss")
                        break
                    }
                }
                // "kiss it" when cup/bottle/blunt appeared earlier in the same line
                if t.lemma == "kiss", i + 1 < count, tokens[i + 1].lower == "it" {
                    if tokens[0..<i].contains(where: { inanimateObjects.contains($0.lower) || $0.lower == "cup" }) {
                        mark(range: i..<(i + 2), sense: .nonRomanticLove, label: "kiss object")
                    }
                }
            }
        }

        // 5. Structural "open a tab" at a bar
        let hasBarWords = tokens.contains { ["bar", "drink", "drinks", "bartender", "club", "shots", "tequila", "henny"].contains($0.lower) }
        if hasBarWords {
            for i in 0..<count where tokens[i].lower == "tab" {
                mark(range: i..<(i + 1), sense: .nonSafariTab, label: "bar tab")
            }
        }

        // 6. Plural "jordans" always refers to sneakers, never NBA basketball!
        for i in 0..<count where tokens[i].lower == "jordans" {
            mark(range: i..<(i + 1), sense: .nonBasketballShoe, label: "jordans shoes")
        }

        // 7. Structural naming-construction detector for "call / calling / called"
        //    Catches: "Don't call me selfish", "Keep calling me tight", "Quit callin' them lil' one-week breaks celibacy"
        for i in 0..<count {
            let tok = tokens[i]
            if tok.lemma == "call" || ["call", "called", "calling"].contains(tok.canonical) {
                if isNamingConstruction(tokens: tokens, callIndex: i) {
                    mark(range: i..<min(count, i + 4), sense: .nonPhoneCall, label: "naming construction")
                }
            }
        }

        // 8. "woke up" without sleep/morning/alarm context -> nonAlarmWake (e.g. "I woke up and got this rich")
        let alarmReinforcers: Set<String> = ["alarm", "snooze", "morning", "am", "clock", "bed", "early", "late", "sleep", "dream", "nightmare", "sunrise", "tired"]
        let hasAlarmReinforcer = tokens.contains { alarmReinforcers.contains($0.lower) || alarmReinforcers.contains($0.canonical) }
        if !hasAlarmReinforcer {
            for i in 0..<max(0, count - 1) {
                if (tokens[i].lower == "woke" || tokens[i].lower == "wake") && tokens[i + 1].lower == "up" {
                    mark(range: i..<(i + 2), sense: .nonAlarmWake, label: "narrative woke up")
                }
            }
        }

        return (hits, tokenSenses, hasWeapon)
    }

    // MARK: Syntactic Naming-Construction Detector ("call X Y" vs Phone Call)

    static let phoneCallFollowerWords: Set<String> = [
        "sometime", "sometimes", "later", "back", "tonight", "now", "soon", "tomorrow",
        "when", "whenever", "if", "up", "on", "at", "again", "please", "baby", "babe", "girl",
        "right", "anytime", "in", "from", "after", "before", "just", "over", "once", "twice",
        "late", "early", "phone", "cell", "cellphone", "line", "mobile", "number", "home",
        "collect", "collects", "daily", "nightly", "everyday", "constantly", "nonstop", "directly",
        "and", "or", "but", "because", "so", "while", "till", "until"
    ]

    static let namingPredicateWords: Set<String> = [
        "selfish", "crazy", "insane", "toxic", "cold", "fake", "real", "lucky", "lonely", "stupid",
        "dumb", "fool", "liar", "player", "cheater", "evil", "bad", "good", "pretty", "ugly",
        "sweet", "mean", "rude", "wrong", "right", "mine", "yours", "daddy", "mama", "papi",
        "king", "queen", "boss", "goat", "god", "devil", "angel", "hero", "villain", "legend",
        "weird", "wild", "petty", "jealous", "obsessed", "heartless", "ruthless", "reckless",
        "names", "out", "off", "over", "dead", "broke", "rich", "tight", "soft", "weak",
        "hard", "tough", "lame", "corny", "basic", "extra", "shy", "bold", "cocky", "humble",
        "celibacy", "love", "art", "magic", "fate", "destiny", "home", "family", "brother", "sister",
        "friend", "enemy", "mr", "mrs", "ms", "sir", "dr", "big", "little", "young"
    ]

    static func isNamingConstruction(tokens: [RichToken], callIndex: Int) -> Bool {
        guard callIndex + 1 < tokens.count else { return false }
        let obj = tokens[callIndex + 1]

        // "call it [X]" -> almost always naming ("call it love", "callin' it soft") unless "call it in"
        if obj.lower == "it" {
            if callIndex + 2 < tokens.count && tokens[callIndex + 2].lower != "in" {
                return true
            }
        }

        // "call <pronoun> <complement>" (e.g., "call me selfish", "calling me tight", "call me a taxi" handled separately)
        let pronounObjects: Set<String> = ["me", "you", "him", "her", "us", "them"]
        if pronounObjects.contains(obj.lower) || pronounObjects.contains(obj.canonical) {
            let compIdx = callIndex + 2
            guard compIdx < tokens.count else { return false }
            let comp = tokens[compIdx]

            // "call you a cab / uber / lyft / taxi" is rideshare; "call me a lot / a ton / a few times" is frequency (NOT naming!)
            if ["a", "an", "the"].contains(comp.lower), compIdx + 1 < tokens.count {
                let nextW = tokens[compIdx + 1].canonical
                if ["cab", "uber", "lyft", "taxi", "ride", "doctor", "ambulance", "police", "cops", "lot", "ton", "bunch", "few", "couple", "thousand", "hundred", "million"].contains(nextW) {
                    return false
                }
                return true // "call me a monster", "call me the goat"
            }

            if ["my", "your", "his", "her", "their", "our"].contains(comp.lower) {
                let nextW = compIdx + 1 < tokens.count ? tokens[compIdx + 1].canonical : ""
                if ["phone", "cell", "cellphone", "line", "number", "hotline", "love", "baby", "babe", "girl", "darling", "boo", "angel", "sweetheart"].contains(nextW) {
                    return false
                }
                return true
            }

            if phoneCallFollowerWords.contains(comp.lower) || phoneCallFollowerWords.contains(comp.canonical) {
                return false
            }

            if namingPredicateWords.contains(comp.lower) || namingPredicateWords.contains(comp.canonical) {
                return true
            }

            // POS check: adjective or noun directly after "call me/you/them" is a naming complement!
            if comp.pos == .adjective || comp.pos == .noun {
                // Exception: vocative address ("call me baby", "call me shawty")
                if ["baby", "babe", "girl", "shawty", "shorty", "honey", "darling", "boo", "bro", "homie", "man"].contains(comp.canonical) {
                    return false
                }
                return true
            }

            // Multi-word noun-phrase naming ("quit callin' them lil' one-week breaks celibacy"):
            // Look ahead within next 4 tokens for a second NP complement (no phone words present!)
            let windowEnd = min(tokens.count, compIdx + 5)
            let window = tokens[compIdx..<windowEnd]
            let hasPhoneWord = window.contains { ["phone", "line", "cell", "cellphone", "number", "back", "up", "later", "tonight", "sometime"].contains($0.canonical) }
            if !hasPhoneWord && (obj.lower == "them" || obj.lower == "those" || obj.lower == "these") {
                let nounCount = window.filter { $0.pos == .noun || $0.pos == .adjective }.count
                if nounCount >= 2 { return true }
            }
        }

        // "call <determiner> <noun> <noun/adj>" (e.g. "call that sound advice", "call this love")
        if ["that", "this", "those", "these"].contains(obj.lower) && callIndex + 2 < tokens.count {
            let comp = tokens[callIndex + 2]
            if !["number", "phone", "line", "girl", "boy", "man", "guy", "shawty", "bitch"].contains(comp.canonical) {
                return true
            }
        }

        return false
    }

    // MARK: Quote Extraction

    private static let contractionStarts: Set<String> = [
        "cause", "cuz", "em", "til", "till", "bout", "round", "n", "s", "t", "ll", "ve", "re", "d", "m", "tari", "rari", "carat"
    ]

    private static let standaloneSingleQuoteRegex = try! NSRegularExpression(
        pattern: #"(?:^|[\s,:])'([^'\n]{6,95})'(?:$|[\s,.!?])"#
    )

    private static func extractQuotedSpans(from text: String) -> [QuotedSpan] {
        var spans: [QuotedSpan] = []

        // 1. Double-quoted spans "..."
        var cursor = text.startIndex
        while cursor < text.endIndex, let openIdx = text[cursor...].firstIndex(of: "\"") {
            let afterOpen = text.index(after: openIdx)
            let prefix = String(text[..<openIdx])
            let startChar = text.distance(from: text.startIndex, to: afterOpen)
            if afterOpen < text.endIndex, let closeIdx = text[afterOpen...].firstIndex(of: "\"") {
                let inner = String(text[afterOpen..<closeIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                let endChar = text.distance(from: text.startIndex, to: closeIdx)
                if !inner.isEmpty {
                    spans.append(QuotedSpan(
                        text: inner,
                        startCharOffset: startChar,
                        endCharOffset: endChar,
                        startTokenIndex: 0,
                        endTokenIndex: 0,
                        isUnclosed: false,
                        isDoubleQuote: true,
                        prefixText: prefix
                    ))
                }
                cursor = text.index(after: closeIdx)
            } else {
                let inner = String(text[afterOpen...]).trimmingCharacters(in: .whitespacesAndNewlines)
                let endChar = text.count
                if inner.split(separator: " ").count >= 2 {
                    spans.append(QuotedSpan(
                        text: inner,
                        startCharOffset: startChar,
                        endCharOffset: endChar,
                        startTokenIndex: 0,
                        endTokenIndex: 0,
                        isUnclosed: true,
                        isDoubleQuote: true,
                        prefixText: prefix
                    ))
                }
                break
            }
        }

        // 2. Single-quoted spans '...' ONLY if no double quotes were found (guarded against contractions!)
        if spans.isEmpty && text.contains("'") {
            let nsRange = NSRange(text.startIndex..., in: text)
            let matches = standaloneSingleQuoteRegex.matches(in: text, range: nsRange)
            for m in matches where m.numberOfRanges > 1 {
                if let r = Range(m.range(at: 1), in: text) {
                    let inner = String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let low = inner.lowercased()
                    let isContraction = contractionStarts.contains { low.hasPrefix($0 + " ") || low == $0 }
                    if !isContraction && inner.split(separator: " ").count >= 2 {
                        let startChar = text.distance(from: text.startIndex, to: r.lowerBound)
                        let endChar = text.distance(from: text.startIndex, to: r.upperBound)
                        let prefix = String(text[..<r.lowerBound])
                        spans.append(QuotedSpan(
                            text: inner,
                            startCharOffset: startChar,
                            endCharOffset: endChar,
                            startTokenIndex: 0,
                            endTokenIndex: 0,
                            isUnclosed: false,
                            isDoubleQuote: false,
                            prefixText: prefix
                        ))
                    }
                }
            }
        }

        return spans
    }

    // MARK: Timed Clause Slicer (Quote-Safe & Speech-Cue-Safe!)

    private static let protectedBreakPredecessors: Set<String> = [
        "said", "say", "says", "told", "tell", "asked", "ask", "like", "replied", "texted",
        "text", "whispered", "screamed", "hollerin", "hollering", "girl", "baby", "babe",
        "shawty", "shorty", "bro", "slime", "yo", "hey", "look", "listen", "wait",
        "siri", "alexa", "google", "mama", "mom", "dad", "yeah", "yea", "uh", "oh", "ayy", "aye",
        "please", "no", "nah", "yes", "man", "darling", "honey"
    ]

    private static func buildClauseSlices(
        rawText: String,
        cleanText: String,
        tokens: [RichToken],
        preliminaryTokens: [(raw: String, lower: String, canonical: String, lemma: String, pos: NLTag?, charStart: Int, charEnd: Int, isQuoted: Bool)],
        idiomHits: [IdiomHit],
        hasWeaponContext: Bool
    ) -> [ParsedClauseSlice] {
        guard !tokens.isEmpty else { return [] }

        let lowerClean = cleanText.lowercased()
        // Keep Siri / Alexa / Google-me lines whole so questions BEFORE "ask Siri" stay unified!
        if lowerClean.contains("siri") || lowerClean.contains("alexa") || lowerClean.contains("google me") || lowerClean.contains("google my") {
            return [makeSlice(tokens: tokens, range: 0..<tokens.count, text: rawText, cleanText: cleanText, idiomHits: idiomHits, hasWeaponContext: hasWeaponContext)]
        }

        // Find clause break token indices (punctuation boundaries OUTSIDE quotes & NOT right after a speech verb!)
        var breakAfterIndices: [Int] = []
        for i in 0..<(tokens.count - 1) {
            let t = tokens[i]
            if t.isInsideQuote { continue }
            if protectedBreakPredecessors.contains(t.lower) || protectedBreakPredecessors.contains(t.canonical) { continue }

            let prevEnd = preliminaryTokens[i].charEnd
            let nextStart = preliminaryTokens[i + 1].charStart
            guard nextStart > prevEnd else { continue }
            let sIdx = cleanText.index(cleanText.startIndex, offsetBy: prevEnd)
            let eIdx = cleanText.index(cleanText.startIndex, offsetBy: nextStart)
            let gap = cleanText[sIdx..<eIdx]

            let hasBreakPunct = gap.contains(",") || gap.contains(";") || gap.contains("?") || gap.contains("!") || gap.contains("—")
            if !hasBreakPunct { continue }

            // Never break right before a quotation mark (e.g. `I'ma tell my slime, "Go get 'em"` stays ONE clause!)
            if gap.contains("\"") || tokens[i + 1].isInsideQuote { continue }

            let leftLen = i - (breakAfterIndices.last.map { $0 + 1 } ?? 0) + 1
            let rightLen = tokens.count - (i + 1)
            if leftLen >= 3 && rightLen >= 3 {
                breakAfterIndices.append(i)
            }
        }

        if breakAfterIndices.isEmpty {
            return [makeSlice(tokens: tokens, range: 0..<tokens.count, text: rawText, cleanText: cleanText, idiomHits: idiomHits, hasWeaponContext: hasWeaponContext)]
        }

        var slices: [ParsedClauseSlice] = []
        var startIdx = 0
        for brk in breakAfterIndices {
            let endIdx = brk + 1
            let sliceTokens = Array(tokens[startIdx..<endIdx])
            let charStart = preliminaryTokens[startIdx].charStart
            let charEnd = preliminaryTokens[brk].charEnd
            let sI = cleanText.index(cleanText.startIndex, offsetBy: charStart)
            let eI = cleanText.index(cleanText.startIndex, offsetBy: charEnd)
            let subClean = String(cleanText[sI..<eI])
            slices.append(makeSlice(tokens: sliceTokens, range: startIdx..<endIdx, text: subClean, cleanText: subClean, idiomHits: idiomHits, hasWeaponContext: hasWeaponContext))
            startIdx = endIdx
        }
        if startIdx < tokens.count {
            let sliceTokens = Array(tokens[startIdx..<tokens.count])
            let charStart = preliminaryTokens[startIdx].charStart
            let charEnd = preliminaryTokens[tokens.count - 1].charEnd
            let sI = cleanText.index(cleanText.startIndex, offsetBy: charStart)
            let eI = cleanText.index(cleanText.startIndex, offsetBy: charEnd)
            let subClean = String(cleanText[sI..<eI])
            slices.append(makeSlice(tokens: sliceTokens, range: startIdx..<tokens.count, text: subClean, cleanText: subClean, idiomHits: idiomHits, hasWeaponContext: hasWeaponContext))
        }

        return slices
    }

    private static func makeSlice(
        tokens: [RichToken],
        range: Range<Int>,
        text: String,
        cleanText: String,
        idiomHits: [IdiomHit],
        hasWeaponContext: Bool
    ) -> ParsedClauseSlice {
        let localHits = idiomHits.filter { $0.startTokenIndex < range.upperBound && $0.endTokenIndex > range.lowerBound }
        var senses = Set(localHits.map(\.sense))
        for t in tokens { senses.formUnion(t.maskedSenses) }
        let sliceHasWeapon = hasWeaponContext && tokens.contains { weaponLexicon.contains($0.lower) || weaponLexicon.contains($0.canonical) }
        if sliceHasWeapon { senses.insert(.weaponContext) }

        return ParsedClauseSlice(
            text: text,
            cleanText: cleanText,
            wordOffset: tokens.first?.displayWordIndex ?? 0,
            tokens: tokens,
            tokenRange: range,
            hasWeaponContext: sliceHasWeapon,
            maskedSenses: senses,
            idiomOverrides: localHits
        )
    }

    // MARK: Numeric & Money Amount Extraction (Digits + Spoken Words!)

    static let spokenNumbers: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16,
        "seventeen": 17, "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40,
        "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90, "hundred": 100, "couple": 2, "few": 3
    ]

    private static func extractFirstNumber(in text: String, tokens: [RichToken]) -> Int? {
        for tok in tokens {
            if let v = Int(tok.lower), v > 0 && v < 100_000 { return v }
        }
        for tok in tokens {
            if let v = spokenNumbers[tok.lower], v > 1 { return v }
        }
        return nil
    }

    private static func extractMoneyAmount(tokens: [RichToken]) -> ExtractedAmount? {
        let count = tokens.count
        for i in 0..<count {
            let tok = tokens[i]
            let prev = i > 0 ? tokens[i - 1] : nil
            let prevVal = prev.flatMap { Int($0.lower) ?? spokenNumbers[$0.lower] }

            if tok.canonical == "billion" || tok.lower == "billions" {
                let mult = Double(prevVal ?? 1)
                return ExtractedAmount(numericValue: mult * 1_000_000_000, displayAmount: "$\(String(format: "%.1f", mult))B", displayBalance: "$1,000,000,000", wordIndex: tok.displayWordIndex, isExplicitMoney: true)
            }
            if tok.canonical == "million" || tok.lower == "millions" {
                let nextLow = i + 1 < count ? tokens[i + 1].lower : ""
                if ["views", "streams", "followers", "miles", "times", "years", "stars", "steps", "people", "pieces", "ways", "reasons"].contains(nextLow) {
                    continue
                }
                let mult: Double = {
                    if prev?.lower == "hundred", i >= 2, let leading = Int(tokens[i - 2].lower) ?? spokenNumbers[tokens[i - 2].lower] {
                        return Double(leading * 100)
                    }
                    return Double(prevVal ?? 1)
                }()
                let amtStr = mult == floor(mult) ? "$\(Int(mult)).0M" : "$\(String(format: "%.1f", mult))M"
                return ExtractedAmount(numericValue: mult * 1_000_000, displayAmount: amtStr, displayBalance: "$\(LyricContextEngine.formatComma(Int(mult * 1_000_000)))", wordIndex: tok.displayWordIndex, isExplicitMoney: true)
            }
            if tok.canonical == "thousand" || tok.lower == "bands" || tok.lower == "racks" || tok.lower == "grand" {
                let mult = prevVal ?? (tok.canonical == "thousand" ? 10 : 50)
                let val = mult * 1_000
                return ExtractedAmount(numericValue: Double(val), displayAmount: "$\(LyricContextEngine.formatComma(val))", displayBalance: "$\(LyricContextEngine.formatComma(max(val * 2, 125_000)))", wordIndex: tok.displayWordIndex, isExplicitMoney: true)
            }
            if tok.canonical == "dollars" || tok.lower == "dollar" {
                if let p = prevVal {
                    let isHundred = i >= 2 && tokens[i - 1].lower == "hundred"
                    let val = isHundred ? ((Int(tokens[i - 2].lower) ?? spokenNumbers[tokens[i - 2].lower] ?? 1) * 100) : p
                    return ExtractedAmount(numericValue: Double(val), displayAmount: "$\(LyricContextEngine.formatComma(val)).00", displayBalance: "$24,850.00", wordIndex: tok.displayWordIndex, isExplicitMoney: true)
                }
            }
            if tok.lower == "cents" {
                return ExtractedAmount(numericValue: 0.02, displayAmount: "$0.02", displayBalance: "$24,850.00", wordIndex: tok.displayWordIndex, isExplicitMoney: true)
            }
        }
        return nil
    }
}
