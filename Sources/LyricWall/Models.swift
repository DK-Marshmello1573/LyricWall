import AppKit
import Foundation

enum MusicSource: String, Codable, Equatable {
    case spotify = "Spotify"
    case appleMusic = "Apple Music"

    var bundleIdentifier: String {
        switch self {
        case .spotify: return "com.spotify.client"
        case .appleMusic: return "com.apple.Music"
        }
    }

    var symbolName: String {
        switch self {
        case .spotify: return "dot.radiowaves.left.and.right"
        case .appleMusic: return "music.note"
        }
    }
}

struct TrackInfo: Equatable, Identifiable {
    var id: String { uniqueKey }
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let source: MusicSource
    let artworkURL: String?
    let trackID: String?

    var uniqueKey: String {
        "\(source.rawValue)|\(artist.lowercased())|\(title.lowercased())|\(album.lowercased())"
    }

    var cleanedTitle: String {
        var value = title
        let patterns = [
            "\\s*\\(feat\\..*?\\)",
            "\\s*\\(ft\\..*?\\)",
            "\\s*\\[feat\\..*?\\]",
            "\\s*\\[ft\\..*?\\]",
            "\\s*\\(with .*?\\)",
            "\\s*-\\s*Remaster(ed)?.*$",
            "\\s*\\(Remaster(ed)?.*?\\)",
            "\\s*\\[Remaster(ed)?.*?\\]",
            "\\s*-\\s*\\d{4}\\s*Mix.*$",
            "\\s*\\(Explicit\\)",
            "\\s*\\[Explicit\\]",
            "\\s*\\(Clean\\)",
            "\\s*\\[Clean\\]",
            "\\s*\\(Deluxe.*?\\)",
            "\\s*\\(Bonus Track.*?\\)"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(value.startIndex..., in: value)
                value = regex.stringByReplacingMatches(in: value, options: [], range: range, withTemplate: "")
            }
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? title : trimmed
    }

    var cleanedArtist: String {
        let separators = [",", " feat.", " ft.", " & ", " x "]
        var value = artist
        for sep in separators {
            if let range = value.range(of: sep, options: .caseInsensitive) {
                let candidate = String(value[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if candidate.count >= 2 {
                    value = candidate
                    break
                }
            }
        }
        return value.isEmpty ? artist : value
    }

    var cleanedAlbum: String {
        var value = album
        let patterns = [
            "\\s*\\(Deluxe.*?\\)",
            "\\s*\\[Deluxe.*?\\]",
            "\\s*\\(Expanded.*?\\)",
            "\\s*\\(Collector.*?\\)",
            "\\s*\\(Anniversary.*?\\)",
            "\\s*-\\s*EP$",
            "\\s*-\\s*Single$",
            "\\s*\\(Explicit\\)",
            "\\s*\\[Explicit\\]"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(value.startIndex..., in: value)
                value = regex.stringByReplacingMatches(in: value, options: [], range: range, withTemplate: "")
            }
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? album : trimmed
    }
}

struct LyricWord: Equatable, Codable {
    let text: String
    let startTime: TimeInterval
    let endTime: TimeInterval
}

struct LyricLine: Equatable, Codable, Identifiable {
    let id: Int
    let text: String
    let startTime: TimeInterval
    let endTime: TimeInterval
    let words: [LyricWord]

    var hasExactWordTiming: Bool {
        !words.isEmpty
    }
}

enum LyricsSyncMode: String, Codable, Equatable {
    case wordSynced = "Word Synced"
    case lineSynced = "Line Synced"
    case plain = "Plain Lyrics"
    case instrumental = "Instrumental"
    case notFound = "No Lyrics"
    case loading = "Loading..."
}

struct LyricsDocument: Equatable {
    let trackKey: String
    let syncMode: LyricsSyncMode
    let lines: [LyricLine]
    let instrumental: Bool
    let matchedTitle: String?
    let matchedArtist: String?
    let sourceID: Int?

    static func empty(for key: String, mode: LyricsSyncMode = .notFound) -> LyricsDocument {
        LyricsDocument(
            trackKey: key,
            syncMode: mode,
            lines: [],
            instrumental: mode == .instrumental,
            matchedTitle: nil,
            matchedArtist: nil,
            sourceID: nil
        )
    }
}

struct RGBColor: Equatable {
    let r: CGFloat
    let g: CGFloat
    let b: CGFloat

    var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    var cgColor: CGColor {
        nsColor.cgColor
    }

    func darkened(by factor: CGFloat) -> RGBColor {
        RGBColor(
            r: max(0, min(1, r * factor)),
            g: max(0, min(1, g * factor)),
            b: max(0, min(1, b * factor))
        )
    }

    func mixed(with other: RGBColor, amount: CGFloat) -> RGBColor {
        let t = max(0, min(1, amount))
        return RGBColor(
            r: r + (other.r - r) * t,
            g: g + (other.g - g) * t,
            b: b + (other.b - b) * t
        )
    }

    static let defaultDeep = RGBColor(r: 0.04, g: 0.11, b: 0.22)
    static let defaultMid = RGBColor(r: 0.09, g: 0.20, b: 0.34)
    static let defaultAccent = RGBColor(r: 0.17, g: 0.33, b: 0.50)
}

struct ArtworkPalette: Equatable {
    let deep: RGBColor
    let mid: RGBColor
    let accent: RGBColor
    let edge: RGBColor

    static let `default` = ArtworkPalette(
        deep: .defaultDeep,
        mid: .defaultMid,
        accent: .defaultAccent,
        edge: RGBColor(r: 0.05, g: 0.13, b: 0.25)
    )
}

struct ArtworkResult {
    let trackKey: String
    let staticImage: NSImage?
    let staticURL: URL?
    let animatedSquareURL: URL?
    let animatedTallURL: URL?
    let palette: ArtworkPalette
    let appleMusicAlbumURL: URL?

    func preferredAnimatedURL(preferTall: Bool) -> URL? {
        if preferTall {
            return animatedTallURL ?? animatedSquareURL
        }
        return animatedSquareURL ?? animatedTallURL
    }
}
