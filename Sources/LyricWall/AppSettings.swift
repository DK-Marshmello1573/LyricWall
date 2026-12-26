import Foundation
import ServiceManagement
import SwiftUI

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

    @Published var launchAtLogin: Bool = false

    private init() {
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
