import Accelerate
import Foundation
import NaturalLanguage

// MARK: - Scored Semantic Candidate

enum PolarityTag: Equatable {
    case neutral
    case positive
    case negative       // e.g. heartbreak, broke/down, low battery, offline, awake/insomnia, missed call
}

struct SemanticCandidate {
    let category: LiveOSWidgetCategory
    let confidence: Double
    let triggerWordIndex: Int
    let matchedAnchor: String
    let polarity: PolarityTag
    // Optional specialist attachments so synthesis is 100% lossless
    let dialogueMatch: DialogueMatch?
    let phoneDetail: PhoneCandidateDetail?
    let timerDetail: TimerCandidateDetail?
    let siriDetail: SiriCandidateDetail?
    let searchDetail: SearchCandidateDetail?
    let loveDetail: LoveCandidateDetail?
}

struct PhoneCandidateDetail {
    let direction: PhoneCallDirection
    let contact: String
    let subtitle: String
}

struct TimerCandidateDetail {
    let totalSeconds: Int
    let label: String
    let formatted: String
}

struct SiriCandidateDetail {
    let query: String
    let reply: String
}

struct SearchCandidateDetail {
    let query: String
    let resultHint: String
    let isGoogle: Bool
}

struct LoveCandidateDetail {
    let mood: String
    let emoji: String
    let isHeartbreak: Bool
}

// MARK: - Apple NLEmbedding 300-dim Semantic Centroid Disambiguator

final class SemanticEmbeddingEngine {
    static let shared = SemanticEmbeddingEngine()

    private let lock = NSLock()
    private var initialized = false
    private var embedding: NLEmbedding? = nil
    private var centroids: [LiveOSWidgetCategory: [Double]] = [:]

    private init() {}

    /// Lazily loads Apple's built-in 300-dim English word embedding and precomputes unit centroid vectors.
    func ensureLoaded(prototypes: [LiveOSWidgetCategory: [String]]) {
        lock.lock()
        defer { lock.unlock() }
        guard !initialized else { return }
        initialized = true
        guard let emb = NLEmbedding.wordEmbedding(for: .english) else { return }
        self.embedding = emb
        let dim = emb.dimension
        guard dim > 0 else { return }

        for (cat, words) in prototypes {
            var sum = [Double](repeating: 0, count: dim)
            var count = 0
            for w in words {
                if let vec = emb.vector(for: w), vec.count == dim {
                    vDSP_vaddD(sum, 1, vec, 1, &sum, 1, vDSP_Length(dim))
                    count += 1
                }
            }
            if count > 0, let unit = normalize(sum) {
                centroids[cat] = unit
            }
        }
    }

    /// Computes normalized cosine similarity (-1...1) between a clause's content words and a category centroid.
    func similarity(contentWords: [String], to category: LiveOSWidgetCategory) -> Double {
        guard !contentWords.isEmpty else { return 0 }
        lock.lock()
        let emb = embedding
        let centroid = centroids[category]
        lock.unlock()
        guard let emb, let centroid else { return 0 }

        let dim = centroid.count
        var avg = [Double](repeating: 0, count: dim)
        var found = 0
        for w in contentWords {
            if let vec = emb.vector(for: w), vec.count == dim {
                vDSP_vaddD(avg, 1, vec, 1, &avg, 1, vDSP_Length(dim))
                found += 1
            }
        }
        guard found > 0, let unit = normalize(avg) else { return 0 }
        var dot = 0.0
        vDSP_dotprD(unit, 1, centroid, 1, &dot, vDSP_Length(dim))
        return dot
    }

    private func normalize(_ v: [Double]) -> [Double]? {
        var sqSum = 0.0
        vDSP_svesqD(v, 1, &sqSum, vDSP_Length(v.count))
        let norm = sqrt(sqSum)
        guard norm > 1e-9 else { return nil }
        var inv = 1.0 / norm
        var out = [Double](repeating: 0, count: v.count)
        vDSP_vsmulD(v, 1, &inv, &out, 1, vDSP_Length(v.count))
        return out
    }
}

// MARK: - Concept Rule Schema (108 Lexicon-Driven Domains)

enum NegationPolicy {
    case veto              // Negated hit is discarded ("It's not Christmas", "Don't shop at Neiman's")
    case invertPolarity    // Negated hit stays valid with inverted polarity ("can't sleep" -> Awake, "no signal" -> Offline)
    case allow             // Negation does not cancel ("never forget" -> Reminders)
}

struct CoOccurrencePair {
    let groupA: [String]
    let groupB: [String]
    let weight: Double
}

struct CompiledCoOccurrencePair {
    let groupA: [(raw: String, tokens: [String])]
    let groupB: [(raw: String, tokens: [String])]
    let weight: Double
}

struct ConceptProfile {
    let category: LiveOSWidgetCategory
    let strongPhrases: [(raw: String, tokens: [String])]
    let mediumPhrases: [(raw: String, tokens: [String])]
    let strongWords: [String]
    let requiredWordPOS: Set<NLTag>?
    let contextPairs: [CompiledCoOccurrencePair]
    let boosters: [String]
    let vetoSenses: Set<SemanticSense>
    let vetoWords: [String]
    let negationPolicy: NegationPolicy
    let negativeMarkers: [(raw: String, tokens: [String])]
    let strongPhraseWeight: Double
    let mediumPhraseWeight: Double
    let strongWordWeight: Double
    let prototypes: [String]
    // Fast pre-computed trigger vocabulary for O(1) quick-skip when a clause has ZERO overlapping words!
    let quickVocab: Set<String>

    init(
        _ category: LiveOSWidgetCategory,
        strongPhrases: [String] = [],
        mediumPhrases: [String] = [],
        strongWords: [String] = [],
        requiredWordPOS: Set<NLTag>? = nil,
        contextPairs: [CoOccurrencePair] = [],
        boosters: [String] = [],
        vetoSenses: Set<SemanticSense> = [],
        vetoWords: [String] = [],
        negationPolicy: NegationPolicy = .veto,
        negativeMarkers: [String] = [],
        strongPhraseWeight: Double = 0.91,
        mediumPhraseWeight: Double = 0.84,
        strongWordWeight: Double = 0.81,
        prototypes: [String] = []
    ) {
        self.category = category
        let cStrong = strongPhrases.map { ($0, LyricLinguisticParser.tokenizeQueryPhrase($0)) }.filter { !$0.1.isEmpty }
        let cMed = mediumPhrases.map { ($0, LyricLinguisticParser.tokenizeQueryPhrase($0)) }.filter { !$0.1.isEmpty }
        let cNeg = negativeMarkers.map { ($0, LyricLinguisticParser.tokenizeQueryPhrase($0)) }.filter { !$0.1.isEmpty }
        let cPairs = contextPairs.map { pair in
            CompiledCoOccurrencePair(
                groupA: pair.groupA.map { ($0, LyricLinguisticParser.tokenizeQueryPhrase($0)) }.filter { !$0.1.isEmpty },
                groupB: pair.groupB.map { ($0, LyricLinguisticParser.tokenizeQueryPhrase($0)) }.filter { !$0.1.isEmpty },
                weight: pair.weight
            )
        }
        self.strongPhrases = cStrong
        self.mediumPhrases = cMed
        self.strongWords = strongWords
        self.requiredWordPOS = requiredWordPOS
        self.contextPairs = cPairs
        self.boosters = boosters
        self.vetoSenses = vetoSenses
        self.vetoWords = vetoWords
        self.negationPolicy = negationPolicy
        self.negativeMarkers = cNeg
        self.strongPhraseWeight = strongPhraseWeight
        self.mediumPhraseWeight = mediumPhraseWeight
        self.strongWordWeight = strongWordWeight
        self.prototypes = prototypes

        var qv = Set<String>()
        for (_, t) in cStrong { if let f = t.first { qv.insert(f) } }
        for (_, t) in cMed { if let f = t.first { qv.insert(f) } }
        for w in strongWords { qv.insert(w) }
        for p in cPairs {
            for (_, t) in p.groupA { if let f = t.first { qv.insert(f) } }
        }
        self.quickVocab = qv
    }
}

// MARK: - Stage 3: Hybrid Semantic Concept Model (All 115 Widget Categories)

enum LyricSemanticModel {

    static let worldCities: [String] = [
        "miami", "paris", "tokyo", "london", "dubai", "atlanta", "nyc", "chicago", "houston",
        "dallas", "vegas", "seattle", "toronto", "vancouver", "rome", "milan", "barcelona",
        "ibiza", "cancun", "cabo", "bali", "hawaii", "maui", "lagos", "jamaica", "bahamas",
        "bermuda", "turks", "seaside", "monaco", "amsterdam", "france", "italy", "japan"
    ]

    static let flightVerbs: [String] = [
        "flight", "fly", "flying", "flew", "jet", "plane", "airplane", "airport", "boarding",
        "book", "booked", "booking", "takeoff", "touchdown", "trip", "passport", "layover",
        "terminal", "runway", "wheels", "first class", "business class", "g5", "private"
    ]

    static let luxuryBrands: [String] = [
        "gucci", "prada", "dior", "chanel", "cartier", "rolex", "patek", "birkin", "hermes",
        "goyard", "audemars", "louis", "balenciaga", "givenchy", "amiri", "celine", "versace",
        "fendi", "burberry", "louboutin", "bottega", "moncler", "margiela", "vetements", "ysl",
        "richardmille"
    ]

    // MARK: Master Concept Profiles (All 108 Lexicon Categories + 7 Specialists = 115 Total!)

    static let profiles: [ConceptProfile] = [
        // --- CORE BESPOKE CATEGORIES ---

        ConceptProfile(
            .maps,
            strongPhrases: [
                "pull up", "pulled up", "pulling up", "pulling off", "on my way", "on the way",
                "drop the pin", "drop a pin", "pin drop", "send the pin", "share the pin",
                "drop a location", "send the address", "outside your", "at your house", "right outside",
                "slide through", "where you at", "turn left", "turn right", "around the corner",
                "across town", "across the city", "drive home", "head home", "headed home",
                "in traffic", "on the run", "down the block", "on the block", "riding down", "driving down"
            ],
            mediumPhrases: ["we in miami", "we in paris", "we in atlanta", "we in london", "we in dubai", "we in tokyo", "we in vegas", "we in la", "we in nyc"],
            strongWords: ["relocate", "surrounded", "gps", "maps", "address", "destination", "directions", "navigation", "detour", "boulevard", "highway", "interstate", "omw"],
            contextPairs: [
                CoOccurrencePair(groupA: ["riding", "driving", "rolling", "pull", "pulled", "headed", "coming"], groupB: ["road", "street", "avenue", "boulevard", "block", "crib", "house", "hotel", "city"], weight: 0.88)
            ],
            boosters: ["outside", "pin", "location", "route", "street", "road", "city", "hotel", "mansion", "crib"],
            strongPhraseWeight: 0.92, mediumPhraseWeight: 0.83, strongWordWeight: 0.83,
            prototypes: ["navigation", "map", "street", "driving", "location", "arrival", "route", "highway"]
        ),

        ConceptProfile(
            .wallet,
            strongPhrases: [
                "apple pay", "tap to pay", "swipe the card", "swipe my card", "credit card", "debit card",
                "black card", "paid in full", "cash out", "make it rain", "making it rain",
                "hundred bands", "blue faces", "blue hundreds", "dead presidents", "dollar signs",
                "run up a check", "check the balance", "big spender", "money talks", "cash only",
                "chrome hearts", "louis vuitton", "rick owens", "bust down", "on my tab",
                "make an expense", "get money", "getting money", "get paid", "getting paid",
                "about them digits", "money larger", "chase the bands", "throw 50", "ran a million"
            ],
            mediumPhrases: ["spend it", "pay for", "in my safe", "bought her", "bought a", "cost a lot", "money grew", "money came"],
            strongWords: ["cash", "money", "dollars", "cents", "expense", "bands", "racks", "wallet", "checkout", "atm", "mortgage", "birkin", "hermes", "goyard", "gucci", "prada", "dior", "chanel", "cartier", "rolex", "patek", "audemars"],
            contextPairs: [
                CoOccurrencePair(groupA: ["bought", "buy", "cop", "copped", "spend", "spent", "paid", "cost", "rocking"], groupB: luxuryBrands, weight: 0.90),
                CoOccurrencePair(groupA: ["throw", "count", "counting", "stack", "stacking", "ran", "made", "got"], groupB: ["thousand", "million", "billion", "hundreds", "bands", "racks", "cash", "money", "digits"], weight: 0.89)
            ],
            boosters: ["money", "cash", "paid", "spend", "rich", "thousand", "million", "card", "safe", "bands", "racks"],
            vetoSenses: [.nonMoneyPay, .sharedMealIdiom],
            vetoWords: ["views", "streams", "followers", "miles", "receipts", "screenshot"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.91, mediumPhraseWeight: 0.84, strongWordWeight: 0.80,
            prototypes: ["money", "payment", "wallet", "cash", "dollar", "luxury", "purchase", "credit"]
        ),

        ConceptProfile(
            .stocks,
            strongPhrases: [
                "real estate", "credit line", "stock market", "wall street", "net worth", "generational wealth",
                "i broke", "was broke", "stay broke", "go broke", "going broke", "so broke", "dead broke",
                "still broke", "empty pockets", "broke boy"
            ],
            strongWords: ["invest", "investment", "stock", "stocks", "portfolio", "profit", "equity", "dividend", "debt", "asset", "polymarket"],
            boosters: ["market", "shares", "wealth", "rich", "million", "billion", "returns"],
            vetoSenses: [.nonMoneyBroke, .sharedMealIdiom],
            negationPolicy: .allow,
            negativeMarkers: ["broke", "debt", "empty", "down", "loss", "crash"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.86,
            prototypes: ["stock", "investment", "finance", "profit", "market", "wealth", "equity", "debt"]
        ),

        ConceptProfile(
            .boardingPass,
            strongPhrases: [
                "private jet", "private plane", "private flight", "first class", "business class",
                "carry on", "wheels up", "mile high", "window seat", "fly out", "flew out",
                "take flight", "catch a flight", "catch a jet", "book a flight", "take a flight",
                "take a trip", "different city", "brand new city", "30000 feet", "jets through the sky"
            ],
            mediumPhrases: ["las vegas", "new york", "been in turks", "out to london", "out to paris", "out to miami"],
            strongWords: ["flight", "jet", "jets", "airplane", "airport", "terminal", "boarding", "g5", "layover", "runway"],
            contextPairs: [
                CoOccurrencePair(groupA: flightVerbs, groupB: worldCities, weight: 0.94),
                CoOccurrencePair(groupA: ["fly", "flying", "flew", "flight", "jet", "plane", "trip", "vacation"], groupB: ["city", "sky", "clouds", "away", "out", "overseas", "island"], weight: 0.88)
            ],
            boosters: ["airport", "gate", "seat", "boarding", "passport", "sky", "jet", "flight"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.93, mediumPhraseWeight: 0.85, strongWordWeight: 0.87,
            prototypes: ["flight", "airplane", "airport", "travel", "boarding", "jet", "vacation", "pilot"]
        ),

        ConceptProfile(
            .gameCenter,
            strongPhrases: [
                "nobody better", "no one better", "aint nobody better", "not nobody better",
                "better than everybody", "better than everyone", "better than all",
                "number one", "first place", "top of the mountain", "king of the hill",
                "top of the charts", "hall of fame", "level up", "next level", "high score",
                "highscore", "game over", "final boss", "win streak", "no competition",
                "not compete", "league of my own", "where is the goat"
            ],
            strongWords: ["trophy", "champion", "champ", "undefeated", "unbeaten", "untouchable", "unstoppable", "unbeatable", "goated", "goat", "mvp", "scoreboard"],
            boosters: ["win", "winner", "crown", "king", "boss", "level", "rank", "top"],
            vetoSenses: [.nonGameBetter],
            negationPolicy: .allow,
            strongPhraseWeight: 0.93, strongWordWeight: 0.86,
            prototypes: ["trophy", "champion", "winner", "achievement", "victory", "leaderboard", "undefeated", "rank"]
        ),

        ConceptProfile(
            .weather,
            strongPhrases: ["pouring rain", "rainy day", "sunny day", "heat wave", "below zero", "forecast says", "cloudy weather"],
            strongWords: ["weather", "forecast", "degrees", "umbrella", "rain", "rainy", "raining", "drenched", "drizzling", "storm", "stormy", "thunder", "lightning", "snow", "snowing", "blizzard", "hail", "freezing", "winter", "sunny", "sunshine", "heatwave", "cloudy", "foggy", "hurricane", "tornado", "monsoon"],
            boosters: ["sky", "clouds", "cold", "hot", "wind", "outside", "wet"],
            vetoSenses: [.nonWeatherCold, .moneySlang, .jewelryFreeze],
            negationPolicy: .veto,
            strongPhraseWeight: 0.90, strongWordWeight: 0.82,
            prototypes: ["weather", "rain", "storm", "snow", "sunshine", "thunder", "forecast", "clouds"]
        ),

        ConceptProfile(
            .noiseMeter,
            strongPhrases: [
                "turn it up", "too loud", "max volume", "turn the volume", "heavy bass",
                "speakers blowing", "blown speakers", "gang gang", "make some noise", "bass drop"
            ],
            strongWords: ["loud", "noise", "scream", "screaming", "yell", "yelling", "speaker", "speakers", "808s", "decibels"],
            boosters: ["bass", "crowd", "concert", "volume", "subwoofer", "club"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.87, strongWordWeight: 0.80,
            prototypes: ["loud", "volume", "noise", "speaker", "bass", "scream", "sound", "music"]
        ),

        ConceptProfile(
            .reminders,
            strongPhrases: ["on my own", "do my own", "by myself", "self made", "no handouts", "never forget", "make a promise", "not forget", "keep that in mind"],
            strongWords: ["checklist", "reminder", "reminders", "promised"],
            boosters: ["focus", "goals", "plan", "list", "done"],
            negationPolicy: .allow,
            strongPhraseWeight: 0.83, strongWordWeight: 0.81,
            prototypes: ["reminder", "checklist", "promise", "remember", "task", "independent", "goal"]
        ),

        ConceptProfile(
            .smartHome,
            strongPhrases: ["by the lake", "room by the", "new house", "big house", "lights on", "all lit", "penthouse suite", "lakehouse", "oceanfront", "waterfront", "bought a condo"],
            strongWords: ["mansion", "penthouse", "crib", "villa", "castle", "palace", "estate", "chandelier", "balcony", "condo"],
            boosters: ["rooms", "house", "home", "floor", "lights", "pool", "yard"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.86, strongWordWeight: 0.83,
            prototypes: ["mansion", "house", "home", "penthouse", "rooms", "lights", "architecture", "estate"]
        ),

        ConceptProfile(
            .doorbell,
            strongPhrases: ["front door", "back door", "at the door", "place of residence", "ring camera", "security cam", "at the gate", "buzz me in", "someone outside", "knocking on the door", "knock at the door"],
            strongWords: ["doorbell", "residence", "porch", "intercom"],
            boosters: ["door", "knock", "outside", "gate", "camera", "motion"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.88, strongWordWeight: 0.86,
            prototypes: ["doorbell", "door", "porch", "gate", "security", "visitor", "knock", "entrance"]
        ),

        ConceptProfile(
            .targetRadar,
            strongPhrases: ["dead aim", "smith wesson", "on target", "locked in", "never miss", "not miss", "in my sights", "red dot"],
            strongWords: ["sharpshooter", "aim", "target", "sniper", "radar", "bullseye"],
            boosters: ["accuracy", "shot", "scope", "lock", "hit"],
            negationPolicy: .invertPolarity,
            strongPhraseWeight: 0.87, strongWordWeight: 0.82,
            prototypes: ["target", "aim", "radar", "accuracy", "sniper", "bullseye", "precision", "scope"]
        ),

        ConceptProfile(
            .tradeOffer,
            strongPhrases: ["fair trade", "losing friends", "finding peace", "trade it all", "in return"],
            strongWords: ["trade", "sacrifice"],
            boosters: ["exchange", "offer", "deal", "peace", "friends"],
            vetoSenses: [.nonProverbSpeech],
            negationPolicy: .veto,
            strongPhraseWeight: 0.90, strongWordWeight: 0.83,
            prototypes: ["trade", "exchange", "barter", "sacrifice", "deal", "offer", "peace"]
        ),

        ConceptProfile(
            .heartPulse,
            strongPhrases: ["heart beat", "heart racing", "heart race", "heart attack", "heart beating", "chest pounding", "pulse racing", "skip a beat"],
            strongWords: ["heartbeat", "pulse", "adrenaline", "cardiac", "bpm"],
            boosters: ["chest", "racing", "fast", "beating", "alive"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.88, strongWordWeight: 0.86,
            prototypes: ["heartbeat", "pulse", "cardiac", "adrenaline", "chest", "medical", "rhythm"]
        ),

        ConceptProfile(
            .odometer,
            strongPhrases: [
                "dropping the top", "drop the top", "drop top", "top down", "big wheels", "keep rolling",
                "switch lanes", "in the whip", "fast lane", "hit the gas", "pedal to", "cruise control",
                "midnight drive", "stretch sedan", "no roof", "brand new ride", "in that coupe", "in the coupe"
            ],
            strongWords: ["convertible", "coupe", "whip", "lamborghini", "porsche", "ferrari", "mercedes", "bmw", "tesla", "sedan", "tire"],
            boosters: ["drive", "driving", "rolling", "zooming", "wheels", "road", "lanes", "car", "tint"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.87, strongWordWeight: 0.82,
            prototypes: ["car", "driving", "highway", "coupe", "vehicle", "wheels", "cruise", "convertible"]
        ),

        ConceptProfile(
            .growth,
            strongPhrases: ["grew up out", "turn to soil", "turned to soil", "from the mud", "plant a seed", "watched it grow"],
            strongWords: ["soil", "seed", "bloom", "roots", "garden", "sprout"],
            boosters: ["grow", "grew", "dirt", "mud", "flowers", "tree"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.86, strongWordWeight: 0.82,
            prototypes: ["plant", "grow", "soil", "seed", "bloom", "roots", "nature", "garden"]
        ),

        ConceptProfile(
            .clock,
            strongPhrases: [
                "wake up", "woke up", "late night", "all night", "no sleep", "not sleep",
                "running late", "freeze time", "in the morning", "at midnight", "2 in the morning",
                "3 in the morning", "4 in the morning", "5 in the morning", "1 am", "2 am", "3 am", "4 am", "5 am", "6 am", "12 am"
            ],
            strongWords: ["alarm", "midnight", "insomnia", "snooze", "clock", "24/7", "1am", "2am", "3am", "4am", "5am", "6am", "12am"],
            boosters: ["time", "morning", "night", "hour", "late", "early", "bed"],
            vetoSenses: [.nonAlarmWake],
            negationPolicy: .invertPolarity,
            negativeMarkers: ["no sleep", "not sleep", "insomnia", "late", "out of time"],
            strongPhraseWeight: 0.85, strongWordWeight: 0.83,
            prototypes: ["clock", "alarm", "midnight", "morning", "time", "night", "hour", "snooze"]
        ),

        ConceptProfile(
            .battery,
            strongPhrases: ["out of energy", "no energy", "low battery", "fully charged", "running on fumes", "empty tank", "burned out", "burnt out", "good energy", "high voltage"],
            strongWords: ["battery", "recharge", "drained", "exhausted", "voltage", "supercharged"],
            boosters: ["energy", "power", "charge", "dead", "low", "full"],
            negationPolicy: .invertPolarity,
            negativeMarkers: ["low", "out", "no", "fumes", "empty", "burned", "burnt", "drained", "exhausted"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.82,
            prototypes: ["battery", "energy", "power", "charge", "drained", "exhausted", "electric"]
        ),

        ConceptProfile(
            .camera,
            strongPhrases: ["red carpet", "close up", "lights camera", "flashing lights", "cover shoot", "take a pic", "take a picture", "cameras flashing", "save that image"],
            strongWords: ["camera", "cameras", "camcorder", "photo", "photos", "selfie", "paparazzi", "photoshoot", "polaroid", "shutter", "lens"],
            boosters: ["flash", "flashing", "pose", "picture", "frame", "image", "smile"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.87, strongWordWeight: 0.83,
            prototypes: ["camera", "photo", "photography", "flash", "paparazzi", "portrait", "lens", "selfie"]
        ),

        ConceptProfile(
            .calendar,
            strongPhrases: ["new year", "spring break", "summer time", "my birthday", "your birthday", "every day halloween", "its halloween"],
            strongWords: ["birthday", "anniversary", "valentine", "christmas", "halloween", "graduation", "weekend", "friday", "saturday", "sunday", "october", "december", "july", "june", "january"],
            boosters: ["date", "day", "month", "year", "holiday", "party", "celebrate"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.86, strongWordWeight: 0.79,
            prototypes: ["calendar", "birthday", "holiday", "weekend", "anniversary", "date", "schedule", "festival"]
        ),

        ConceptProfile(
            .fitness,
            strongPhrases: ["work out", "push ups", "in the gym", "no pain no gain", "hitting the gym"],
            strongWords: ["gym", "workout", "sweat", "sprint", "marathon", "cardio", "stamina", "pushups", "sparring", "treadmill"],
            boosters: ["train", "training", "muscle", "weights", "run", "fit", "strong"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.85, strongWordWeight: 0.82,
            prototypes: ["gym", "workout", "fitness", "exercise", "cardio", "running", "athlete", "sweat"]
        ),

        ConceptProfile(
            .focus,
            strongPhrases: ["do not disturb", "airplane mode", "on silent", "phone on silent", "leave me alone", "in my zone", "need space", "no distractions", "off the grid", "protect my peace", "clear my head", "not do phones"],
            strongWords: ["dnd", "unbothered", "meditate", "offline", "zen"],
            boosters: ["quiet", "silent", "alone", "peace", "zone", "focus"],
            negationPolicy: .allow,
            strongPhraseWeight: 0.87, strongWordWeight: 0.83,
            prototypes: ["focus", "quiet", "silent", "peace", "alone", "meditate", "unbothered", "zone"]
        ),

        ConceptProfile(
            .airdrop,
            strongPhrases: ["airdrop", "air drop", "send it over"],
            strongWords: ["airdrop"],
            boosters: ["file", "photo", "share", "send", "phone"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.88, strongWordWeight: 0.88,
            prototypes: ["share", "transfer", "wireless", "send", "file", "iphone"]
        ),

        ConceptProfile(
            .notes,
            strongPhrases: ["wrote a letter", "write a letter", "dear diary", "write it down", "blank space", "write your name"],
            strongWords: ["diary", "notebook", "poetry", "poem", "scrapbook"],
            boosters: ["write", "wrote", "page", "pen", "paper", "letter"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.85, strongWordWeight: 0.81,
            prototypes: ["notes", "diary", "letter", "writing", "notebook", "poem", "paper"]
        ),

        ConceptProfile(
            .dining,
            strongPhrases: [
                "broke bread", "break bread", "breaking bread", "at the table", "same table",
                "dinner table", "table for", "eat together", "grab a bite", "five star", "michelin",
                "room service", "last supper", "pour up", "poured up", "don julio", "clase azul",
                "waffle house", "chick fil a", "green tea"
            ],
            strongWords: ["dinner", "lunch", "breakfast", "supper", "feast", "meal", "restaurant", "steakhouse", "chef", "pasta", "steak", "wagyu", "lobster", "sushi", "taco", "pizza", "brunch", "champagne", "henny", "hennessy", "casamigos", "tequila", "coffee", "latte", "matcha", "cheers", "nobu", "benihana", "wingstop", "popeyes"],
            boosters: ["eat", "table", "food", "drink", "glass", "bottle", "wine", "plate"],
            vetoWords: ["cashapp", "venmo", "zelle"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.94, strongWordWeight: 0.82,
            prototypes: ["dinner", "restaurant", "food", "meal", "champagne", "steak", "table", "drink"]
        ),

        ConceptProfile(
            .vinyl,
            strongPhrases: ["drop the album", "drop the tape", "in the booth", "in the studio", "sold out", "crowd singing", "yo pierre", "on the beat"],
            strongWords: ["album", "studio", "vinyl", "melody", "microphone", "freestyle", "808", "autotune", "booth", "encore", "mixtape", "deluxe", "tracklist"],
            boosters: ["music", "beat", "record", "track", "bars", "verse", "vocal", "producer"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.85, strongWordWeight: 0.79,
            prototypes: ["studio", "album", "vinyl", "music", "microphone", "recording", "producer", "melody"]
        ),

        ConceptProfile(
            .fashion,
            strongPhrases: [
                "clean fit", "dressed up", "all black", "red bottoms", "off white", "saint laurent",
                "new watch", "gold watch", "diamond ring", "put a ring on", "fashion demon", "fashion killer",
                "designer clothes", "stay fitted", "calvin klein", "walk in my closet", "put on balenciaga",
                "rocking chanel", "my clothes cost"
            ],
            strongWords: ["drip", "outfit", "heels", "loafers", "jacket", "hoodie", "tuxedo", "necklace", "bracelet", "shades", "designer", "amiri", "balmain", "ysl", "bottega", "celine", "versace", "fendi", "burberry", "louboutin", "givenchy", "balenciaga", "moncler", "margiela", "vetements", "fashion", "closet", "fitted"],
            requiredWordPOS: nil,
            boosters: ["clothes", "wear", "wearing", "rocking", "fit", "style", "fly", "brand"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.88, strongWordWeight: 0.82,
            prototypes: ["fashion", "designer", "outfit", "clothes", "style", "luxury", "runway", "wardrobe"]
        ),

        ConceptProfile(
            .socialFeed,
            strongPhrases: [
                "unfollow", "block me", "blocked me", "block you", "blocked you", "block her", "block him",
                "hit block", "cut you off", "cut them off", "delete my number",
                "follow me", "follow you", "following me", "follow back", "blue check", "double tap",
                "thumbs up", "like my post", "go viral", "went viral", "comment section", "cut the fake"
            ],
            strongWords: ["viral", "trending", "follower", "followers", "verified", "clout", "repost"],
            boosters: ["post", "feed", "social", "online", "likes", "profile", "account"],
            vetoSenses: [.nonSocialBlock],
            negationPolicy: .veto,
            strongPhraseWeight: 0.88, strongWordWeight: 0.83,
            prototypes: ["social", "followers", "viral", "trending", "profile", "post", "feed", "block"]
        ),

        ConceptProfile(
            .arcadeGame,
            strongPhrases: [
                "hide and seek", "nowhere to hide", "crawl space", "hiding spot",
                "block me from my", "health bar", "full health", "extra life", "extra lives",
                "nine lives", "9 lives", "god mode",
                "roll the dice", "rolling dice", "high stakes", "place a bet", "take a gamble",
                "hit the jackpot", "poker face", "double or nothing", "all in",
                "run up the score", "up the score", "fourth quarter", "4th quarter", "buzzer beater",
                "slam dunk", "game seven", "game 7", "in the finals"
            ],
            strongWords: ["immortality", "immortal", "invincible", "shield", "armor", "gamble", "dice", "casino", "poker", "blackjack", "jackpot", "roulette", "slots", "overtime", "playoffs"],
            boosters: ["game", "score", "bet", "win", "lives", "hp", "round"],
            vetoSenses: [.nonCasinoAllIn, .nonGameBetter],
            negationPolicy: .veto,
            strongPhraseWeight: 0.89, strongWordWeight: 0.83,
            prototypes: ["game", "arcade", "casino", "dice", "shield", "score", "playoffs", "poker"]
        ),

        ConceptProfile(
            .scanner,
            strongPhrases: ["one of one", "1 of 1", "one of a kind", "copy me", "steal my flow", "biting my", "fake ones"],
            strongWords: ["imitation", "copycat", "clone", "original"],
            boosters: ["fake", "real", "copy", "copies", "authentic", "unique"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.90, strongWordWeight: 0.85,
            prototypes: ["original", "copy", "clone", "imitation", "authentic", "duplicate", "scan"]
        ),

        ConceptProfile(
            .voiceMemo,
            strongPhrases: ["voice memo", "hear me out", "listen close", "tell you a secret", "keep a secret", "whisper in my", "off my chest"],
            strongWords: ["whisper", "confess", "confession", "secret", "secrets"],
            boosters: ["voice", "record", "listen", "quiet", "truth"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.86, strongWordWeight: 0.81,
            prototypes: ["whisper", "secret", "confession", "voice", "recording", "memo", "audio"]
        ),

        ConceptProfile(
            .translate,
            strongPhrases: ["mi amor", "como estas", "te amo", "cest la vie", "au revoir", "por favor", "speak my language", "love language", "oui oui"],
            strongWords: ["hola", "mami", "papi", "bonjour", "merci", "ciao", "translate", "bilingual"],
            boosters: ["spanish", "french", "italian", "language", "foreign"],
            negationPolicy: .allow,
            strongPhraseWeight: 0.87, strongWordWeight: 0.83,
            prototypes: ["language", "translate", "spanish", "french", "foreign", "bilingual"]
        ),

        ConceptProfile(
            .compass,
            strongPhrases: ["lost my way", "find my way", "which way", "east side", "west side", "north side", "south side"],
            strongWords: ["compass", "eastside", "westside", "northside", "southside"],
            boosters: ["direction", "north", "south", "east", "west", "home", "lost"],
            negationPolicy: .allow,
            strongPhraseWeight: 0.84, strongWordWeight: 0.82,
            prototypes: ["compass", "direction", "north", "south", "east", "west", "navigation"]
        ),

        ConceptProfile(
            .calculator,
            strongPhrases: ["add it up", "do the math", "counting up", "double up", "triple up", "run the numbers", "numbers not lie"],
            strongWords: ["math", "calculate", "calculator", "multiply", "equation"],
            boosters: ["numbers", "count", "sum", "total", "figures"],
            negationPolicy: .allow,
            strongPhraseWeight: 0.84, strongWordWeight: 0.82,
            prototypes: ["math", "calculate", "numbers", "equation", "count", "multiply", "sum"]
        ),

        ConceptProfile(
            .radio,
            strongPhrases: ["on the radio", "tuned in", "same frequency", "on air", "change the channel", "my station"],
            strongWords: ["radio", "frequency", "broadcast"],
            boosters: ["fm", "station", "channel", "tune", "wave", "signal"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.86, strongWordWeight: 0.83,
            prototypes: ["radio", "broadcast", "frequency", "station", "channel", "music", "airwaves"]
        ),

        ConceptProfile(
            .screenTime,
            strongPhrases: ["on my mind", "all day long", "screen time", "phone all day", "on my phone", "online all"],
            strongWords: ["scrolling"],
            boosters: ["hours", "daily", "screen", "phone", "mind", "day"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.82, strongWordWeight: 0.78,
            prototypes: ["screen", "phone", "hours", "daily", "mind", "scrolling", "usage"]
        ),

        ConceptProfile(
            .faceID,
            strongPhrases: ["face id", "let you in", "locked up", "locked away", "keep it locked", "keys to my", "key to my", "unlock my", "in the vault"],
            strongWords: ["unlock", "vault", "passcode", "password"],
            boosters: ["lock", "locked", "key", "security", "access", "safe"],
            negationPolicy: .invertPolarity,
            negativeMarkers: ["locked", "closed", "denied"],
            strongPhraseWeight: 0.85, strongWordWeight: 0.83,
            prototypes: ["lock", "unlock", "password", "vault", "security", "access", "key"]
        ),

        // --- 72 EXTENDED CATEGORIES ---

        // Group 1: Communication & Social
        ConceptProfile(
            .mail,
            strongPhrases: ["check my email", "in my inbox", "unread email", "sent an email", "fan mail", "love letter", "signed sealed"],
            strongWords: ["email", "emails", "inbox", "gmail", "mailbox", "spam", "newsletter"],
            boosters: ["mail", "send", "unread", "letter", "message"],
            strongPhraseWeight: 0.88, strongWordWeight: 0.85,
            prototypes: ["email", "inbox", "mail", "letter", "envelope", "message"]
        ),
        ConceptProfile(
            .facetime,
            strongPhrases: ["facetime video", "video call", "on facetime", "facetime me", "facetime you", "see your face on", "camera on", "face to face"],
            strongWords: ["facetime", "webcam", "zoom"],
            boosters: ["video", "face", "call", "screen", "camera"],
            strongPhraseWeight: 0.93, strongWordWeight: 0.90,
            prototypes: ["facetime", "video", "call", "face", "camera", "chat"]
        ),
        ConceptProfile(
            .snapchat,
            strongPhrases: ["snap me", "on snap", "snap streak", "lost our streak", "saved in chat", "ghosted on snap"],
            strongWords: ["snapchat", "bitmoji"],
            boosters: ["streak", "chat", "snap", "ghost", "flame"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.89,
            prototypes: ["snapchat", "streak", "photo", "chat", "social", "filter"]
        ),
        ConceptProfile(
            .instagram,
            strongPhrases: ["instagram story", "close friends", "on the instagram", "on instagram", "tagged me", "posted a pic", "post a pic", "slide in my dm"],
            strongWords: ["instagram", "reels", "selfies"],
            boosters: ["story", "pic", "post", "like", "tag", "dm"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.88,
            prototypes: ["instagram", "photo", "story", "selfie", "social", "post", "followers"]
        ),
        ConceptProfile(
            .tiktok,
            strongPhrases: ["for you page", "on tiktok", "tik tok", "dance trend", "tiktok live"],
            strongWords: ["tiktok", "fyp"],
            boosters: ["trend", "viral", "dance", "sound", "views"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.90,
            prototypes: ["tiktok", "video", "viral", "dance", "trend", "social"]
        ),
        ConceptProfile(
            .twitterX,
            strongPhrases: ["quote tweet", "on the timeline", "trending topic", "tweet about"],
            strongWords: ["tweet", "tweeted", "tweets", "tweeting", "twitter", "subtweet", "ratioed", "hashtag"],
            boosters: ["timeline", "trending", "post", "repost"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.88,
            prototypes: ["twitter", "tweet", "post", "timeline", "trending", "social"]
        ),
        ConceptProfile(
            .discord,
            strongPhrases: ["voice channel", "in the server", "hop on discord", "muted mic", "join voicechat"],
            strongWords: ["discord", "headset"],
            boosters: ["server", "voice", "mic", "lobby", "gaming", "chat"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.87,
            prototypes: ["discord", "voice", "gaming", "server", "chat", "headset"]
        ),
        ConceptProfile(
            .datingMatch,
            strongPhrases: ["swipe right", "swipe left", "its a match", "super like", "dating app", "first date", "blind date"],
            strongWords: ["tinder", "hinge", "bumble", "situationship", "soulmates"],
            boosters: ["match", "date", "swipe", "love", "crush"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.88,
            prototypes: ["dating", "match", "romance", "swipe", "crush", "couple"]
        ),
        ConceptProfile(
            .groupPoll,
            strongPhrases: ["take a vote", "vote on", "majority rules", "raise your hand", "hands up if", "whos with me"],
            strongWords: ["poll", "ballot", "voting", "unanimous"],
            boosters: ["vote", "majority", "yes", "hands", "crowd"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.84,
            prototypes: ["vote", "poll", "ballot", "majority", "election", "choice"]
        ),
        ConceptProfile(
            .beReal,
            strongPhrases: ["time to be real", "keep it real", "be real with me", "dual camera", "no filter"],
            strongWords: ["bereal", "unfiltered"],
            boosters: ["real", "authentic", "camera", "filter"],
            strongPhraseWeight: 0.85, strongWordWeight: 0.86,
            prototypes: ["authentic", "camera", "real", "photo", "filter", "candid"]
        ),

        // Group 2: Travel, Rides & Transit
        ConceptProfile(
            .rideshare,
            strongPhrases: ["uber black", "black truck", "sprinter van", "in the sprinter", "back seat", "in the backseat", "hail a cab", "yellow cab", "pull up maybach"],
            strongWords: ["uber", "lyft", "chauffeur", "limousine", "limo", "sprinter", "maybach"],
            boosters: ["ride", "driver", "cab", "pickup", "truck", "van", "suv"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.88,
            prototypes: ["uber", "taxi", "driver", "ride", "car", "chauffeur", "pickup"]
        ),
        ConceptProfile(
            .subway,
            strongPhrases: ["catch the train", "last train", "midnight train", "next stop", "express train", "on the subway", "train station"],
            strongWords: ["subway", "metro", "train", "railroad", "locomotive", "trolley"],
            boosters: ["station", "platform", "tracks", "stop", "express"],
            strongPhraseWeight: 0.88, strongWordWeight: 0.85,
            prototypes: ["train", "subway", "metro", "station", "railroad", "transit"]
        ),
        ConceptProfile(
            .parking,
            strongPhrases: ["parked outside", "double parked", "parking lot", "parking garage", "pull in the garage", "valet parking"],
            strongWords: ["valet"],
            contextPairs: [
                CoOccurrencePair(groupA: ["parked", "garage", "driveway", "lot"], groupB: ["car", "whip", "coupe", "outside", "keys", "front"], weight: 0.86)
            ],
            boosters: ["car", "spot", "parked", "outside", "garage"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.85,
            prototypes: ["parking", "garage", "valet", "car", "driveway", "lot"]
        ),
        ConceptProfile(
            .gasFuel,
            strongPhrases: ["gas station", "fill the tank", "full tank", "out of gas", "step on the gas", "premium gas", "running on empty"],
            strongWords: ["gasoline", "diesel", "supercharger", "octane", "refuel"],
            boosters: ["fuel", "tank", "pump", "gas", "empty", "range"],
            negationPolicy: .invertPolarity,
            negativeMarkers: ["out", "empty", "low"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.88,
            prototypes: ["gas", "fuel", "tank", "engine", "gasoline", "station"]
        ),
        ConceptProfile(
            .speedometer,
            strongPhrases: [
                "hundred on the dash", "100 on the dash", "200 on the dash", "zero to sixty", "0 to 60",
                "on the dash", "speed limit", "breaking the speed", "too fast", "warp speed", "full speed",
                "and i speeding", "speeding off"
            ],
            strongWords: ["speeding", "mph", "redline", "horsepower", "autobahn", "turbo", "nitrous", "v12", "v8"],
            boosters: ["fast", "speed", "dash", "road", "car", "whip", "bugatti", "ferrari"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.87,
            prototypes: ["speed", "fast", "velocity", "racing", "mph", "engine", "turbo", "highway"]
        ),
        ConceptProfile(
            .hotelKey,
            strongPhrases: ["check in", "checked in", "room key", "hotel room", "five star hotel", "four seasons", "ritz carlton", "penthouse room", "top floor suite", "top floor in the roxy"],
            strongWords: ["concierge", "marriott", "hilton", "resort", "suite", "bellhop"],
            contextPairs: [
                CoOccurrencePair(groupA: ["check out", "checked out"], groupB: ["hotel", "room", "suite", "lobby", "resort", "front desk"], weight: 0.89)
            ],
            boosters: ["hotel", "room", "floor", "key", "lobby", "suite"],
            vetoSenses: [.nonHotelCheck],
            strongPhraseWeight: 0.89, strongWordWeight: 0.86,
            prototypes: ["hotel", "suite", "resort", "room", "lobby", "vacation", "concierge"]
        ),
        ConceptProfile(
            .carKey,
            strongPhrases: [
                "push to start", "push start", "remote start", "keys to the", "start the engine",
                "engine roar", "unlock the doors", "butterfly doors", "suicide doors", "go up they suicide",
                "new whip", "foreign whip"
            ],
            strongWords: ["ignition", "keyfob", "delorean", "bugatti", "mclaren", "rollsroyce", "bentley", "corvette", "hellcat", "trackhawk"],
            boosters: ["doors", "engine", "keys", "start", "ride", "car", "whip"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.87,
            prototypes: ["car", "engine", "ignition", "key", "supercar", "doors", "luxury"]
        ),
        ConceptProfile(
            .passport,
            strongPhrases: ["passport stamp", "new stamp", "across the border", "around the world", "world tour", "out the country", "out of the country"],
            strongWords: ["passport", "customs", "visa", "overseas", "international", "worldwide", "abroad"],
            boosters: ["country", "border", "stamp", "world", "travel", "flight"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.86,
            prototypes: ["passport", "travel", "international", "border", "visa", "overseas", "country"]
        ),
        ConceptProfile(
            .boatYacht,
            strongPhrases: ["on a yacht", "private yacht", "take the yacht", "set sail", "anchor down", "open water", "jet ski", "cruise ship", "island hopping"],
            strongWords: ["yacht", "sailboat", "marina", "captain", "anchor", "harbor", "cruise", "jetski"],
            boosters: ["ocean", "sea", "water", "waves", "island", "boat"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.87,
            prototypes: ["yacht", "boat", "ocean", "sail", "marina", "cruise", "sea", "island"]
        ),
        ConceptProfile(
            .helicopter,
            strongPhrases: ["in a chopper", "private heli", "landing pad", "sky high"],
            strongWords: ["helicopter", "helipad", "rotor"],
            boosters: ["sky", "fly", "rooftop", "pad", "air"],
            vetoSenses: [.nonHelicopterGun, .weaponContext],
            strongPhraseWeight: 0.89, strongWordWeight: 0.87,
            prototypes: ["helicopter", "aviation", "flight", "sky", "rooftop", "pilot"]
        ),

        // Group 3: Money, Finance & Shopping
        ConceptProfile(
            .venmoCashApp,
            strongPhrases: ["cash app", "send the bread", "wire transfer", "split the bill", "pay me back", "sent you money", "send you money", "wire hit"],
            strongWords: ["venmo", "cashapp", "zelle", "paypal"],
            boosters: ["send", "pay", "transfer", "money", "instant", "back"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.92, strongWordWeight: 0.91,
            prototypes: ["payment", "transfer", "venmo", "cash", "send", "money", "pay"]
        ),
        ConceptProfile(
            .crypto,
            strongPhrases: ["to the moon", "diamond hands", "web3", "cold wallet", "crypto wallet"],
            strongWords: ["bitcoin", "ethereum", "crypto", "blockchain", "btc", "eth", "solana", "coinbase", "nft"],
            boosters: ["coin", "wallet", "market", "chart", "trade"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.90,
            prototypes: ["bitcoin", "crypto", "blockchain", "digital", "currency", "market"]
        ),
        ConceptProfile(
            .bankVault,
            strongPhrases: ["bank account", "checking account", "savings account", "six figures", "seven figures", "eight figures", "direct deposit", "routing number", "safe deposit", "offshore account"],
            strongWords: ["banker", "deposit", "vaults", "offshore", "teller", "swiss"],
            boosters: ["bank", "account", "figures", "balance", "wire", "safe"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.87,
            prototypes: ["bank", "account", "deposit", "vault", "savings", "money", "balance"]
        ),
        ConceptProfile(
            .delivery,
            strongPhrases: ["door dash", "uber eats", "food delivery", "order arriving", "drive thru", "late night food", "delivery driver"],
            strongWords: ["doordash", "postmates", "grubhub", "takeout", "courier"],
            boosters: ["food", "order", "deliver", "bag", "hungry"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.89,
            prototypes: ["delivery", "takeout", "food", "order", "courier", "restaurant"]
        ),
        ConceptProfile(
            .packageTrack,
            strongPhrases: ["out for delivery", "package arrived", "tracking number", "overnight shipping", "signed for", "on the doorstep", "express shipping"],
            strongWords: ["fedex", "ups", "amazon", "parcel", "package", "shipment", "delivered"],
            boosters: ["box", "ship", "shipping", "track", "doorstep", "mail"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.86,
            prototypes: ["package", "shipping", "delivery", "parcel", "box", "tracking"]
        ),
        ConceptProfile(
            .sneakerDrop,
            strongPhrases: [
                "sneaker drop", "off white dunks", "limited edition", "air jordan", "air max",
                "travis dunks", "fresh sneakers", "buy jordans", "new jordans", "pair of jordans",
                "new airs", "air forces", "ones thats clean", "givenchy on your feet", "chrome hearts timberland"
            ],
            strongWords: ["snkrs", "deadstock", "sneakers", "jordans", "dunks", "yeezys", "timberland", "colorway", "resale"],
            contextPairs: [
                CoOccurrencePair(groupA: ["got them"], groupB: ["sneakers", "jordans", "dunks", "shoes", "drop", "size", "snkrs"], weight: 0.92),
                CoOccurrencePair(groupA: ["feet", "lace", "laced", "pair", "fresh", "clean"], groupB: ["shoes", "airs", "forces", "jordans", "dunks", "balenciaga", "givenchy", "timberland"], weight: 0.89)
            ],
            boosters: ["shoes", "feet", "lace", "pair", "clean", "size", "drop"],
            vetoSenses: [.nonSneakerGotEm],
            negationPolicy: .veto,
            strongPhraseWeight: 0.93, strongWordWeight: 0.89,
            prototypes: ["sneakers", "shoes", "footwear", "jordans", "nike", "laces", "streetwear"]
        ),
        ConceptProfile(
            .shoppingCart,
            strongPhrases: ["add to cart", "shopping spree", "rodeo drive", "fifth avenue", "at the mall", "shut down the mall", "buy the whole store", "retail therapy"],
            strongWords: ["spree", "boutiques", "splurge", "nordstrom", "saks", "neiman", "barneys", "soho"],
            boosters: ["shop", "shopping", "mall", "store", "bag", "buy"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.89, strongWordWeight: 0.85,
            prototypes: ["shopping", "mall", "store", "boutique", "retail", "purchase", "bag"]
        ),
        ConceptProfile(
            .jewelryVault,
            strongPhrases: [
                "cuban link", "tennis chain", "baguette diamonds", "wrist frozen", "neck frozen",
                "flooded wrist", "flooded watch", "two tone", "rose gold", "karat gold",
                "ice on my neck", "ice on my wrist", "vvs diamonds", "richard mille", "chain heavy",
                "flawless diamonds", "yellow diamonds", "diamonds on diamonds", "diamonds stuck on froze",
                "bust down your watch", "rock me a chain", "three ticket richardmille"
            ],
            strongWords: ["carat", "karat", "baguette", "baguettes", "pendant", "choker", "jeweler", "emerald", "sapphire", "ruby", "bling", "vvs", "richardmille", "bustdown"],
            contextPairs: [
                CoOccurrencePair(groupA: ["diamonds", "diamond", "chain", "chains", "wrist", "neck", "watch"], groupB: ["froze", "frozen", "ice", "iced", "shining", "flawless", "yellow", "gold", "heavy", "flooded", "vvs"], weight: 0.92)
            ],
            boosters: ["diamonds", "gold", "ice", "wrist", "neck", "chain", "shine", "froze"],
            vetoSenses: [.nonJewelryPlaque],
            negationPolicy: .veto,
            strongPhraseWeight: 0.92, strongWordWeight: 0.88,
            prototypes: ["diamond", "jewelry", "gold", "chain", "ring", "watch", "luxury", "emerald"]
        ),
        ConceptProfile(
            .auctionBid,
            strongPhrases: ["highest bidder", "going once", "one of a kind piece", "put a price on", "not put a price"],
            strongWords: ["auction", "bidder", "priceless", "collector", "masterpiece", "sotheby", "artifact"],
            boosters: ["bid", "price", "rare", "art", "million"],
            strongPhraseWeight: 0.88, strongWordWeight: 0.86,
            prototypes: ["auction", "bid", "masterpiece", "priceless", "collector", "art", "rare"]
        ),
        ConceptProfile(
            .rentBill,
            strongPhrases: ["pay the rent", "rent due", "bills paid", "past due", "due date", "electric bill", "light bill", "living rent free", "rent free", "paying her bill"],
            strongWords: ["landlord", "lease", "overdue", "invoice", "eviction", "taxes"],
            boosters: ["rent", "bill", "bills", "pay", "due", "paid"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.88, strongWordWeight: 0.85,
            prototypes: ["rent", "bill", "lease", "landlord", "taxes", "payment", "invoice"]
        ),

        // Group 4: Entertainment, Media & Events
        ConceptProfile(
            .shazam,
            strongPhrases: ["whats this song", "favorite song", "my jam", "play it back", "run it back", "turn that song"],
            strongWords: ["shazam", "banger", "anthem"],
            boosters: ["song", "track", "music", "listen", "hear"],
            strongPhraseWeight: 0.88, strongWordWeight: 0.86,
            prototypes: ["song", "music", "shazam", "track", "anthem", "melody"]
        ),
        ConceptProfile(
            .cinema,
            strongPhrases: ["movie scene", "like a movie", "make a movie", "plot twist", "box office", "directors cut", "credits roll", "netflix and"],
            strongWords: ["hollywood", "blockbuster", "netflix", "cinema", "premiere", "popcorn", "cliffhanger", "soundtrack", "sequel", "thriller"],
            boosters: ["movie", "film", "screen", "scene", "actor", "director"],
            strongPhraseWeight: 0.88, strongWordWeight: 0.85,
            prototypes: ["movie", "cinema", "film", "hollywood", "screen", "theater", "director"]
        ),
        ConceptProfile(
            .concertTicket,
            strongPhrases: ["front row", "sold out show", "sold out crowd", "vip pass", "all access", "stage dive", "rolling loud", "world tour", "on tour", "shows lined up"],
            strongWords: ["backstage", "festival", "coachella", "moshpit", "ticketmaster", "headliner", "soundcheck", "wristband", "stadium", "arena"],
            contextPairs: [
                CoOccurrencePair(groupA: ["shows", "tour", "stage", "crowd", "concert"], groupB: ["road", "sold", "front", "lights", "screaming", "tickets"], weight: 0.88)
            ],
            boosters: ["crowd", "stage", "tour", "show", "tickets", "concert", "vip"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.86,
            prototypes: ["concert", "tour", "stage", "festival", "tickets", "crowd", "stadium"]
        ),
        ConceptProfile(
            .youtube,
            strongPhrases: ["music video", "million views", "hit subscribe", "on youtube"],
            strongWords: ["youtube", "youtuber", "vlog", "subscribe", "subscribers"],
            boosters: ["video", "views", "channel", "watch"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.87,
            prototypes: ["youtube", "video", "channel", "views", "subscribe", "watch"]
        ),
        ConceptProfile(
            .twitch,
            strongPhrases: ["going live", "go live", "on stream", "live stream", "chat going crazy", "stream while you watch"],
            strongWords: ["twitch", "livestream", "streamer", "broadcasting"],
            boosters: ["live", "stream", "chat", "watching", "hd"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.87,
            prototypes: ["stream", "live", "broadcast", "twitch", "gaming", "chat"]
        ),
        ConceptProfile(
            .podcast,
            strongPhrases: ["on a podcast", "hot take", "real talk", "tell the story", "interview me", "on the mic"],
            strongWords: ["podcast", "interview", "interviews", "episode", "roundtable", "storytime"],
            boosters: ["mic", "talk", "host", "guest", "show"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.84,
            prototypes: ["podcast", "interview", "microphone", "talk", "episode", "conversation"]
        ),
        ConceptProfile(
            .books,
            strongPhrases: ["new chapter", "turn the page", "next chapter", "read a book", "open book", "fairy tale", "story of my life"],
            strongWords: ["chapter", "novel", "bestseller", "library", "storybook", "biography", "author", "fairytale"],
            boosters: ["book", "page", "read", "story", "words"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.84,
            prototypes: ["book", "chapter", "novel", "reading", "library", "story", "author"]
        ),
        ConceptProfile(
            .karaoke,
            strongPhrases: ["sing along", "sing it loud", "hit the high note", "high note", "every word", "know the words"],
            strongWords: ["karaoke", "chorus", "acapella", "harmonize", "duet", "falsetto", "serenade"],
            boosters: ["sing", "singing", "vocals", "voice", "melody"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.84,
            prototypes: ["singing", "karaoke", "vocals", "chorus", "harmony", "microphone"]
        ),
        ConceptProfile(
            .metronome,
            strongPhrases: ["double time", "half time", "on beat", "off beat", "keep the rhythm", "feel the rhythm", "switch the flow", "change the tempo"],
            strongWords: ["tempo", "rhythm", "cadence", "bpm", "metronome", "drumline", "percussion"],
            boosters: ["beat", "flow", "fast", "slow", "drums"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.83,
            prototypes: ["tempo", "rhythm", "beat", "drums", "cadence", "metronome"]
        ),
        ConceptProfile(
            .newsAlert,
            strongPhrases: ["breaking news", "front page", "on the news", "make headlines", "press conference", "rumor has it", "word around the street"],
            strongWords: ["headline", "headlines", "tabloid", "gossip", "rumor", "rumors", "journalist", "magazine", "billboard"],
            boosters: ["news", "press", "story", "report", "paper"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.85,
            prototypes: ["news", "headline", "newspaper", "journalist", "press", "rumor", "media"]
        ),

        // Group 5: Gaming & Sports
        ConceptProfile(
            .basketball,
            strongPhrases: [
                "michael jordan", "like jordan", "mike jordan", "jordan 23", "three pointer", "3 pointer",
                "alley oop", "court side", "jump shot", "fade away", "from downtown",
                "ball like", "go nba", "hundred on paper like wilt", "vince carter"
            ],
            strongWords: ["courtside", "crossover", "dribble", "kobe", "lebron", "curry", "nba", "hoops", "jersey", "layup", "backboard", "fadeaway", "swish", "dellavedova"],
            boosters: ["ball", "balling", "court", "dunk", "shot", "three", "rim", "wilt"],
            vetoSenses: [.nonBasketballShoe, .weaponContext],
            negationPolicy: .allow,
            strongPhraseWeight: 0.91, strongWordWeight: 0.88,
            prototypes: ["basketball", "nba", "dunk", "court", "hoops", "dribble", "jersey", "athlete"]
        ),
        ConceptProfile(
            .football,
            strongPhrases: ["hail mary", "super bowl", "fourth down", "4th down", "field goal", "first down", "red zone", "goal line"],
            strongWords: ["quarterback", "endzone", "blitz", "fumble", "nfl", "linebacker", "playbook", "heisman", "touchdown"],
            boosters: ["football", "yards", "pass", "throw", "tackle", "team"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.88,
            prototypes: ["football", "nfl", "touchdown", "quarterback", "stadium", "playoffs"]
        ),
        ConceptProfile(
            .soccer,
            strongPhrases: ["world cup", "hat trick", "penalty kick", "red card", "extra time", "free kick"],
            strongWords: ["soccer", "goalkeeper", "striker", "messi", "ronaldo", "neymar", "mbappe", "fifa", "futbol"],
            boosters: ["goal", "pitch", "kick", "match", "cup"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.89,
            prototypes: ["soccer", "football", "goal", "stadium", "match", "striker"]
        ),
        ConceptProfile(
            .boxingUFC,
            strongPhrases: ["knock out", "knocked out", "title belt", "round twelve", "in the ring", "step in the ring", "throw hands", "heavy hitter"],
            strongWords: ["heavyweight", "uppercut", "ringside", "shadowbox", "ufc", "mma", "octagon", "tyson", "mayweather", "jab", "knockout"],
            boosters: ["fight", "ring", "punch", "belt", "round", "champ"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.87,
            prototypes: ["boxing", "fight", "knockout", "punch", "ring", "champion", "heavyweight"]
        ),
        ConceptProfile(
            .racingF1,
            strongPhrases: ["pole position", "checkered flag", "pit stop", "formula one", "grand prix", "finish line", "lap time", "first lap", "lapped them"],
            strongWords: ["nascar", "f1", "burnout", "nitro", "apex", "racetrack", "drifting"],
            boosters: ["lap", "race", "track", "speed", "finish", "win"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.87,
            prototypes: ["racing", "track", "lap", "speed", "formula", "finish", "motorsport"]
        ),
        ConceptProfile(
            .chess,
            strongPhrases: ["chess not checkers", "next move", "two steps ahead", "ten steps ahead", "queens gambit", "power move", "so strategic"],
            strongWords: ["checkmate", "grandmaster", "chess", "checkers", "pawn", "rook", "stalemate", "strategic"],
            boosters: ["move", "board", "king", "queen", "strategy"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.86,
            prototypes: ["chess", "strategy", "checkmate", "board", "move", "king", "tactics"]
        ),
        ConceptProfile(
            .esports,
            strongPhrases: ["cheat code", "boss fight", "press start", "player one", "new game", "game boy", "split screen"],
            strongWords: ["playstation", "ps5", "xbox", "nintendo", "controller", "respawn", "glitch", "speedrun", "fortnite", "minecraft", "mario", "gta", "arcade"],
            boosters: ["game", "console", "play", "level", "screen", "pixel"],
            vetoSenses: [.nonConsoleSwitch],
            negationPolicy: .veto,
            strongPhraseWeight: 0.90, strongWordWeight: 0.88,
            prototypes: ["gaming", "console", "controller", "playstation", "xbox", "arcade", "video"]
        ),
        ConceptProfile(
            .trophyCase,
            strongPhrases: ["gold medal", "platinum plaque", "diamond plaque", "grammy award", "won a grammy", "oscar night", "number one album", "went platinum", "go platinum"],
            strongWords: ["grammy", "grammys", "oscar", "emmy", "plaque", "plaques", "medals", "podium", "dynasty"],
            boosters: ["award", "platinum", "diamond", "gold", "album", "certified"],
            strongPhraseWeight: 0.93, strongWordWeight: 0.89,
            prototypes: ["award", "grammy", "trophy", "medal", "platinum", "honor", "ceremony"]
        ),

        // Group 6: Health, Wellness & Mood
        ConceptProfile(
            .sleep,
            strongPhrases: ["sweet dreams", "bad dream", "wide awake", "not fall asleep", "deep sleep", "fell asleep", "fall asleep", "counting sheep"],
            strongWords: ["nightmare", "nightmares", "melatonin", "pillow", "overslept", "nap", "lullaby", "slumber"],
            boosters: ["sleep", "dream", "bed", "awake", "night", "rest"],
            vetoSenses: [.nonSleepIdiom, .nonProverbSpeech],
            negationPolicy: .invertPolarity,
            negativeMarkers: ["awake", "not", "nightmare", "nightmares", "bad"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.83,
            prototypes: ["sleep", "dream", "pillow", "bed", "nightmare", "rest", "slumber"]
        ),
        ConceptProfile(
            .mindfulness,
            strongPhrases: ["deep breath", "breathe in", "take a breath", "inner peace", "calm down", "panic attack", "catch my breath", "let it go", "peace of mind"],
            strongWords: ["exhale", "inhale", "anxiety", "therapy", "therapist", "breathe", "breathing", "serenity"],
            boosters: ["calm", "peace", "mind", "breathe", "relax", "heal"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.87, strongWordWeight: 0.83,
            prototypes: ["breathe", "calm", "meditation", "peace", "therapy", "anxiety", "mindfulness"]
        ),
        ConceptProfile(
            .hydration,
            strongPhrases: ["drink water", "ice water", "stay hydrated", "ocean water", "holy water", "glass of water", "bottled water"],
            strongWords: ["thirsty", "dehydrated", "hydration", "hydrated", "electrolytes", "fiji", "voss"],
            boosters: ["water", "drink", "sip", "ice", "bottle"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.83,
            prototypes: ["water", "hydration", "thirsty", "drink", "bottle", "fresh"]
        ),
        ConceptProfile(
            .steps,
            strongPhrases: ["walk a mile", "walking away", "walk away", "ten thousand steps", "step by step", "every step"],
            strongWords: ["footsteps", "pacing", "stride", "stroll", "pedometer"],
            boosters: ["walk", "walking", "step", "mile", "feet"],
            strongPhraseWeight: 0.84, strongWordWeight: 0.82,
            prototypes: ["walk", "footsteps", "stride", "mile", "pace", "hiking"]
        ),
        ConceptProfile(
            .caffeine,
            strongPhrases: ["iced coffee", "double shot", "red bull", "cup of joe", "morning brew", "coffee shop", "that me espresso"],
            strongWords: ["espresso", "caffeine", "starbucks", "cappuccino", "americano", "barista", "mocha"],
            boosters: ["coffee", "awake", "morning", "cup", "brew"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.88,
            prototypes: ["coffee", "espresso", "caffeine", "cafe", "latte", "barista", "morning"]
        ),
        ConceptProfile(
            .pharmacy,
            strongPhrases: ["doctors orders", "need a cure", "my remedy", "the remedy", "the antidote", "take my medicine", "take meds", "mri machine"],
            strongWords: ["medicine", "remedy", "antidote", "prescription", "vitamins", "pharmacy", "meds"],
            boosters: ["doctor", "cure", "dose", "health", "hospital"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.83,
            prototypes: ["medicine", "pharmacy", "doctor", "cure", "remedy", "health", "clinic"]
        ),
        ConceptProfile(
            .moodCheck,
            strongPhrases: ["cloud nine", "on cloud 9", "feeling down", "mood swing", "so lonely", "all alone", "stressed out", "losing my mind", "happy tears", "good vibes", "vibe check", "in my head", "main character", "lost my mind"],
            strongWords: ["euphoric", "euphoria", "paranoid", "numb", "lonely", "anxious", "ecstatic", "nostalgic", "overwhelmed", "overthinking", "mesmerized"],
            boosters: ["feel", "feeling", "mood", "mind", "vibe", "head"],
            negationPolicy: .allow,
            negativeMarkers: ["down", "lonely", "alone", "stressed", "losing", "lost", "paranoid", "numb", "anxious", "overwhelmed"],
            strongPhraseWeight: 0.85, strongWordWeight: 0.82,
            prototypes: ["emotion", "mood", "lonely", "euphoric", "anxious", "feelings", "mind"]
        ),
        ConceptProfile(
            .journal,
            strongPhrases: ["memory lane", "remember when", "the old days", "good old days", "back in the day", "years ago", "time flies"],
            strongWords: ["nostalgia", "flashback", "throwback", "memories", "reminisce", "reminiscing", "reflection"],
            boosters: ["remember", "past", "days", "memory", "old"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.84,
            prototypes: ["memory", "nostalgia", "remember", "flashback", "journal", "reflection"]
        ),

        // Group 7: Devices, Network & System
        ConceptProfile(
            .airpods,
            strongPhrases: ["noise cancellation", "cancel out the noise", "block out the noise", "spatial audio", "aux cord", "pass the aux", "in my ears", "headphones on"],
            strongWords: ["airpods", "earbuds", "beats", "bose", "sonos", "earphones", "headphones"],
            boosters: ["ears", "audio", "sound", "music", "listen"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.88,
            prototypes: ["headphones", "earbuds", "audio", "music", "sound", "wireless"]
        ),
        ConceptProfile(
            .findMy,
            strongPhrases: ["share my location", "location off", "turn my location", "off the radar", "find my phone", "lost my phone", "where you been", "going missing"],
            strongWords: ["airtag", "tracker", "geotag", "coordinates"],
            boosters: ["location", "find", "track", "pin", "missing", "radar"],
            negationPolicy: .invertPolarity,
            negativeMarkers: ["off", "lost", "missing"],
            strongPhraseWeight: 0.90, strongWordWeight: 0.88,
            prototypes: ["location", "radar", "tracking", "find", "gps", "coordinates"]
        ),
        ConceptProfile(
            .emergencySOS,
            strongPhrases: ["code red", "red alert", "save me", "alarm bells", "sirens ringing", "hearing sirens", "pull me out", "buried alive"],
            strongWords: ["sos", "mayday", "siren", "sirens", "rescue", "emergency", "evacuate"],
            boosters: ["help", "danger", "alert", "save", "police", "ambulance"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.87,
            prototypes: ["emergency", "siren", "rescue", "alert", "danger", "sos", "help"]
        ),
        ConceptProfile(
            .wifiSignal,
            strongPhrases: ["no service", "no signal", "bad connection", "lost connection", "out of range", "full bars", "personal hotspot", "bad reception"],
            strongWords: ["wifi", "hotspot", "5g", "disconnected", "buffering", "bandwidth", "reception"],
            boosters: ["signal", "bars", "internet", "online", "connection", "network"],
            negationPolicy: .invertPolarity,
            negativeMarkers: ["no", "bad", "lost", "out", "disconnected", "buffering"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.87,
            prototypes: ["wifi", "signal", "network", "internet", "connection", "cellular"]
        ),
        ConceptProfile(
            .vpnShield,
            strongPhrases: ["private mode", "stay anonymous", "under cover", "keep it lowkey", "move in silence", "no disguise", "mask on"],
            strongWords: ["incognito", "undercover", "anonymous", "encrypted", "firewall", "hacked", "wiretap", "vpn", "stealth"],
            boosters: ["private", "hidden", "secret", "silence", "shield", "safe"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.85,
            prototypes: ["privacy", "stealth", "anonymous", "encrypted", "shield", "security"]
        ),
        ConceptProfile(
            .screenRecord,
            strongPhrases: ["caught in 4k", "screen record", "took a screenshot", "got the receipts", "keep receipts", "tape rolling", "caught on tape", "talking on camera"],
            strongWords: ["screenshot", "screenshots", "receipts", "footage"],
            boosters: ["camera", "tape", "video", "4k", "record", "proof"],
            strongPhraseWeight: 0.91, strongWordWeight: 0.87,
            prototypes: ["screenshot", "recording", "footage", "evidence", "video", "camera"]
        ),
        ConceptProfile(
            .softwareUpdate,
            strongPhrases: ["brand new me", "new version", "level 2", "time to upgrade", "major upgrade", "system reboot", "old me already died"],
            strongWords: ["upgrade", "upgraded", "reboot", "evolution", "evolve", "evolving", "restart"],
            boosters: ["new", "version", "change", "level", "better"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.83,
            prototypes: ["upgrade", "update", "evolution", "version", "reboot", "software"]
        ),
        ConceptProfile(
            .storageAlert,
            strongPhrases: ["memory full", "out of space", "camera roll", "delete your photos", "delete my photos", "in the cloud"],
            strongWords: ["icloud", "archive", "backup", "upload", "download", "terabyte", "gigabyte"],
            boosters: ["cloud", "photos", "storage", "space", "memory", "data"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.84,
            prototypes: ["cloud", "storage", "backup", "archive", "photos", "memory"]
        ),

        // Group 8: Home, Nature & Utilities
        ConceptProfile(
            .moonPhase,
            strongPhrases: ["full moon", "shooting star", "milky way", "outer space", "out of this world", "written in the stars", "reach for the stars", "under the stars", "night sky", "midnight sky", "date with the moon"],
            strongWords: ["eclipse", "galaxy", "universe", "orbit", "cosmos", "astronaut", "stardust", "saturn", "mars", "jupiter", "comet", "supernova", "constellation", "moonlight", "starlight", "celestial"],
            boosters: ["moon", "stars", "sky", "space", "night", "alien", "planet"],
            negationPolicy: .veto,
            strongPhraseWeight: 0.88, strongWordWeight: 0.84,
            prototypes: ["moon", "stars", "galaxy", "space", "universe", "planet", "night", "cosmos"]
        ),
        ConceptProfile(
            .airQuality,
            strongPhrases: ["smoke in the air", "up in smoke", "fire alarm", "burning up", "burn it down", "watch it burn", "play with fire", "room full of smoke"],
            strongWords: ["wildfire", "smog", "hazy", "ashes", "embers", "inferno", "bonfire"],
            boosters: ["smoke", "fire", "burn", "heat", "air", "flames"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.84,
            prototypes: ["smoke", "fire", "wildfire", "ashes", "haze", "heat", "flames"]
        ),
        ConceptProfile(
            .uvSunrise,
            strongPhrases: ["golden hour", "watch the sunset", "chasing the sun", "until sunrise", "at dawn", "before dawn", "sun goes down"],
            strongWords: ["sunset", "sunrise", "twilight", "dawn", "dusk", "horizon", "daylight", "sundown"],
            boosters: ["sun", "sky", "morning", "evening", "light", "golden"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.84,
            prototypes: ["sunset", "sunrise", "horizon", "dawn", "dusk", "sunlight", "golden"]
        ),
        ConceptProfile(
            .magicEightBall,
            strongPhrases: ["meant to be", "crystal ball", "fortune teller", "flip a coin", "coin flip", "against all odds", "what are the odds", "ask the universe"],
            strongWords: ["destiny", "fate", "miracle", "oracle", "prophecy", "serendipity", "superstition"],
            boosters: ["chance", "luck", "signs", "universe", "future"],
            strongPhraseWeight: 0.86, strongWordWeight: 0.83,
            prototypes: ["destiny", "fate", "fortune", "oracle", "miracle", "luck", "prophecy"]
        ),
        ConceptProfile(
            .horoscope,
            strongPhrases: ["mercury retrograde", "birth chart", "stars align", "stars aligned", "stars lining up", "whats your sign", "angel number"],
            strongWords: ["zodiac", "horoscope", "astrology", "scorpio", "leo", "gemini", "libra", "pisces", "aries", "taurus", "virgo", "sagittarius", "capricorn", "aquarius", "tarot", "11:11"],
            boosters: ["stars", "sign", "moon", "cosmic", "chart"],
            strongPhraseWeight: 0.89, strongWordWeight: 0.87,
            prototypes: ["zodiac", "astrology", "horoscope", "stars", "tarot", "cosmic"]
        ),
        ConceptProfile(
            .dictionary,
            strongPhrases: ["spell it out", "what does it mean", "dictionary definition", "in other words", "word for word", "bar for bar"],
            strongWords: ["definition", "define", "dictionary", "vocabulary", "synonym", "acronym", "metaphor"],
            boosters: ["word", "words", "meaning", "spell", "language"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.84,
            prototypes: ["dictionary", "definition", "meaning", "word", "vocabulary", "language"]
        ),
        ConceptProfile(
            .safariTab,
            strongPhrases: ["link in bio", "search history", "dot com", "open a tab", "on wikipedia"],
            strongWords: ["website", "browser", "safari", "wikipedia", "bookmark", "webpage", "hyperlink", "url"],
            boosters: ["web", "online", "link", "page", "internet"],
            vetoSenses: [.nonSafariTab],
            strongPhraseWeight: 0.88, strongWordWeight: 0.86,
            prototypes: ["website", "browser", "internet", "webpage", "link", "online"]
        ),
        ConceptProfile(
            .flashlight,
            strongPhrases: ["blinding lights", "blinded by the lights", "neon lights", "in the spotlight", "shine a light", "glow in the dark", "turn off the lights", "turn off all these lights", "lights go out", "dark room"],
            strongWords: ["flashlight", "spotlight", "candlelight", "strobe", "headlights", "luminous"],
            boosters: ["light", "lights", "bright", "dark", "glow", "shine"],
            vetoSenses: [.nonFlashlightLaser, .weaponContext],
            negationPolicy: .allow,
            negativeMarkers: ["off", "out", "dark"],
            strongPhraseWeight: 0.87, strongWordWeight: 0.84,
            prototypes: ["light", "bright", "flashlight", "spotlight", "glow", "neon", "dark"]
        )
    ]

    static let prototypeMap: [LiveOSWidgetCategory: [String]] = {
        var map: [LiveOSWidgetCategory: [String]] = [
            .siri: ["siri", "assistant", "voice", "question", "ask", "answer"],
            .timer: ["timer", "countdown", "minutes", "seconds", "clock", "until"],
            .messages: ["text", "message", "chat", "reply", "said", "conversation"],
            .phone: ["phone", "call", "ringing", "dial", "voicemail", "cellphone", "hotline"],
            .spotlight: ["google", "search", "lookup", "internet", "query", "find"],
            .musicPlayer: ["song", "play", "playlist", "repeat", "track", "music", "skip"],
            .love: ["love", "heart", "romance", "kiss", "heartbreak", "miss", "tears", "crush"]
        ]
        for p in profiles where !p.prototypes.isEmpty {
            map[p.category] = p.prototypes
        }
        return map
    }()

    // MARK: Unified Evaluation Entrypoint (Specialists + Weighted Lexicon + Embedding Disambiguator)

    static func evaluateCandidates(
        scope: SemanticQueryScope,
        cast: TrackCast,
        threadState: DialogueThreadState,
        allowDialogueContinuation: Bool
    ) -> [SemanticCandidate] {
        SemanticEmbeddingEngine.shared.ensureLoaded(prototypes: prototypeMap)

        var candidates: [SemanticCandidate] = []

        // 1. Run 7 Deep Grammatical Specialists
        if let siri = evalSiri(scope) { candidates.append(siri) }
        if let timer = evalCountdownTimer(scope) { candidates.append(timer) }
        if let msg = evalDialogueSpecialist(scope, cast: cast, threadState: threadState, allowContinuation: allowDialogueContinuation) {
            candidates.append(msg)
        }
        if let phoneOrRide = evalPhoneOrRideshareSpecialist(scope, cast: cast, threadState: threadState) {
            candidates.append(phoneOrRide)
        }
        if let search = evalSpotlightGoogleSpecialist(scope) { candidates.append(search) }
        if let music = evalMusicPlayerSpecialist(scope) { candidates.append(music) }
        if let love = evalLoveSpecialist(scope) { candidates.append(love) }

        // 2. Score all 108 ConceptProfiles via Exact Token-Boundary Lexicon + Negation + Idiom Masking!
        for profile in profiles {
            if let hit = scoreProfile(profile, in: scope) {
                candidates.append(hit)
            }
        }

        // 3. Apple NLEmbedding 300-dim Semantic Disambiguation Bonus when >= 2 candidates compete!
        if candidates.count >= 2 {
            let content = scope.contentWords
            if !content.isEmpty {
                candidates = candidates.map { cand in
                    // Keep deterministic structural winners (Siri, Timer, high-confidence Dialogue/Phone/Google) intact
                    if cand.confidence >= 0.94 { return cand }
                    let sim = SemanticEmbeddingEngine.shared.similarity(contentWords: content, to: cand.category)
                    // Calibrated micro-adjustment (-0.03 ... +0.06) to break semantic ties cleanly
                    let delta = max(-0.03, min(0.06, (sim - 0.18) * 0.14))
                    return SemanticCandidate(
                        category: cand.category,
                        confidence: cand.confidence + delta,
                        triggerWordIndex: cand.triggerWordIndex,
                        matchedAnchor: cand.matchedAnchor,
                        polarity: cand.polarity,
                        dialogueMatch: cand.dialogueMatch,
                        phoneDetail: cand.phoneDetail,
                        timerDetail: cand.timerDetail,
                        siriDetail: cand.siriDetail,
                        searchDetail: cand.searchDetail,
                        loveDetail: cand.loveDetail
                    )
                }
            }
        }

        return candidates.filter { $0.confidence >= 0.74 }
    }

    // MARK: Generic Weighted Profile Scorer (Zero-Allocation Pre-Compiled Matching!)

    private static func matchCompiledAny(_ list: [(raw: String, tokens: [String])], in scope: SemanticQueryScope, allowNegated: Bool) -> SemanticQueryScope.TokenHit? {
        var best: SemanticQueryScope.TokenHit? = nil
        for item in list {
            if let hit = scope.matchTokens(item.tokens, rawPhrase: item.raw, allowNegated: allowNegated) {
                if best == nil || hit.displayWordIndex < best!.displayWordIndex {
                    best = hit
                }
            }
        }
        return best
    }

    private static func scoreProfile(_ profile: ConceptProfile, in scope: SemanticQueryScope) -> SemanticCandidate? {
        // Ultra-fast O(clause_len) quick-skip: if NONE of this clause's tokens are in this profile's trigger vocabulary, skip in nanoseconds!
        var hasAnyOverlap = false
        for tok in scope.tokens {
            if profile.quickVocab.contains(tok.lower) || profile.quickVocab.contains(tok.canonical) || profile.quickVocab.contains(tok.lemma) {
                hasAnyOverlap = true
                break
            }
        }
        guard hasAnyOverlap else { return nil }

        // Hard sense veto
        if !profile.vetoSenses.isEmpty && !scope.maskedSenses.isDisjoint(with: profile.vetoSenses) {
            return nil
        }
        // Hard word veto
        if !profile.vetoWords.isEmpty && scope.matchAnyWord(profile.vetoWords) != nil {
            return nil
        }

        let allowNeg = (profile.negationPolicy != .veto)
        var baseScore = 0.0
        var bestHit: SemanticQueryScope.TokenHit? = nil

        // 1. Strong multi-word token sequences
        if !profile.strongPhrases.isEmpty, let hit = matchCompiledAny(profile.strongPhrases, in: scope, allowNegated: allowNeg) {
            baseScore = profile.strongPhraseWeight
            bestHit = hit
        }

        // 2. Co-occurrence semantic pairs
        for pair in profile.contextPairs {
            if let hitA = matchCompiledAny(pair.groupA, in: scope, allowNegated: allowNeg),
               let hitB = matchCompiledAny(pair.groupB, in: scope, allowNegated: allowNeg) {
                if pair.weight > baseScore {
                    baseScore = pair.weight
                    bestHit = hitA.displayWordIndex <= hitB.displayWordIndex ? hitA : hitB
                }
            }
        }

        // 3. Medium phrases
        if baseScore < profile.mediumPhraseWeight, !profile.mediumPhrases.isEmpty,
           let hit = matchCompiledAny(profile.mediumPhrases, in: scope, allowNegated: allowNeg) {
            baseScore = profile.mediumPhraseWeight
            bestHit = hit
        }

        // 4. Strong single-word tokens (with optional POS filter)
        if baseScore < profile.strongWordWeight, !profile.strongWords.isEmpty,
           let hit = scope.matchAnyWord(profile.strongWords, requiredPOS: profile.requiredWordPOS, allowNegated: allowNeg) {
            baseScore = profile.strongWordWeight
            bestHit = hit
        }

        guard let hit = bestHit, baseScore > 0 else { return nil }

        // Co-occurrence domain boosters (+0.035 per reinforcing word, max +0.07)
        var boost = 0.0
        if !profile.boosters.isEmpty {
            var hits = 0
            for b in profile.boosters {
                if scope.lowerSet.contains(b) || scope.canonicalSet.contains(b) || scope.lemmaSet.contains(b) {
                    hits += 1
                }
            }
            if hits >= 2 {
                boost = min(0.07, Double(hits - 1) * 0.035)
            }
        }

        // Polarity calculation
        let polarity: PolarityTag = {
            if profile.negationPolicy == .invertPolarity && hit.isNegated {
                return .negative
            }
            if !profile.negativeMarkers.isEmpty {
                for nm in profile.negativeMarkers {
                    if scope.matchTokens(nm.tokens, rawPhrase: nm.raw) != nil { return .negative }
                }
            }
            return .positive
        }()

        return SemanticCandidate(
            category: profile.category,
            confidence: min(0.96, baseScore + boost),
            triggerWordIndex: hit.displayWordIndex,
            matchedAnchor: hit.matchedText,
            polarity: polarity,
            dialogueMatch: nil,
            phoneDetail: nil,
            timerDetail: nil,
            siriDetail: nil,
            searchDetail: nil,
            loveDetail: nil
        )
    }

    // MARK: Specialist 1 — Siri / Voice Assistant

    private static func evalSiri(_ scope: SemanticQueryScope) -> SemanticCandidate? {
        guard let hit = scope.matchAnyPhrase(["ask siri", "hey siri", "asked siri", "ask alexa", "hey alexa", "ask google", "hey google"])
            ?? scope.matchAnyWord(["siri", "alexa"]) else { return nil }

        let query = extractSiriQuery(from: scope)
        let reply = siriReplyHint(for: query.lowercased(), artist: scope.line.artist)
        let trigIdx = max(scope.wordOffset, hit.displayWordIndex)

        return SemanticCandidate(
            category: .siri,
            confidence: 0.99,
            triggerWordIndex: trigIdx,
            matchedAnchor: "siri",
            polarity: .neutral,
            dialogueMatch: nil,
            phoneDetail: nil,
            timerDetail: nil,
            siriDetail: SiriCandidateDetail(query: query, reply: reply),
            searchDetail: nil,
            loveDetail: nil
        )
    }

    private static func extractSiriQuery(from scope: SemanticQueryScope) -> String {
        let clean = scope.cleanText
        let lower = clean.lowercased()

        // 1. Quoted question on the same line (`"Who yo Pi'erre?" You can ask Siri`)
        if let q = scope.quotedSpans.first, !q.text.lowercased().contains("siri") && !q.text.lowercased().contains("alexa") {
            return KeyPhraseDistiller.beautify(q.text, maxChars: 48)
        }

        // 2. Clause BEFORE "ask siri"
        let preTriggers = ["you can ask siri", "go ask siri", "just ask siri", "can ask siri", "ask siri", "you can ask alexa", "ask alexa"]
        for t in preTriggers {
            if let r = lower.range(of: t) {
                let before = String(clean[..<r.lowerBound])
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'“”‘’,;—–-")))
                if before.split(separator: " ").count >= 2 {
                    return KeyPhraseDistiller.beautify(before, maxChars: 48)
                }
            }
        }

        // 3. Clause AFTER "ask siri " / "hey siri "
        let postTriggers = ["ask siri ", "asked siri ", "hey siri, ", "hey siri ", "ask alexa ", "hey alexa, ", "hey alexa ", "ask google ", "hey google ", "siri, ", "siri "]
        for t in postTriggers {
            if let r = lower.range(of: t) {
                let tail = String(clean[r.upperBound...])
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'“”‘’")))
                let tailLow = tail.lowercased()
                if tailLow.hasPrefix("about me") || tailLow.hasPrefix("who i am") || tailLow.hasPrefix("my name") {
                    return "Who is \(scope.line.artist)?"
                }
                if !tail.isEmpty {
                    return KeyPhraseDistiller.beautify(tail, maxChars: 48)
                }
            }
        }

        // 4. Previous line question fallback
        let prev = scope.line.prevCleanLower.trimmingCharacters(in: .whitespacesAndNewlines)
        if prev.contains("?") && prev.split(separator: " ").count >= 2 {
            return KeyPhraseDistiller.beautify(prev, maxChars: 48)
        }

        return "Who is \(scope.line.artist)?"
    }

    private static func siriReplyHint(for lowerQuery: String, artist: String) -> String {
        let first = artist.lowercased().split(separator: " ").first.map(String.init) ?? ""
        if (!first.isEmpty && lowerQuery.contains(first)) || lowerQuery.contains("who ") || lowerQuery.hasPrefix("who") {
            return "\(artist) · Artist"
        }
        if lowerQuery.contains("weather") { return "Checking forecast…" }
        if lowerQuery.contains("where") || lowerQuery.contains("location") { return "Opening Maps…" }
        if lowerQuery.contains("best") || lowerQuery.contains("greatest") { return "Here's what I found" }
        if lowerQuery.contains("time") { return "Looking at the clock…" }
        if lowerQuery.contains("call") || lowerQuery.contains("text") { return "Ready to send…" }
        return "Searching…"
    }

    // MARK: Specialist 2 — Countdown Timer

    private static func evalCountdownTimer(_ scope: SemanticQueryScope) -> SemanticCandidate? {
        if scope.matchAnyPhrase(["second chance", "second place", "second time", "second thought", "second guess", "split second", "second hand", "secondhand"]) != nil {
            return nil
        }

        let explicitHit = scope.matchAnyPhrase([
            "more minutes", "more minute", "minutes until", "minute until",
            "minutes left", "minute left", "seconds left", "hours left",
            "running out of time", "out of time", "final countdown",
            "clock is ticking", "clocks ticking", "times up", "set a timer", "on the clock"
        ]) ?? scope.matchAnyWord(["countdown", "timer"])

        let parsed = extractTimerDuration(from: scope)
        guard explicitHit != nil || parsed != nil else { return nil }

        let totalSeconds = parsed?.seconds ?? 60
        let triggerIdx = parsed?.wordIndex ?? explicitHit?.displayWordIndex ?? scope.wordOffset

        let hrs = totalSeconds / 3600
        let mins = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        let formatted = hrs > 0
            ? String(format: "%d:%02d:%02d", hrs, mins, secs)
            : String(format: "%02d:%02d", mins, secs)

        let label = extractTimerLabel(from: scope)
        let conf = (parsed != nil && explicitHit != nil) ? 0.96 : (parsed != nil ? 0.92 : 0.87)

        return SemanticCandidate(
            category: .timer,
            confidence: conf,
            triggerWordIndex: triggerIdx,
            matchedAnchor: "timer",
            polarity: .neutral,
            dialogueMatch: nil,
            phoneDetail: nil,
            timerDetail: TimerCandidateDetail(totalSeconds: totalSeconds, label: label, formatted: formatted),
            siriDetail: nil,
            searchDetail: nil,
            loveDetail: nil
        )
    }

    private static func extractTimerDuration(from scope: SemanticQueryScope) -> (seconds: Int, wordIndex: Int)? {
        if let halfHit = scope.matchAnyPhrase(["half an hour", "half hour"]) {
            return (1800, halfHit.displayWordIndex)
        }
        let toks = scope.tokens
        for i in 0..<toks.count {
            let w = toks[i].lower
            let mult: Int? = {
                if ["minute", "minutes", "min", "mins"].contains(w) { return 60 }
                if ["second", "seconds", "sec", "secs"].contains(w) { return 1 }
                if ["hour", "hours", "hr", "hrs"].contains(w) { return 3600 }
                return nil
            }()
            guard let m = mult else { continue }
            let p1 = i >= 1 ? toks[i - 1].lower : ""
            let p2 = i >= 2 ? toks[i - 2].lower : ""
            let val1 = Int(p1) ?? LyricLinguisticParser.spokenNumbers[p1]
            let val2 = ["more", "extra", "long", "short", "whole", "straight"].contains(p1)
                ? (Int(p2) ?? LyricLinguisticParser.spokenNumbers[p2])
                : nil

            if let qty = val1 ?? val2, qty > 0 && qty <= 99 {
                let startTok = (val2 != nil) ? toks[i - 2] : toks[i - 1]
                if qty == 1 && m <= 60 && scope.matchAnyPhrase(["more minute", "minute left", "minute until", "second left", "one minute"]) == nil {
                    continue
                }
                return (qty * m, startTok.displayWordIndex)
            }
        }
        return nil
    }

    private static func extractTimerLabel(from scope: SemanticQueryScope) -> String {
        let lower = scope.cleanText.lowercased()
        for marker in ["until ", "'til ", "till ", "til ", "before "] {
            if let r = lower.range(of: marker) {
                let tail = String(scope.cleanText[r.upperBound...])
                    .components(separatedBy: CharacterSet(charactersIn: ",;!?"))
                    .first?
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'"))) ?? ""
                let words = tail.split(separator: " ").prefix(4)
                if !words.isEmpty {
                    let prefix = marker.hasPrefix("before") ? "Before " : "Until "
                    return KeyPhraseDistiller.beautify(prefix + words.joined(separator: " "), maxChars: 24)
                }
            }
        }
        if scope.matchAnyPhrase(["out of time", "running out of time"]) != nil { return "Out of time" }
        if scope.matchPhrase("times up") != nil { return "Time's up" }
        return KeyPhraseDistiller.distill(scope: scope, around: ["minutes", "minute", "seconds", "hours", "countdown", "timer"], maxWords: 3, fallback: "Countdown")
    }

    // MARK: Specialist 3 — Dialogue & Messages

    private static func evalDialogueSpecialist(
        _ scope: SemanticQueryScope,
        cast: TrackCast,
        threadState: DialogueThreadState,
        allowContinuation: Bool
    ) -> SemanticCandidate? {
        // 1. Direct dialogue analysis
        if let match = DialogueAnalysisEngine.analyze(scope: scope, cast: cast, threadState: threadState) {
            return SemanticCandidate(
                category: .messages,
                confidence: match.confidence,
                triggerWordIndex: match.triggerWordIndex,
                matchedAnchor: "message",
                polarity: .neutral,
                dialogueMatch: match,
                phoneDetail: nil,
                timerDetail: nil,
                siriDetail: nil,
                searchDetail: nil,
                loveDetail: nil
            )
        }

        // 2. Multi-line dialogue continuation (unclosed quote or direct conversational follow-up!)
        let prevBubble = threadState.thread.last?.text ?? ""
        if allowContinuation,
           scope.line.lineIndex == threadState.lastDialogueLineIndex + 1,
           !threadState.thread.isEmpty,
           (threadState.hasUnclosedQuote || DialogueAnalysisEngine.isContinuationLine(scope.cleanText, previousBubbleText: prevBubble)) {
            let contText = DialogueAnalysisEngine.cleanContinuationText(scope.cleanText)
            if contText.split(separator: " ").count >= 2 {
                let dir = threadState.lastDialogueDirection
                let contact = threadState.contact.isEmpty ? cast.defaultContact : threadState.contact
                let match = DialogueMatch(
                    bubbles: [contText],
                    direction: dir,
                    contact: contact,
                    isCallComplaint: false,
                    isReadHint: false,
                    hasUnclosedQuote: false,
                    confidence: threadState.hasUnclosedQuote ? 0.96 : 0.93,
                    triggerWordIndex: scope.wordOffset
                )
                return SemanticCandidate(
                    category: .messages,
                    confidence: match.confidence,
                    triggerWordIndex: scope.wordOffset,
                    matchedAnchor: "continuation",
                    polarity: .neutral,
                    dialogueMatch: match,
                    phoneDetail: nil,
                    timerDetail: nil,
                    siriDetail: nil,
                    searchDetail: nil,
                    loveDetail: nil
                )
            }
        }

        return nil
    }

    // MARK: Specialist 4 — Phone Call vs Naming vs Rideshare

    private static func evalPhoneOrRideshareSpecialist(
        _ scope: SemanticQueryScope,
        cast: TrackCast,
        threadState: DialogueThreadState
    ) -> SemanticCandidate? {
        // 0. If this is a call-complaint, let Dialogue Specialist pair Outgoing text + Missed Call notification!
        if !scope.hasSense(.nonPhoneCall),
           scope.matchAnyPhrase(["why you keep calling", "why you still calling", "keep calling my phone", "wont stop calling", "stop calling my phone", "quit calling my phone"]) != nil {
            return nil
        }

        // 1. Ride-hailing ("call you a cab", "call an uber", "call a lyft") -> Rideshare (NEVER incoming phone!)
        if let cabHit = scope.matchAnyPhrase(["a cab", "the cab", "an uber", "my uber", "a lyft", "a taxi", "the taxi"]),
           scope.matchAnyWord(["call", "get", "order", "need", "grab"]) != nil {
            return SemanticCandidate(
                category: .rideshare,
                confidence: 0.96,
                triggerWordIndex: cabHit.displayWordIndex,
                matchedAnchor: cabHit.matchedText,
                polarity: .positive,
                dialogueMatch: nil,
                phoneDetail: nil,
                timerDetail: nil,
                siriDetail: nil,
                searchDetail: nil,
                loveDetail: nil
            )
        }

        // 2. Hard veto on non-phone idioms & naming constructions ("Don't call me selfish", "calling me tight", "quit callin' it celibacy")
        if scope.hasSense(.nonPhoneCall) { return nil }

        let activeContact: String? = (scope.line.lineIndex - threadState.lastMessageLineIndex <= 6 && !threadState.contact.isEmpty)
            ? threadState.contact
            : nil

        // 3. Emergency outgoing dial ("call 911", "call the police", "call an ambulance")
        if let emHit = scope.matchAnyPhrase(["call 911", "called 911", "calling 911", "dial 911", "call the cops", "call the police", "call an ambulance", "call the doctor"]) {
            let contact = scope.lowerSet.contains("911") ? "911" : (scope.lowerSet.contains("doctor") ? "Doctor" : "Emergency")
            return makePhoneCandidate(direction: .outgoing, contact: contact, subtitle: "Dialing…", confidence: 0.95, triggerWordIndex: emHit.displayWordIndex)
        }

        // 4. Missed / Voicemail / Hung up / Busy
        if let missedHit = scope.matchAnyPhrase([
            "missed call", "missed calls", "missed your call", "missed my call",
            "went to voicemail", "leave a voicemail", "declined my call",
            "not answer", "no answer", "hung up", "hang up on", "hang up the phone",
            "busy signal", "line is busy"
        ]) ?? scope.matchWord("voicemail") {
            let resolved = cast.resolveCallerIdentity(in: scope, direction: .missed, activeThreadSender: activeContact)
            let sub = KeyPhraseDistiller.distill(scope: scope, around: ["missed", "voicemail", "answer", "hung", "busy"], maxWords: 3, fallback: "Missed call")
            return makePhoneCandidate(direction: .missed, contact: resolved.contact, subtitle: sub, confidence: 0.94, triggerWordIndex: missedHit.displayWordIndex)
        }

        // 5. Explicit phone / calling phrases ("hit my phone", "call my phone", "on the phone", "hotline", "she picking up", "call up your shawty", "call up the block")
        if let expHit = scope.matchAnyPhrase([
            "calling my phone", "ringing my phone", "blow up my phone", "blowing up my phone",
            "call my phone", "hit my phone", "hit my line", "my phone ringing",
            "phone keeps ringing", "phone keep ringing", "pick up the phone", "pick up when",
            "answer the phone", "answer my call", "answer your phone", "on the phone",
            "phone call", "phone calls", "cell phone", "speed dial",
            "she calling", "he calling", "calling me", "call back", "calling back", "on hold",
            "call up your", "call up my", "call up the", "called a thousand times",
            "need you to call me", "call me my love", "call me a lot"
        ]) ?? scope.matchAnyWord(["hotline", "telephone", "ringtone", "cellphone"]) {
            let isOutgoing = scope.matchAnyPhrase(["hit your line", "call your phone", "calling your phone", "answer your phone", "call back", "calling back", "call up your", "call up my", "call up the", "called a thousand times"]) != nil
            let dir: PhoneCallDirection = isOutgoing ? .outgoing : .incoming
            let resolved = cast.resolveCallerIdentity(in: scope, direction: dir, activeThreadSender: activeContact)
            let sub: String = {
                if let sayRange = scope.cleanText.lowercased().range(of: " and say ") {
                    let tail = String(scope.cleanText[sayRange.upperBound...])
                    let clean = KeyPhraseDistiller.beautify(tail, maxChars: 24)
                    if !clean.isEmpty { return clean }
                }
                if isOutgoing { return scope.matchPhrase("picking up") != nil ? "Connected…" : "Dialing…" }
                if let hint = resolved.subtitleHint { return hint }
                if scope.matchPhrase("on the phone") != nil { return "On the line" }
                return "Incoming call"
            }()
            return makePhoneCandidate(direction: dir, contact: resolved.contact, subtitle: sub, confidence: 0.94, triggerWordIndex: expHit.displayWordIndex)
        }

        // 5B. Expressive "<Caller> callin'" / "<Caller> calling" (even WITHOUT "me"!)
        //     e.g. "I got a lot of labels callin'", "I got some old friends callin'", "I got some old bitches callin'",
        //          "All my demons callin'", "this money callin'", "these agents callin'"!
        let callerSubjectNouns: Set<String> = [
            "label", "labels", "agent", "agents", "manager", "management", "lawyer", "bank", "banker",
            "boss", "doctor", "police", "cops", "feds", "press", "media", "plug",
            "demons", "demon", "devil", "voices", "money", "bag", "bands", "racks", "cash",
            "heaven", "angels", "past", "karma", "destiny", "streets", "hometown",
            "friends", "friend", "bitches", "bitch", "hoes", "girls", "ex", "exes",
            "mom", "dad", "bro", "wifey", "bestie", "shawty", "babe", "baby", "sister",
            "opps", "haters", "fans", "everybody", "phone"
        ]
        for (idx, tok) in scope.tokens.enumerated() where tok.canonical == "calling" && !tok.isNegated && !tok.maskedSenses.contains(.nonPhoneCall) {
            if LyricLinguisticParser.isNamingConstruction(tokens: scope.tokens, callIndex: idx) { continue }
            // Look 1-3 words BEFORE "calling" for a valid caller subject noun!
            let lookStart = max(0, idx - 3)
            let beforeSlice = scope.tokens[lookStart..<idx]
            if beforeSlice.contains(where: { callerSubjectNouns.contains($0.lower) || callerSubjectNouns.contains($0.canonical) }) {
                let resolved = cast.resolveCallerIdentity(in: scope, direction: .incoming, activeThreadSender: activeContact)
                let sub = resolved.subtitleHint ?? "Incoming call"
                return makePhoneCandidate(direction: .incoming, contact: resolved.contact, subtitle: sub, confidence: 0.93, triggerWordIndex: tok.displayWordIndex)
            }
            // Repeated phone-ring chorus hook: `Callin' (brr) yeah, callin', yeah`
            let rawLow = scope.line.rawText.lowercased()
            let callCount = scope.tokens.filter { $0.canonical == "calling" }.count
            if rawLow.contains("(brr)") || rawLow.contains("brr") || callCount >= 2 {
                let resolved = cast.resolveCallerIdentity(in: scope, direction: .incoming, activeThreadSender: activeContact)
                return makePhoneCandidate(direction: .incoming, contact: resolved.contact, subtitle: resolved.subtitleHint ?? "Ringing…", confidence: 0.90, triggerWordIndex: tok.displayWordIndex)
            }
        }

        // 6. Explicit outgoing ("I'll call you", "I'ma call you back", "call my mom", "dialing")
        if let outHit = scope.matchAnyPhrase([
            "ill call", "imma call", "gonna call", "let me call", "about to call",
            "call you back", "call you later", "call you sometime", "call you tonight", "call you up",
            "called you", "calling you", "call my mom", "call my dad", "call my bro", "call my lawyer",
            "hit your phone", "hit your line", "dialing"
        ]) ?? scope.matchWord("dial") {
            let resolved = cast.resolveCallerIdentity(in: scope, direction: .outgoing, activeThreadSender: activeContact)
            let sub = scope.matchPhrase("call you back") != nil ? "Calling back…" : "Dialing…"
            return makePhoneCandidate(direction: .outgoing, contact: resolved.contact, subtitle: sub, confidence: 0.92, triggerWordIndex: outHit.displayWordIndex)
        }

        // 7. Grammatical "call me / us / her / him ..." (strictly verified NOT naming!)
        for (idx, tok) in scope.tokens.enumerated() {
            guard tok.lemma == "call" || ["call", "called", "calling"].contains(tok.canonical) else { continue }
            guard !tok.maskedSenses.contains(.nonPhoneCall) else { continue }
            guard !LyricLinguisticParser.isNamingConstruction(tokens: scope.tokens, callIndex: idx) else { continue }
            guard idx + 1 < scope.tokens.count else { continue }

            let obj = scope.tokens[idx + 1]
            let afterTok = idx + 2 < scope.tokens.count ? scope.tokens[idx + 2] : nil

            if ["me", "us"].contains(obj.canonical) {
                let validFollower = afterTok == nil
                    || LyricLinguisticParser.phoneCallFollowerWords.contains(afterTok!.lower)
                    || LyricLinguisticParser.phoneCallFollowerWords.contains(afterTok!.canonical)
                    || ["maybe", "baby", "babe", "girl", "shawty", "yeah", "yea", "my"].contains(afterTok!.canonical)
                if validFollower {
                    let resolved = cast.resolveCallerIdentity(in: scope, direction: .incoming, activeThreadSender: activeContact)
                    let sub = resolved.subtitleHint ?? KeyPhraseDistiller.distill(scope: scope, around: ["call", "sometime", "maybe", "tonight", "later", "cell", "phone"], maxWords: 3, fallback: "Call me")
                    return makePhoneCandidate(direction: .incoming, contact: resolved.contact, subtitle: sub, confidence: 0.92, triggerWordIndex: tok.displayWordIndex)
                }
            } else if ["her", "him", "them"].contains(obj.canonical) {
                let validFollower = afterTok == nil
                    || LyricLinguisticParser.phoneCallFollowerWords.contains(afterTok!.lower)
                    || LyricLinguisticParser.phoneCallFollowerWords.contains(afterTok!.canonical)
                if validFollower {
                    let resolved = cast.resolveCallerIdentity(in: scope, direction: .outgoing, activeThreadSender: activeContact)
                    return makePhoneCandidate(direction: .outgoing, contact: resolved.contact, subtitle: "Dialing…", confidence: 0.90, triggerWordIndex: tok.displayWordIndex)
                }
            }
        }

        // 8. Phone ringing (strictly excluding jewelry rings!)
        if scope.matchAnyPhrase(["diamond ring", "wedding ring", "gold ring", "championship ring", "put a ring", "rings on"]) == nil,
           let ringHit = scope.matchAnyPhrase(["phone ring", "phones ringing", "let it ring", "ringing off", "ring ring", "phone goes ring"]) {
            let resolved = cast.resolveCallerIdentity(in: scope, direction: .incoming, activeThreadSender: activeContact)
            return makePhoneCandidate(direction: .incoming, contact: resolved.contact, subtitle: resolved.subtitleHint ?? "Ringing…", confidence: 0.91, triggerWordIndex: ringHit.displayWordIndex)
        }

        return nil
    }

    private static func makePhoneCandidate(direction: PhoneCallDirection, contact: String, subtitle: String, confidence: Double, triggerWordIndex: Int) -> SemanticCandidate {
        SemanticCandidate(
            category: .phone,
            confidence: confidence,
            triggerWordIndex: triggerWordIndex,
            matchedAnchor: "call",
            polarity: direction == .missed ? .negative : .positive,
            dialogueMatch: nil,
            phoneDetail: PhoneCandidateDetail(direction: direction, contact: contact, subtitle: subtitle),
            timerDetail: nil,
            siriDetail: nil,
            searchDetail: nil,
            loveDetail: nil
        )
    }

    // MARK: Specialist 5 — Google Search & Spotlight

    private static func evalSpotlightGoogleSpecialist(_ scope: SemanticQueryScope) -> SemanticCandidate? {
        if let hit = scope.matchAnyPhrase(["google me", "google my name", "google my", "look me up", "look up my name", "search me up", "search my name", "type my name in", "check my wiki", "check my wikipedia", "bing me"]) {
            let query = scope.matchPhrase("net worth") != nil ? "\(scope.line.artist) net worth" : scope.line.artist
            return SemanticCandidate(
                category: .spotlight,
                confidence: 0.95,
                triggerWordIndex: hit.displayWordIndex,
                matchedAnchor: "google",
                polarity: .positive,
                dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil,
                searchDetail: SearchCandidateDetail(query: query, resultHint: "\(scope.line.artist) · Artist", isGoogle: true),
                loveDetail: nil
            )
        }

        if let hit = scope.matchAnyPhrase(["google it", "google that", "search on google", "google search"]) ?? scope.matchWord("google", allowNegated: false) {
            let q = scope.quotedSpans.first.map { KeyPhraseDistiller.beautify($0.text, maxChars: 34) }
                ?? KeyPhraseDistiller.distill(scope: scope, around: ["google", "search", "who", "what", "where"], maxWords: 4, fallback: scope.line.artist)
            return SemanticCandidate(
                category: .spotlight,
                confidence: 0.90,
                triggerWordIndex: hit.displayWordIndex,
                matchedAnchor: "google",
                polarity: .positive,
                dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil,
                searchDetail: SearchCandidateDetail(query: q, resultHint: "Top Web Result", isGoogle: true),
                loveDetail: nil
            )
        }

        if let hit = scope.matchAnyPhrase(["look it up", "search for", "find the answer", "fact check", "check the facts"]) {
            let q = scope.quotedSpans.first.map { KeyPhraseDistiller.beautify($0.text, maxChars: 34) }
                ?? KeyPhraseDistiller.distill(scope: scope, around: ["search", "answer", "look", "fact"], maxWords: 4, fallback: "Searching…")
            return SemanticCandidate(
                category: .spotlight,
                confidence: 0.80,
                triggerWordIndex: hit.displayWordIndex,
                matchedAnchor: "search",
                polarity: .neutral,
                dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil,
                searchDetail: SearchCandidateDetail(query: q, resultHint: "Top Hit", isGoogle: false),
                loveDetail: nil
            )
        }

        return nil
    }

    // MARK: Specialist 6 — Music Player

    private static func evalMusicPlayerSpecialist(_ scope: SemanticQueryScope) -> SemanticCandidate? {
        guard let hit = scope.matchAnyPhrase([
            "play this song", "play my song", "play that song", "play the song",
            "put this song on", "put my song on", "put that song on", "put it on repeat",
            "turn this song up", "turn my song up", "turn that song up",
            "this my song", "thats my song", "this is my song", "play our song",
            "press play", "hit play", "add to playlist", "in my playlist", "on my playlist",
            "queue it up", "next track", "skip this song", "skip skip", "replay this"
        ], allowNegated: false) ?? scope.matchWord("playlist", allowNegated: false) else { return nil }

        return SemanticCandidate(
            category: .musicPlayer,
            confidence: 0.93,
            triggerWordIndex: hit.displayWordIndex,
            matchedAnchor: hit.matchedText,
            polarity: .positive,
            dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil, searchDetail: nil, loveDetail: nil
        )
    }

    // MARK: Specialist 7 — Romantic Love & Heartbreak (Negation & Object-Aware!)

    private static func evalLoveSpecialist(_ scope: SemanticQueryScope) -> SemanticCandidate? {
        if scope.hasSense(.nonRomanticLove) { return nil }

        // 1. Explicit Heartbreak (allowed even with negation like "won't my tears work", "broke my heart")
        if let hbHit = scope.matchAnyPhrase([
            "broke my heart", "break my heart", "broken heart", "broke up",
            "play with my heart", "out of love", "no love", "cry my eyes",
            "tears work", "since i cried", "miss you", "missing you"
        ]) ?? scope.matchAnyWord(["heartbreak", "heartbroken", "crying", "tears"]) {
            // Skip casual "no love" if it's purely "not a lot of love" (lust contrast, not heartbreak!)
            if scope.matchPhrase("not a lot of love") != nil { return nil }
            return SemanticCandidate(
                category: .love,
                confidence: 0.84,
                triggerWordIndex: hbHit.displayWordIndex,
                matchedAnchor: hbHit.matchedText,
                polarity: .negative,
                dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil, searchDetail: nil,
                loveDetail: LoveCandidateDetail(mood: "Heartbreak", emoji: "💔", isHeartbreak: true)
            )
        }

        // 2. Butterflies / Crush
        if let bfHit = scope.matchAnyWord(["butterflies", "blushing", "crush"], allowNegated: false) {
            return SemanticCandidate(
                category: .love,
                confidence: 0.81,
                triggerWordIndex: bfHit.displayWordIndex,
                matchedAnchor: bfHit.matchedText,
                polarity: .positive,
                dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil, searchDetail: nil,
                loveDetail: LoveCandidateDetail(mood: "Butterflies", emoji: "🦋", isHeartbreak: false)
            )
        }

        // 3. Heart Eyes / Admiration
        if let heHit = scope.matchAnyPhrase(["eyes on you", "not take my eyes", "look in your eyes"], allowNegated: true)
            ?? scope.matchAnyWord(["gorgeous", "beautiful", "adore"], allowNegated: false) {
            return SemanticCandidate(
                category: .love,
                confidence: 0.81,
                triggerWordIndex: heHit.displayWordIndex,
                matchedAnchor: heHit.matchedText,
                polarity: .positive,
                dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil, searchDetail: nil,
                loveDetail: LoveCandidateDetail(mood: "Heart eyes", emoji: "😍", isHeartbreak: false)
            )
        }

        // 4. Genuine Romantic Love (STRICTLY non-negated! Blocks "not a lot of love", "don't love you"!)
        if let loveHit = scope.matchAnyPhrase([
            "head over heels", "fall for you", "falling for you", "fell in love", "fall in love",
            "in love", "love you", "loves me", "love me", "my heart", "stole my heart",
            "whole heart", "ride or die", "forever mine", "hold me close", "thinking about you",
            "crazy about you", "still in love", "somebody who loves me", "really loves me"
        ], allowNegated: false) ?? scope.matchAnyWord(["soulmate", "darling", "chemistry"], allowNegated: false) {
            // Double-check we didn't match "my heart" inside an adlib-only or non-romantic idiom
            if scope.matchPhrase("not a lot of love") != nil { return nil }
            let conf = scope.matchAnyPhrase(["in love", "love you", "loves me", "fell in love", "stole my heart", "somebody who loves me"], allowNegated: false) != nil ? 0.83 : 0.78
            return SemanticCandidate(
                category: .love,
                confidence: conf,
                triggerWordIndex: loveHit.displayWordIndex,
                matchedAnchor: loveHit.matchedText,
                polarity: .positive,
                dialogueMatch: nil, phoneDetail: nil, timerDetail: nil, siriDetail: nil, searchDetail: nil,
                loveDetail: LoveCandidateDetail(mood: "All love", emoji: "❤️", isHeartbreak: false)
            )
        }

        return nil
    }
}
