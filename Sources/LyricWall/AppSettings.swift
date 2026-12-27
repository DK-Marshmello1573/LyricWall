import Foundation
import ServiceManagement
import SwiftUI

enum LiveOSWidgetGroup: String, CaseIterable, Identifiable {
    case communication = "Communication & Social"
    case travel = "Travel, Rides & Maps"
    case money = "Money, Finance & Shopping"
    case entertainment = "Entertainment & Media"
    case gaming = "Gaming & Sports"
    case health = "Health, Mood & Dining"
    case devices = "Devices & System"
    case utilities = "Home, Nature & Utilities"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .communication: return "message.fill"
        case .travel: return "map.fill"
        case .money: return "creditcard.fill"
        case .entertainment: return "sparkles.tv.fill"
        case .gaming: return "gamecontroller.fill"
        case .health: return "heart.fill"
        case .devices: return "iphone"
        case .utilities: return "sun.max.fill"
        }
    }

    var categories: [LiveOSWidgetCategory] {
        LiveOSWidgetCategory.allCases.filter { $0.group == self }
    }
}

enum LiveOSWidgetCategory: String, CaseIterable, Identifiable {
    // Original 41 bespoke widgets
    case maps = "maps"
    case wallet = "wallet"
    case stocks = "stocks"
    case messages = "messages"
    case phone = "phone"
    case gameCenter = "gameCenter"
    case weather = "weather"
    case boardingPass = "boardingPass"
    case siri = "siri"
    case noiseMeter = "noiseMeter"
    case reminders = "reminders"
    case smartHome = "smartHome"
    case doorbell = "doorbell"
    case targetRadar = "targetRadar"
    case tradeOffer = "tradeOffer"
    case heartPulse = "heartPulse"
    case odometer = "odometer"
    case growth = "growth"
    case clock = "clock"
    case timer = "timer"
    case battery = "battery"
    case camera = "camera"
    case calendar = "calendar"
    case fitness = "fitness"
    case focus = "focus"
    case spotlight = "spotlight"
    case airdrop = "airdrop"
    case notes = "notes"
    case dining = "dining"
    case love = "love"
    case vinyl = "vinyl"
    case musicPlayer = "musicPlayer"
    case fashion = "fashion"
    case socialFeed = "socialFeed"
    case arcadeGame = "arcadeGame"
    case scanner = "scanner"
    case voiceMemo = "voiceMemo"
    case translate = "translate"
    case compass = "compass"
    case calculator = "calculator"
    case radio = "radio"
    case screenTime = "screenTime"
    case faceID = "faceID"

    // 72 New Widgets & Notification Types
    // Communication & Social (10)
    case mail = "mail"
    case facetime = "facetime"
    case snapchat = "snapchat"
    case instagram = "instagram"
    case tiktok = "tiktok"
    case twitterX = "twitterX"
    case discord = "discord"
    case datingMatch = "datingMatch"
    case groupPoll = "groupPoll"
    case beReal = "beReal"

    // Travel, Rides & Transit (10)
    case rideshare = "rideshare"
    case subway = "subway"
    case parking = "parking"
    case gasFuel = "gasFuel"
    case speedometer = "speedometer"
    case hotelKey = "hotelKey"
    case carKey = "carKey"
    case passport = "passport"
    case boatYacht = "boatYacht"
    case helicopter = "helicopter"

    // Money, Finance & Shopping (10)
    case venmoCashApp = "venmoCashApp"
    case crypto = "crypto"
    case bankVault = "bankVault"
    case delivery = "delivery"
    case packageTrack = "packageTrack"
    case sneakerDrop = "sneakerDrop"
    case shoppingCart = "shoppingCart"
    case jewelryVault = "jewelryVault"
    case auctionBid = "auctionBid"
    case rentBill = "rentBill"

    // Entertainment, Media & Events (10)
    case shazam = "shazam"
    case cinema = "cinema"
    case concertTicket = "concertTicket"
    case youtube = "youtube"
    case twitch = "twitch"
    case podcast = "podcast"
    case books = "books"
    case karaoke = "karaoke"
    case metronome = "metronome"
    case newsAlert = "newsAlert"

    // Gaming & Sports (8)
    case basketball = "basketball"
    case football = "football"
    case soccer = "soccer"
    case boxingUFC = "boxingUFC"
    case racingF1 = "racingF1"
    case chess = "chess"
    case esports = "esports"
    case trophyCase = "trophyCase"

    // Health, Wellness & Mood (8)
    case sleep = "sleep"
    case mindfulness = "mindfulness"
    case hydration = "hydration"
    case steps = "steps"
    case caffeine = "caffeine"
    case pharmacy = "pharmacy"
    case moodCheck = "moodCheck"
    case journal = "journal"

    // Devices, Network & System (8)
    case airpods = "airpods"
    case findMy = "findMy"
    case emergencySOS = "emergencySOS"
    case wifiSignal = "wifiSignal"
    case vpnShield = "vpnShield"
    case screenRecord = "screenRecord"
    case softwareUpdate = "softwareUpdate"
    case storageAlert = "storageAlert"

    // Home, Nature & Utilities (8)
    case moonPhase = "moonPhase"
    case airQuality = "airQuality"
    case uvSunrise = "uvSunrise"
    case magicEightBall = "magicEightBall"
    case horoscope = "horoscope"
    case dictionary = "dictionary"
    case safariTab = "safariTab"
    case flashlight = "flashlight"

    var id: String { rawValue }

    var group: LiveOSWidgetGroup {
        switch self {
        case .messages, .phone, .socialFeed, .airdrop, .mail, .facetime, .snapchat, .instagram, .tiktok, .twitterX, .discord, .datingMatch, .groupPoll, .beReal:
            return .communication
        case .maps, .boardingPass, .odometer, .compass, .rideshare, .subway, .parking, .gasFuel, .speedometer, .hotelKey, .carKey, .passport, .boatYacht, .helicopter:
            return .travel
        case .wallet, .stocks, .tradeOffer, .calculator, .venmoCashApp, .crypto, .bankVault, .delivery, .packageTrack, .sneakerDrop, .shoppingCart, .jewelryVault, .auctionBid, .rentBill:
            return .money
        case .vinyl, .musicPlayer, .camera, .radio, .voiceMemo, .shazam, .cinema, .concertTicket, .youtube, .twitch, .podcast, .books, .karaoke, .metronome, .newsAlert:
            return .entertainment
        case .gameCenter, .arcadeGame, .targetRadar, .basketball, .football, .soccer, .boxingUFC, .racingF1, .chess, .esports, .trophyCase:
            return .gaming
        case .heartPulse, .fitness, .love, .dining, .sleep, .mindfulness, .hydration, .steps, .caffeine, .pharmacy, .moodCheck, .journal:
            return .health
        case .siri, .battery, .focus, .faceID, .screenTime, .spotlight, .airpods, .findMy, .emergencySOS, .wifiSignal, .vpnShield, .screenRecord, .softwareUpdate, .storageAlert:
            return .devices
        case .weather, .smartHome, .doorbell, .noiseMeter, .clock, .timer, .calendar, .reminders, .notes, .translate, .growth, .fashion, .scanner, .moonPhase, .airQuality, .uvSunrise, .magicEightBall, .horoscope, .dictionary, .safariTab, .flashlight:
            return .utilities
        }
    }

    var label: String {
        switch self {
        case .maps: return "Apple Maps"
        case .wallet: return "Apple Wallet"
        case .stocks: return "Stocks"
        case .messages: return "Messages"
        case .phone: return "Phone Call"
        case .gameCenter: return "Game Center"
        case .weather: return "Weather"
        case .boardingPass: return "Boarding Pass"
        case .siri: return "Siri"
        case .noiseMeter: return "Noise Meter"
        case .reminders: return "Reminders"
        case .smartHome: return "Smart Home"
        case .doorbell: return "Doorbell Camera"
        case .targetRadar: return "Target Radar"
        case .tradeOffer: return "Trade Offer"
        case .heartPulse: return "Heart Pulse"
        case .odometer: return "Odometer"
        case .growth: return "Growth Sprout"
        case .clock: return "Clock & Alarm"
        case .timer: return "Countdown Timer"
        case .battery: return "Battery"
        case .camera: return "Camera"
        case .calendar: return "Calendar"
        case .fitness: return "Activity Rings"
        case .focus: return "Focus Mode"
        case .spotlight: return "Spotlight Search"
        case .airdrop: return "AirDrop"
        case .notes: return "Notes"
        case .dining: return "Dining & Meal"
        case .love: return "Love & Vibe"
        case .vinyl: return "Vinyl & Studio"
        case .musicPlayer: return "Music Player"
        case .fashion: return "Style & Fit"
        case .socialFeed: return "Social Feed"
        case .arcadeGame: return "Games & HP"
        case .scanner: return "Originality Scan"
        case .voiceMemo: return "Voice Memos"
        case .translate: return "Translate"
        case .compass: return "Compass"
        case .calculator: return "Calculator"
        case .radio: return "FM Radio"
        case .screenTime: return "Screen Time"
        case .faceID: return "Face ID & Lock"
        // New 72
        case .mail: return "Mail Inbox"
        case .facetime: return "FaceTime Video"
        case .snapchat: return "Snapchat Streak"
        case .instagram: return "Instagram Story"
        case .tiktok: return "TikTok Live"
        case .twitterX: return "X / Post"
        case .discord: return "Discord Voice"
        case .datingMatch: return "Dating Match"
        case .groupPoll: return "Group Poll"
        case .beReal: return "BeReal Alert"
        case .rideshare: return "Uber & Lyft"
        case .subway: return "Subway & Train"
        case .parking: return "Parked Car"
        case .gasFuel: return "Fuel & EV"
        case .speedometer: return "Speedometer"
        case .hotelKey: return "Hotel Key"
        case .carKey: return "Digital Car Key"
        case .passport: return "Passport Stamp"
        case .boatYacht: return "Yacht & Marine"
        case .helicopter: return "Helipad / Air"
        case .venmoCashApp: return "Peer Pay"
        case .crypto: return "Crypto Market"
        case .bankVault: return "Bank Account"
        case .delivery: return "Food Delivery"
        case .packageTrack: return "Package Track"
        case .sneakerDrop: return "Sneaker Drop"
        case .shoppingCart: return "Shopping Bag"
        case .jewelryVault: return "Jewelry Vault"
        case .auctionBid: return "Live Auction"
        case .rentBill: return "Rent & Bills"
        case .shazam: return "Shazam Match"
        case .cinema: return "Cinema & TV"
        case .concertTicket: return "Concert Ticket"
        case .youtube: return "YouTube Video"
        case .twitch: return "Livestream"
        case .podcast: return "Podcasts"
        case .books: return "Apple Books"
        case .karaoke: return "Karaoke Sing"
        case .metronome: return "BPM & Tempo"
        case .newsAlert: return "Breaking News"
        case .basketball: return "Basketball Live"
        case .football: return "Football Live"
        case .soccer: return "Soccer Match"
        case .boxingUFC: return "Fight Night"
        case .racingF1: return "Track Lap"
        case .chess: return "Chess Match"
        case .esports: return "Console Gaming"
        case .trophyCase: return "Awards & Plaques"
        case .sleep: return "Sleep Tracker"
        case .mindfulness: return "Mindfulness"
        case .hydration: return "Hydration"
        case .steps: return "Step Counter"
        case .caffeine: return "Caffeine & Brew"
        case .pharmacy: return "Remedy & Rx"
        case .moodCheck: return "State of Mind"
        case .journal: return "Apple Journal"
        case .airpods: return "AirPods HUD"
        case .findMy: return "Find My Radar"
        case .emergencySOS: return "Emergency SOS"
        case .wifiSignal: return "5G & Signal"
        case .vpnShield: return "Privacy & VPN"
        case .screenRecord: return "Screen Record"
        case .softwareUpdate: return "OS Update"
        case .storageAlert: return "iCloud Storage"
        case .moonPhase: return "Moon & Space"
        case .airQuality: return "Air Quality"
        case .uvSunrise: return "Golden Hour"
        case .magicEightBall: return "Magic 8-Ball"
        case .horoscope: return "Astrology"
        case .dictionary: return "Dictionary"
        case .safariTab: return "Safari Browser"
        case .flashlight: return "Spotlight Beam"
        }
    }

    var symbolName: String {
        switch self {
        case .maps: return "map.fill"
        case .wallet: return "creditcard.fill"
        case .stocks: return "chart.line.uptrend.xyaxis"
        case .messages: return "message.fill"
        case .phone: return "phone.fill"
        case .gameCenter: return "trophy.fill"
        case .weather: return "cloud.sun.fill"
        case .boardingPass: return "airplane"
        case .siri: return "sparkles"
        case .noiseMeter: return "waveform.path.ecg"
        case .reminders: return "checklist"
        case .smartHome: return "house.fill"
        case .doorbell: return "video.fill"
        case .targetRadar: return "scope"
        case .tradeOffer: return "arrow.left.arrow.right"
        case .heartPulse: return "heart.fill"
        case .odometer: return "car.fill"
        case .growth: return "leaf.fill"
        case .clock: return "alarm.fill"
        case .timer: return "timer"
        case .battery: return "battery.100.bolt"
        case .camera: return "camera.fill"
        case .calendar: return "calendar"
        case .fitness: return "figure.run"
        case .focus: return "moon.fill"
        case .spotlight: return "magnifyingglass"
        case .airdrop: return "airplayaudio"
        case .notes: return "note.text"
        case .dining: return "fork.knife"
        case .love: return "heart.circle.fill"
        case .vinyl: return "opticaldisc.fill"
        case .musicPlayer: return "play.circle.fill"
        case .fashion: return "tshirt.fill"
        case .socialFeed: return "hand.thumbsup.fill"
        case .arcadeGame: return "gamecontroller.fill"
        case .scanner: return "viewfinder"
        case .voiceMemo: return "waveform.circle.fill"
        case .translate: return "globe"
        case .compass: return "safari.fill"
        case .calculator: return "plus.forwardslash.minus"
        case .radio: return "radio.fill"
        case .screenTime: return "hourglass"
        case .faceID: return "faceid"
        // New 72
        case .mail: return "envelope.fill"
        case .facetime: return "video.fill"
        case .snapchat: return "flame.fill"
        case .instagram: return "camera.aperture"
        case .tiktok: return "music.note.tv.fill"
        case .twitterX: return "bubble.left.and.bubble.right.fill"
        case .discord: return "headphones"
        case .datingMatch: return "heart.text.square.fill"
        case .groupPoll: return "chart.bar.xaxis"
        case .beReal: return "camera.on.rectangle.fill"
        case .rideshare: return "car.side.fill"
        case .subway: return "tram.fill"
        case .parking: return "parkingsign.circle.fill"
        case .gasFuel: return "fuelpump.fill"
        case .speedometer: return "gauge.with.needle.fill"
        case .hotelKey: return "key.card.fill"
        case .carKey: return "car.circle.fill"
        case .passport: return "globe.americas.fill"
        case .boatYacht: return "ferry.fill"
        case .helicopter: return "airplane.circle.fill"
        case .venmoCashApp: return "dollarsign.arrow.circlepath"
        case .crypto: return "bitcoinsign.circle.fill"
        case .bankVault: return "building.columns.fill"
        case .delivery: return "takeoutbag.and.cup.and.straw.fill"
        case .packageTrack: return "shippingbox.fill"
        case .sneakerDrop: return "shoe.fill"
        case .shoppingCart: return "bag.fill"
        case .jewelryVault: return "diamond.fill"
        case .auctionBid: return "hammer.fill"
        case .rentBill: return "doc.text.fill"
        case .shazam: return "shazam.logo.fill"
        case .cinema: return "film.fill"
        case .concertTicket: return "ticket.fill"
        case .youtube: return "play.rectangle.fill"
        case .twitch: return "dot.radiowaves.left.and.right"
        case .podcast: return "mic.fill"
        case .books: return "book.fill"
        case .karaoke: return "music.mic"
        case .metronome: return "metronome.fill"
        case .newsAlert: return "newspaper.fill"
        case .basketball: return "basketball.fill"
        case .football: return "football.fill"
        case .soccer: return "soccerball"
        case .boxingUFC: return "figure.boxing"
        case .racingF1: return "flag.checkered"
        case .chess: return "crown.fill"
        case .esports: return "arcade.stick.console.fill"
        case .trophyCase: return "medal.fill"
        case .sleep: return "bed.double.fill"
        case .mindfulness: return "wind"
        case .hydration: return "drop.fill"
        case .steps: return "figure.walk"
        case .caffeine: return "cup.and.saucer.fill"
        case .pharmacy: return "cross.case.fill"
        case .moodCheck: return "brain.head.profile"
        case .journal: return "book.closed.fill"
        case .airpods: return "airpodspro"
        case .findMy: return "location.circle.fill"
        case .emergencySOS: return "sos.circle.fill"
        case .wifiSignal: return "antenna.radiowaves.left.and.right"
        case .vpnShield: return "lock.shield.fill"
        case .screenRecord: return "record.circle.fill"
        case .softwareUpdate: return "arrow.triangle.2.circlepath.circle.fill"
        case .storageAlert: return "icloud.fill"
        case .moonPhase: return "moon.stars.fill"
        case .airQuality: return "aqi.medium"
        case .uvSunrise: return "sun.horizon.fill"
        case .magicEightBall: return "8.circle.fill"
        case .horoscope: return "sparkles"
        case .dictionary: return "character.book.closed.fill"
        case .safariTab: return "safari.fill"
        case .flashlight: return "flashlight.on.fill"
        }
    }
}

enum WallpaperTheme: String, CaseIterable, Identifiable {
    case classic = "classic"
    case liveOS = "liveOS"
    case terminal = "terminal"
    case kineticEdit = "kineticEdit"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .classic: return "Classic Split"
        case .liveOS: return "Live OS Widgets"
        case .terminal: return "Terminal & Preview"
        case .kineticEdit: return "Kinetic Edit"
        }
    }

    var symbolName: String {
        switch self {
        case .classic: return "rectangle.split.2x1.fill"
        case .liveOS: return "square.grid.2x2.fill"
        case .terminal: return "apple.terminal.fill"
        case .kineticEdit: return "film.stack.fill"
        }
    }
}

enum KineticEditColorMode: String, CaseIterable, Identifiable {
    case autoCuts = "autoCuts"
    case studioLight = "studioLight"
    case studioDark = "studioDark"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .autoCuts: return "Auto Light & Dark Cuts"
        case .studioLight: return "Studio White"
        case .studioDark: return "Studio Dark"
        }
    }
}

enum KineticEditAccentMode: String, CaseIterable, Identifiable {
    case appleClassic = "appleClassic"
    case albumAdaptive = "albumAdaptive"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .appleClassic: return "Apple Editorial"
        case .albumAdaptive: return "Album Palette"
        }
    }
}

enum IdleBehavior: String, CaseIterable, Identifiable {
    case dim = "dim"
    case keep = "keep"
    case hide = "hide"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dim: return "Dim & Keep"
        case .keep: return "Keep Visible"
        case .hide: return "Show Normal Desktop"
        }
    }
}

enum DisplaySelection: String, Equatable {
    case main = "main"
    case all = "all"
}

enum BadgePosition: String, CaseIterable, Identifiable {
    case topLeft = "topLeft"
    case topCenter = "topCenter"
    case topRight = "topRight"
    case bottomLeft = "bottomLeft"
    case bottomCenter = "bottomCenter"
    case bottomRight = "bottomRight"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topCenter: return "Top Center"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomCenter: return "Bottom Center"
        case .bottomRight: return "Bottom Right"
        }
    }

    var alignment: Alignment {
        switch self {
        case .topLeft: return .topLeading
        case .topCenter: return .top
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomCenter: return .bottom
        case .bottomRight: return .bottomTrailing
        }
    }
}

enum LyricVisualEffect: String, CaseIterable, Identifiable {
    case none = "none"
    case starburst = "starburst"
    case sparkleTrail = "sparkleTrail"
    case embers = "embers"
    case petals = "petals"
    case musicNotes = "musicNotes"
    case ripples = "ripples"
    case wordAura = "wordAura"
    case auroraRibbon = "auroraRibbon"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "None"
        case .starburst: return "Starburst"
        case .sparkleTrail: return "Sparkle Trail"
        case .embers: return "Rising Embers"
        case .petals: return "Petal Drift"
        case .musicNotes: return "Music Notes"
        case .ripples: return "Sound Ripples"
        case .wordAura: return "Word Aura"
        case .auroraRibbon: return "Aurora Ribbon"
        }
    }

    var symbolName: String {
        switch self {
        case .none: return "nosign"
        case .starburst: return "sparkles"
        case .sparkleTrail: return "wand.and.stars"
        case .embers: return "flame.fill"
        case .petals: return "wind"
        case .musicNotes: return "music.note"
        case .ripples: return "dot.radiowaves.left.and.right"
        case .wordAura: return "sun.max.fill"
        case .auroraRibbon: return "scribble.variable"
        }
    }
}

enum VisualEffectColorMode: String, CaseIterable, Identifiable {
    case album = "album"
    case white = "white"
    case gold = "gold"
    case prismatic = "prismatic"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .album: return "Album Palette"
        case .white: return "Pure White"
        case .gold: return "Warm Gold"
        case .prismatic: return "Prismatic"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let wallpaperTheme = "wallpaperTheme"
        static let isWallpaperEnabled = "isWallpaperEnabled"
        static let preferAnimatedArtwork = "preferAnimatedArtwork"
        static let preferTallAnimatedArtwork = "preferTallAnimatedArtwork"
        static let lyricsOffset = "lyricsOffset"
        static let fontScale = "fontScale"
        static let artworkWidthFraction = "artworkWidthFraction"
        static let blurIntensity = "blurIntensity"
        static let idleBehavior = "idleBehavior"
        static let displaySelection = "displaySelection"
        static let showSubtleMetadata = "showSubtleMetadata"
        static let badgePosition = "badgePosition"
        static let showUnsungDimming = "showUnsungDimming"
        static let backgroundDrift = "backgroundDrift"
        static let useWordSyncInterpolation = "useWordSyncInterpolation"
        static let visualEffect = "visualEffect"
        static let visualEffectColorMode = "visualEffectColorMode"
        static let visualEffectIntensity = "visualEffectIntensity"
        static let autoCheckForUpdates = "autoCheckForUpdates"
        static let liveOSShowWidgets = "liveOSShowWidgets"
        static let liveOSShowNotifications = "liveOSShowNotifications"
        static let liveOSShowDynamicIsland = "liveOSShowDynamicIsland"
        static let liveOSShowSiriPopup = "liveOSShowSiriPopup"
        static let liveOSShowEmojis = "liveOSShowEmojis"
        static let liveOSDisabledWidgets = "liveOSDisabledWidgets"
        static let terminalWindowsDraggable = "terminalWindowsDraggable"
        static let terminalFontSize = "terminalFontSize"
        static let terminalWindowOpacity = "terminalWindowOpacity"
        static let terminalShowTimestamps = "terminalShowTimestamps"
        static let terminalPreviewX = "terminalPreviewX"
        static let terminalPreviewY = "terminalPreviewY"
        static let terminalPreviewW = "terminalPreviewW"
        static let terminalPreviewH = "terminalPreviewH"
        static let terminalWindowX = "terminalWindowX"
        static let terminalWindowY = "terminalWindowY"
        static let terminalWindowW = "terminalWindowW"
        static let terminalWindowH = "terminalWindowH"
        static let kineticColorMode = "kineticColorMode"
        static let kineticAccentMode = "kineticAccentMode"
        static let kineticShowContextualScenes = "kineticShowContextualScenes"
        static let kineticBeatPulse = "kineticBeatPulse"
    }

    @Published var wallpaperTheme: WallpaperTheme {
        didSet { defaults.set(wallpaperTheme.rawValue, forKey: Keys.wallpaperTheme) }
    }

    @Published var isWallpaperEnabled: Bool {
        didSet { defaults.set(isWallpaperEnabled, forKey: Keys.isWallpaperEnabled) }
    }

    @Published var preferAnimatedArtwork: Bool {
        didSet { defaults.set(preferAnimatedArtwork, forKey: Keys.preferAnimatedArtwork) }
    }

    @Published var preferTallAnimatedArtwork: Bool {
        didSet { defaults.set(preferTallAnimatedArtwork, forKey: Keys.preferTallAnimatedArtwork) }
    }

    @Published var lyricsOffset: Double {
        didSet { defaults.set(lyricsOffset, forKey: Keys.lyricsOffset) }
    }

    @Published var fontScale: Double {
        didSet { defaults.set(fontScale, forKey: Keys.fontScale) }
    }

    @Published var artworkWidthFraction: Double {
        didSet { defaults.set(artworkWidthFraction, forKey: Keys.artworkWidthFraction) }
    }

    @Published var blurIntensity: Double {
        didSet { defaults.set(blurIntensity, forKey: Keys.blurIntensity) }
    }

    @Published var idleBehavior: IdleBehavior {
        didSet { defaults.set(idleBehavior.rawValue, forKey: Keys.idleBehavior) }
    }

    @Published var displaySelection: DisplaySelection {
        didSet { defaults.set(displaySelection.rawValue, forKey: Keys.displaySelection) }
    }

    @Published var showSubtleMetadata: Bool {
        didSet { defaults.set(showSubtleMetadata, forKey: Keys.showSubtleMetadata) }
    }

    @Published var badgePosition: BadgePosition {
        didSet { defaults.set(badgePosition.rawValue, forKey: Keys.badgePosition) }
    }

    @Published var backgroundDrift: Bool {
        didSet { defaults.set(backgroundDrift, forKey: Keys.backgroundDrift) }
    }

    @Published var useWordSyncInterpolation: Bool {
        didSet { defaults.set(useWordSyncInterpolation, forKey: Keys.useWordSyncInterpolation) }
    }

    @Published var visualEffect: LyricVisualEffect {
        didSet { defaults.set(visualEffect.rawValue, forKey: Keys.visualEffect) }
    }

    @Published var visualEffectColorMode: VisualEffectColorMode {
        didSet { defaults.set(visualEffectColorMode.rawValue, forKey: Keys.visualEffectColorMode) }
    }

    @Published var visualEffectIntensity: Double {
        didSet { defaults.set(visualEffectIntensity, forKey: Keys.visualEffectIntensity) }
    }

    @Published var autoCheckForUpdates: Bool {
        didSet { defaults.set(autoCheckForUpdates, forKey: Keys.autoCheckForUpdates) }
    }

    @Published var liveOSShowWidgets: Bool {
        didSet { defaults.set(liveOSShowWidgets, forKey: Keys.liveOSShowWidgets) }
    }

    @Published var liveOSShowNotifications: Bool {
        didSet { defaults.set(liveOSShowNotifications, forKey: Keys.liveOSShowNotifications) }
    }

    @Published var liveOSShowDynamicIsland: Bool {
        didSet { defaults.set(liveOSShowDynamicIsland, forKey: Keys.liveOSShowDynamicIsland) }
    }

    @Published var liveOSShowSiriPopup: Bool {
        didSet { defaults.set(liveOSShowSiriPopup, forKey: Keys.liveOSShowSiriPopup) }
    }

    @Published var liveOSShowEmojis: Bool {
        didSet { defaults.set(liveOSShowEmojis, forKey: Keys.liveOSShowEmojis) }
    }

    @Published var liveOSDisabledWidgets: Set<String> {
        didSet { defaults.set(Array(liveOSDisabledWidgets), forKey: Keys.liveOSDisabledWidgets) }
    }

    // Terminal & Preview Style Settings (normalized screen-relative positions 0...1)
    @Published var terminalWindowsDraggable: Bool {
        didSet { defaults.set(terminalWindowsDraggable, forKey: Keys.terminalWindowsDraggable) }
    }

    @Published var terminalFontSize: Double {
        didSet { defaults.set(terminalFontSize, forKey: Keys.terminalFontSize) }
    }

    @Published var terminalWindowOpacity: Double {
        didSet { defaults.set(terminalWindowOpacity, forKey: Keys.terminalWindowOpacity) }
    }

    @Published var terminalShowTimestamps: Bool {
        didSet { defaults.set(terminalShowTimestamps, forKey: Keys.terminalShowTimestamps) }
    }

    @Published var terminalPreviewX: Double {
        didSet { defaults.set(terminalPreviewX, forKey: Keys.terminalPreviewX) }
    }

    @Published var terminalPreviewY: Double {
        didSet { defaults.set(terminalPreviewY, forKey: Keys.terminalPreviewY) }
    }

    @Published var terminalPreviewW: Double {
        didSet { defaults.set(terminalPreviewW, forKey: Keys.terminalPreviewW) }
    }

    @Published var terminalPreviewH: Double {
        didSet { defaults.set(terminalPreviewH, forKey: Keys.terminalPreviewH) }
    }

    @Published var terminalWindowX: Double {
        didSet { defaults.set(terminalWindowX, forKey: Keys.terminalWindowX) }
    }

    @Published var terminalWindowY: Double {
        didSet { defaults.set(terminalWindowY, forKey: Keys.terminalWindowY) }
    }

    @Published var terminalWindowW: Double {
        didSet { defaults.set(terminalWindowW, forKey: Keys.terminalWindowW) }
    }

    @Published var terminalWindowH: Double {
        didSet { defaults.set(terminalWindowH, forKey: Keys.terminalWindowH) }
    }

    // Kinetic Edit Style Settings
    @Published var kineticColorMode: KineticEditColorMode {
        didSet { defaults.set(kineticColorMode.rawValue, forKey: Keys.kineticColorMode) }
    }

    @Published var kineticAccentMode: KineticEditAccentMode {
        didSet { defaults.set(kineticAccentMode.rawValue, forKey: Keys.kineticAccentMode) }
    }

    @Published var kineticShowContextualScenes: Bool {
        didSet { defaults.set(kineticShowContextualScenes, forKey: Keys.kineticShowContextualScenes) }
    }

    @Published var kineticBeatPulse: Bool {
        didSet { defaults.set(kineticBeatPulse, forKey: Keys.kineticBeatPulse) }
    }

    /// Monotonically increments whenever the user resets positions so desktop windows snap immediately.
    @Published var terminalLayoutResetToken: Int = 0

    func resetTerminalWindowLayout() {
        terminalPreviewX = 0.025
        terminalPreviewY = 0.28
        terminalPreviewW = 0.45
        terminalPreviewH = 0.62
        terminalWindowX = 0.36
        terminalWindowY = 0.13
        terminalWindowW = 0.56
        terminalWindowH = 0.54
        terminalLayoutResetToken += 1
    }

    func isWidgetEnabled(_ category: LiveOSWidgetCategory) -> Bool {
        liveOSShowWidgets && !liveOSDisabledWidgets.contains(category.rawValue)
    }

    func setWidget(_ category: LiveOSWidgetCategory, enabled: Bool) {
        if enabled {
            liveOSDisabledWidgets.remove(category.rawValue)
        } else {
            liveOSDisabledWidgets.insert(category.rawValue)
        }
    }

    func setWidgetGroup(_ group: LiveOSWidgetGroup, enabled: Bool) {
        for cat in group.categories {
            if enabled {
                liveOSDisabledWidgets.remove(cat.rawValue)
            } else {
                liveOSDisabledWidgets.insert(cat.rawValue)
            }
        }
    }

    func enabledCount(in group: LiveOSWidgetGroup) -> Int {
        group.categories.filter { !liveOSDisabledWidgets.contains($0.rawValue) }.count
    }

    @Published var launchAtLogin: Bool = false

    private init() {
        let rawTheme = defaults.string(forKey: Keys.wallpaperTheme) ?? WallpaperTheme.liveOS.rawValue
        self.wallpaperTheme = WallpaperTheme(rawValue: rawTheme) ?? .liveOS
        self.isWallpaperEnabled = defaults.object(forKey: Keys.isWallpaperEnabled) as? Bool ?? true
        self.preferAnimatedArtwork = defaults.object(forKey: Keys.preferAnimatedArtwork) as? Bool ?? true
        self.preferTallAnimatedArtwork = defaults.object(forKey: Keys.preferTallAnimatedArtwork) as? Bool ?? false
        self.lyricsOffset = defaults.object(forKey: Keys.lyricsOffset) as? Double ?? 0.0
        self.fontScale = defaults.object(forKey: Keys.fontScale) as? Double ?? 1.0
        self.artworkWidthFraction = defaults.object(forKey: Keys.artworkWidthFraction) as? Double ?? 0.56
        self.blurIntensity = defaults.object(forKey: Keys.blurIntensity) as? Double ?? 1.0

        let rawIdle = defaults.string(forKey: Keys.idleBehavior) ?? IdleBehavior.dim.rawValue
        self.idleBehavior = IdleBehavior(rawValue: rawIdle) ?? .dim

        let rawDisplay = defaults.string(forKey: Keys.displaySelection) ?? DisplaySelection.main.rawValue
        self.displaySelection = DisplaySelection(rawValue: rawDisplay) ?? .main

        self.showSubtleMetadata = defaults.object(forKey: Keys.showSubtleMetadata) as? Bool ?? false
        let rawBadgePos = defaults.string(forKey: Keys.badgePosition) ?? BadgePosition.topRight.rawValue
        self.badgePosition = BadgePosition(rawValue: rawBadgePos) ?? .topRight
        self.backgroundDrift = defaults.object(forKey: Keys.backgroundDrift) as? Bool ?? true
        self.useWordSyncInterpolation = defaults.object(forKey: Keys.useWordSyncInterpolation) as? Bool ?? true

        let rawEffect = defaults.string(forKey: Keys.visualEffect) ?? LyricVisualEffect.starburst.rawValue
        self.visualEffect = LyricVisualEffect(rawValue: rawEffect) ?? .starburst

        let rawColorMode = defaults.string(forKey: Keys.visualEffectColorMode) ?? VisualEffectColorMode.album.rawValue
        self.visualEffectColorMode = VisualEffectColorMode(rawValue: rawColorMode) ?? .album

        self.visualEffectIntensity = defaults.object(forKey: Keys.visualEffectIntensity) as? Double ?? 1.0
        self.autoCheckForUpdates = defaults.object(forKey: Keys.autoCheckForUpdates) as? Bool ?? true
        self.liveOSShowWidgets = defaults.object(forKey: Keys.liveOSShowWidgets) as? Bool ?? true
        self.liveOSShowNotifications = defaults.object(forKey: Keys.liveOSShowNotifications) as? Bool ?? true
        self.liveOSShowDynamicIsland = defaults.object(forKey: Keys.liveOSShowDynamicIsland) as? Bool ?? true
        self.liveOSShowSiriPopup = defaults.object(forKey: Keys.liveOSShowSiriPopup) as? Bool ?? true
        self.liveOSShowEmojis = defaults.object(forKey: Keys.liveOSShowEmojis) as? Bool ?? true
        let disabledArr = defaults.stringArray(forKey: Keys.liveOSDisabledWidgets) ?? []
        self.liveOSDisabledWidgets = Set(disabledArr)

        self.terminalWindowsDraggable = defaults.object(forKey: Keys.terminalWindowsDraggable) as? Bool ?? true
        self.terminalFontSize = defaults.object(forKey: Keys.terminalFontSize) as? Double ?? 14.0
        self.terminalWindowOpacity = defaults.object(forKey: Keys.terminalWindowOpacity) as? Double ?? 0.95
        self.terminalShowTimestamps = defaults.object(forKey: Keys.terminalShowTimestamps) as? Bool ?? true
        self.terminalPreviewX = defaults.object(forKey: Keys.terminalPreviewX) as? Double ?? 0.025
        self.terminalPreviewY = defaults.object(forKey: Keys.terminalPreviewY) as? Double ?? 0.28
        self.terminalPreviewW = defaults.object(forKey: Keys.terminalPreviewW) as? Double ?? 0.45
        self.terminalPreviewH = defaults.object(forKey: Keys.terminalPreviewH) as? Double ?? 0.62
        self.terminalWindowX = defaults.object(forKey: Keys.terminalWindowX) as? Double ?? 0.36
        self.terminalWindowY = defaults.object(forKey: Keys.terminalWindowY) as? Double ?? 0.13
        self.terminalWindowW = defaults.object(forKey: Keys.terminalWindowW) as? Double ?? 0.56
        self.terminalWindowH = defaults.object(forKey: Keys.terminalWindowH) as? Double ?? 0.54

        let rawKineticColor = defaults.string(forKey: Keys.kineticColorMode) ?? KineticEditColorMode.autoCuts.rawValue
        self.kineticColorMode = KineticEditColorMode(rawValue: rawKineticColor) ?? .autoCuts
        let rawKineticAccent = defaults.string(forKey: Keys.kineticAccentMode) ?? KineticEditAccentMode.appleClassic.rawValue
        self.kineticAccentMode = KineticEditAccentMode(rawValue: rawKineticAccent) ?? .appleClassic
        self.kineticShowContextualScenes = defaults.object(forKey: Keys.kineticShowContextualScenes) as? Bool ?? true
        self.kineticBeatPulse = defaults.object(forKey: Keys.kineticBeatPulse) as? Bool ?? true

        if #available(macOS 13.0, *) {
            self.launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard #available(macOS 13.0, *) else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    func resetVisualDefaults() {
        fontScale = 1.0
        artworkWidthFraction = 0.56
        blurIntensity = 1.0
        lyricsOffset = 0.0
        showSubtleMetadata = false
        badgePosition = .topRight
        backgroundDrift = true
        preferTallAnimatedArtwork = false
        useWordSyncInterpolation = true
        visualEffect = .starburst
        visualEffectColorMode = .album
        visualEffectIntensity = 1.0
    }
}
