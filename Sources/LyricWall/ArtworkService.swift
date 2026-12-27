import AppKit
import Foundation

private struct ITunesSearchResponse: Decodable {
    let resultCount: Int
    let results: [ITunesItem]
}

private struct ITunesItem: Decodable {
    let collectionId: Int?
    let collectionName: String?
    let artistName: String?
    let trackName: String?
    let artworkUrl100: String?
    let collectionViewUrl: String?
}

private struct CachedAnimatedEntry: Codable {
    let cacheVersion: Int?
    let squareURL: String?
    let tallURL: String?
    let staticHighResURL: String?
    let albumURL: String?
    let cachedAt: Date
}

private struct MatchedCandidate {
    let item: ITunesItem
    let score: Int
}

final class ArtworkService {
    private let currentCacheVersion = 5
    private let session: URLSession
    private var animatedMemoryCache: [String: CachedAnimatedEntry] = [:]
    private var albumTracklistCache: [String: [TrackInfo]] = [:]
    private let cacheDirectory: URL
    private var cachedAppleMusicToken: String?
    private var tokenFetchFailedAt: Date?

    private let browserUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 16
        self.session = URLSession(configuration: config)

        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.cacheDirectory = appSupport.appendingPathComponent("LyricWall/artwork_cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    func fetchImmediateStaticArtwork(for track: TrackInfo, rawData: Data?) async -> (image: NSImage?, palette: ArtworkPalette) {
        if let rawData, let image = NSImage(data: rawData) {
            return (image, ColorExtractor.extractPalette(from: image))
        }
        if let urlStr = track.artworkURL, let url = URL(string: urlStr) {
            if let image = await downloadImage(from: url) {
                return (image, ColorExtractor.extractPalette(from: image))
            }
        }
        return (nil, .default)
    }

    func fetchEnhancedArtwork(for track: TrackInfo, currentImage: NSImage?, forceRefresh: Bool = false) async -> ArtworkResult {
        let albumCacheKey = "\(track.cleanedArtist.lowercased())|\(track.cleanedAlbum.isEmpty ? track.cleanedTitle.lowercased() : track.cleanedAlbum.lowercased())"

        if !forceRefresh {
            if let cached = animatedMemoryCache[albumCacheKey] ?? loadCache(for: albumCacheKey) {
                animatedMemoryCache[albumCacheKey] = cached
                // Always prefer the playing player's real static cover (`currentImage`) when available
                // so underground/regional singles never get overwritten by a mismatched catalog image!
                var img = currentImage
                let staticURL: URL? = track.artworkURL.flatMap(URL.init(string:)) ?? cached.staticHighResURL.flatMap(URL.init(string:))
                if img == nil, let url = staticURL, let downloaded = await downloadImage(from: url) {
                    img = downloaded
                }
                let palette = img.map { ColorExtractor.extractPalette(from: $0) } ?? .default
                return ArtworkResult(
                    trackKey: track.uniqueKey,
                    staticImage: img,
                    staticURL: staticURL,
                    animatedSquareURL: cached.squareURL.flatMap(URL.init(string:)),
                    animatedTallURL: cached.tallURL.flatMap(URL.init(string:)),
                    palette: palette,
                    appleMusicAlbumURL: cached.albumURL.flatMap(URL.init(string:))
                )
            }
        }

        // 1. Search Apple Music's live AMP catalog FIRST (up-to-date for all new releases!),
        //    falling back to legacy iTunes Search API if needed.
        var candidates = await searchAMPCatalogCandidates(for: track)
        if candidates.isEmpty {
            candidates = await searchITunesCandidates(for: track)
        }
        let primaryCandidate = candidates.first
        let primaryItem = primaryCandidate?.item

        // Always trust the playing app's actual album cover (`currentImage`) as the ground truth!
        // Only download a catalog static cover when we don't already have one from Spotify/Apple Music,
        // OR when we have an exact artist + exact album match (score >= 130) to upgrade low-res art.
        var staticURL: URL? = track.artworkURL.flatMap(URL.init(string:))
        var bestImage = currentImage
        let isExactVerifiedMatch = (primaryCandidate?.score ?? 0) >= 130
        let needsStaticUpgrade = (bestImage == nil) || (isExactVerifiedMatch && (bestImage?.size.width ?? 0) < 500)

        if needsStaticUpgrade, let primaryItem, let artTemplate = primaryItem.artworkUrl100 {
            let hiRes = artTemplate
                .replacingOccurrences(of: "100x100bb", with: "1400x1400bb")
                .replacingOccurrences(of: "{w}x{h}bb", with: "1400x1400bb")
            if let hiResURL = URL(string: hiRes) ?? URL(string: artTemplate),
               let downloaded = await downloadImage(from: hiResURL) {
                staticURL = hiResURL
                bestImage = downloaded
            }
        } else if bestImage == nil, let fallbackURL = staticURL {
            bestImage = await downloadImage(from: fallbackURL)
        }

        // 2. Resolve animated artwork HLS (.m3u8) URLs across ALL matching editions
        //    (e.g., Explicit vs Clean vs Expanded/Deluxe like "xperiment" vs "xperiment - cartunez")
        var squareHLS: URL?
        var tallHLS: URL?
        let albumPageURL = primaryItem?.collectionViewUrl.flatMap(URL.init(string:))

        var idsToCheck: [(id: Int, storefront: String, pageURL: URL?)] = []
        var seenIDs = Set<Int>()

        for candidate in candidates.prefix(6) {
            if let cid = candidate.item.collectionId, seenIDs.insert(cid).inserted {
                let page = candidate.item.collectionViewUrl.flatMap(URL.init(string:))
                let sf = extractStorefront(from: page) ?? "us"
                idsToCheck.append((cid, sf, page))
            }
        }

        var discoveredOtherVersionIDs: [(id: Int, storefront: String, pageURL: URL?)] = []
        var idx = 0

        while idx < idsToCheck.count && idx < 10 && squareHLS == nil && tallHLS == nil {
            let target = idsToCheck[idx]
            idx += 1

            // Primary: Anonymous Apple Music Web Player JWT -> AMP API (?extend=editorialVideo&views=other-versions)
            if let apiResult = await fetchEditorialVideoViaAMPAPI(
                albumID: target.id,
                storefront: target.storefront,
                fallbackPageURL: target.pageURL
            ) {
                if apiResult.square != nil || apiResult.tall != nil {
                    squareHLS = apiResult.square
                    tallHLS = apiResult.tall
                    break
                }
                // Queue any alternate editions returned by Apple Music (Explicit, Clean, Deluxe, Expanded)
                for otherID in apiResult.otherVersionIDs where seenIDs.insert(otherID).inserted {
                    discoveredOtherVersionIDs.append((otherID, target.storefront, nil))
                }
                if idx == idsToCheck.count && !discoveredOtherVersionIDs.isEmpty {
                    idsToCheck.append(contentsOf: discoveredOtherVersionIDs.prefix(4))
                    discoveredOtherVersionIDs.removeAll()
                }
            }

            // Secondary: Parse music.apple.com album HTML directly
            if squareHLS == nil && tallHLS == nil, let pageURL = target.pageURL {
                let scraped = await scrapeAnimatedArtworkFromPage(url: pageURL)
                if scraped.square != nil || scraped.tall != nil {
                    squareHLS = scraped.square
                    tallHLS = scraped.tall
                    break
                }
            }
        }

        // Tertiary: Public community artwork API fallback across top verified Apple album IDs
        if squareHLS == nil && tallHLS == nil {
            for target in idsToCheck.prefix(3) {
                let fallback = await fetchFromCommunityAPI(albumID: target.id)
                if fallback.square != nil || fallback.tall != nil {
                    squareHLS = fallback.square
                    tallHLS = fallback.tall
                    break
                }
            }
        }

        logDiagnostic(
            "track='\(track.artist) - \(track.title)' album='\(track.album)' " +
            "candidates=\(idsToCheck.map { String($0.id) }.joined(separator: ",")) " +
            "square=\(squareHLS != nil ? "YES" : "NO") tall=\(tallHLS != nil ? "YES" : "NO")"
        )

        // Save cache (only cache staticHighResURL when strictly matched)
        let entry = CachedAnimatedEntry(
            cacheVersion: currentCacheVersion,
            squareURL: squareHLS?.absoluteString,
            tallURL: tallHLS?.absoluteString,
            staticHighResURL: primaryItem != nil ? staticURL?.absoluteString : nil,
            albumURL: albumPageURL?.absoluteString,
            cachedAt: Date()
        )
        animatedMemoryCache[albumCacheKey] = entry
        saveCache(entry, for: albumCacheKey)

        let palette = bestImage.map { ColorExtractor.extractPalette(from: $0) } ?? .default

        return ArtworkResult(
            trackKey: track.uniqueKey,
            staticImage: bestImage,
            staticURL: staticURL,
            animatedSquareURL: squareHLS,
            animatedTallURL: tallHLS,
            palette: palette,
            appleMusicAlbumURL: albumPageURL
        )
    }

    // MARK: - Live Apple Music AMP Catalog Search API

    private func searchAMPCatalogCandidates(for track: TrackInfo) async -> [MatchedCandidate] {
        guard let token = await fetchAnonymousAppleMusicToken(seedURL: nil) else {
            return []
        }

        let albumQuery = [track.cleanedArtist, track.cleanedAlbum].filter { !$0.isEmpty }.joined(separator: " ")
        let songQuery = [track.cleanedArtist, track.cleanedTitle].filter { !$0.isEmpty }.joined(separator: " ")

        async let albumResultsTask: (albums: [ITunesItem], songs: [ITunesItem]) = track.cleanedAlbum.isEmpty
            ? ([], [])
            : queryAMPSearch(term: albumQuery, types: "albums", token: token)
        async let songResultsTask = queryAMPSearch(term: songQuery, types: "albums,songs", token: token)

        let (albumResults, songResults) = await (albumResultsTask, songResultsTask)

        var collected: [Int: MatchedCandidate] = [:]

        func merge(_ items: [ITunesItem], entity: String) {
            for candidate in pickMatchingITunesItems(items: items, track: track, entity: entity) {
                guard let cid = candidate.item.collectionId else { continue }
                if let existing = collected[cid] {
                    if candidate.score > existing.score {
                        collected[cid] = candidate
                    }
                } else {
                    collected[cid] = candidate
                }
            }
        }

        merge(albumResults.albums, entity: "album")
        merge(songResults.albums, entity: "album")
        merge(songResults.songs, entity: "song")

        // Also match base album name without "- edition" suffix (e.g. "xperiment - cartunez" -> "xperiment")
        if !track.cleanedAlbum.isEmpty,
           let dashRange = track.cleanedAlbum.range(of: " - ") {
            let baseAlbum = String(track.cleanedAlbum[..<dashRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if baseAlbum.count >= 3 {
                let baseResults = await queryAMPSearch(term: "\(track.cleanedArtist) \(baseAlbum)", types: "albums", token: token)
                let baseTrack = TrackInfo(
                    title: track.title,
                    artist: track.artist,
                    album: baseAlbum,
                    duration: track.duration,
                    source: track.source,
                    artworkURL: track.artworkURL,
                    trackID: track.trackID
                )
                for candidate in pickMatchingITunesItems(items: baseResults.albums, track: baseTrack, entity: "album") {
                    guard let cid = candidate.item.collectionId else { continue }
                    // Keep base album slightly below exact edition score for static cover,
                    // while still checking it for animated editorialVideo!
                    let adjusted = MatchedCandidate(item: candidate.item, score: max(90, candidate.score - 10))
                    if collected[cid] == nil {
                        collected[cid] = adjusted
                    }
                }
            }
        }

        return collected.values.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            let lhsAlbum = (lhs.item.collectionName ?? "").lowercased()
            let rhsAlbum = (rhs.item.collectionName ?? "").lowercased()
            return !lhsAlbum.contains("single") && rhsAlbum.contains("single")
        }
    }

    private func queryAMPSearch(term: String, types: String, token: String) async -> (albums: [ITunesItem], songs: [ITunesItem]) {
        guard !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ([], []) }
        var components = URLComponents(string: "https://amp-api.music.apple.com/v1/catalog/us/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "types", value: types),
            URLQueryItem(name: "limit", value: "15")
        ]
        guard let url = components.url else { return ([], []) }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("https://music.apple.com", forHTTPHeaderField: "Origin")
        request.setValue("https://music.apple.com/", forHTTPHeaderField: "Referer")
        request.setValue(browserUserAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return ([], []) }
            if http.statusCode == 401 {
                cachedAppleMusicToken = nil
                return ([], [])
            }
            guard http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [String: Any] else {
                return ([], [])
            }

            var albums: [ITunesItem] = []
            if let albumsDict = results["albums"] as? [String: Any],
               let albumData = albumsDict["data"] as? [[String: Any]] {
                for entry in albumData {
                    guard let idStr = entry["id"] as? String,
                          let id = Int(idStr),
                          let attrs = entry["attributes"] as? [String: Any] else { continue }
                    let artworkDict = attrs["artwork"] as? [String: Any]
                    let artURL = (artworkDict?["url"] as? String)?
                        .replacingOccurrences(of: "{w}", with: "100")
                        .replacingOccurrences(of: "{h}", with: "100")
                    albums.append(ITunesItem(
                        collectionId: id,
                        collectionName: attrs["name"] as? String,
                        artistName: attrs["artistName"] as? String,
                        trackName: nil,
                        artworkUrl100: artURL,
                        collectionViewUrl: attrs["url"] as? String
                    ))
                }
            }

            var songs: [ITunesItem] = []
            if let songsDict = results["songs"] as? [String: Any],
               let songData = songsDict["data"] as? [[String: Any]] {
                for entry in songData {
                    guard let attrs = entry["attributes"] as? [String: Any] else { continue }
                    // Extract parent album ID from the song's Apple Music URL (`.../album/.../<albumID>?i=...`)
                    let songURL = attrs["url"] as? String
                    guard let albumID = extractAlbumID(fromAppleMusicURL: songURL) else { continue }
                    let artworkDict = attrs["artwork"] as? [String: Any]
                    let artURL = (artworkDict?["url"] as? String)?
                        .replacingOccurrences(of: "{w}", with: "100")
                        .replacingOccurrences(of: "{h}", with: "100")
                    songs.append(ITunesItem(
                        collectionId: albumID,
                        collectionName: attrs["albumName"] as? String,
                        artistName: attrs["artistName"] as? String,
                        trackName: attrs["name"] as? String,
                        artworkUrl100: artURL,
                        collectionViewUrl: songURL
                    ))
                }
            }

            return (albums, songs)
        } catch {
            return ([], [])
        }
    }

    private func extractAlbumID(fromAppleMusicURL urlString: String?) -> Int? {
        guard let urlString,
              let regex = try? NSRegularExpression(pattern: #"/album/(?:[^/]+/)?(\d+)"#) else {
            return nil
        }
        let range = NSRange(urlString.startIndex..., in: urlString)
        guard let match = regex.firstMatch(in: urlString, range: range),
              let idRange = Range(match.range(at: 1), in: urlString) else {
            return nil
        }
        return Int(urlString[idRange])
    }

    // MARK: - Legacy iTunes Search API (Fallback)

    private func searchITunesCandidates(for track: TrackInfo) async -> [MatchedCandidate] {
        var collected: [Int: MatchedCandidate] = [:]

        func merge(_ items: [ITunesItem], entity: String) {
            let matched = pickMatchingITunesItems(items: items, track: track, entity: entity)
            for candidate in matched {
                guard let cid = candidate.item.collectionId else { continue }
                if let existing = collected[cid] {
                    if candidate.score > existing.score {
                        collected[cid] = candidate
                    }
                } else {
                    collected[cid] = candidate
                }
            }
        }

        // 1. Search by artist + song title (catches exact album + singles + explicit/clean variants)
        let songQuery = [track.cleanedArtist, track.cleanedTitle].filter { !$0.isEmpty }.joined(separator: " ")
        async let songItemsTask = queryITunes(term: songQuery, entity: "song")

        // 2. Search by artist + album name in parallel (catches standard, deluxe, expanded editions)
        let albumQuery = [track.cleanedArtist, track.cleanedAlbum].filter { !$0.isEmpty }.joined(separator: " ")
        async let albumItemsTask = track.cleanedAlbum.isEmpty
            ? []
            : queryITunes(term: albumQuery, entity: "album")

        let (songItems, albumItems) = await (songItemsTask, albumItemsTask)
        merge(songItems, entity: "song")
        merge(albumItems, entity: "album")

        // Sort highest score first; for equal scores prefer albums over singles
        return collected.values.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            let lhsAlbum = (lhs.item.collectionName ?? "").lowercased()
            let rhsAlbum = (rhs.item.collectionName ?? "").lowercased()
            return lhsAlbum.contains("single") == false && rhsAlbum.contains("single") == true
        }
    }

    private func queryITunes(term: String, entity: String) async -> [ITunesItem] {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: "25"),
            URLQueryItem(name: "media", value: "music")
        ]
        guard let url = components.url else { return [] }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
            return decoded.results
        } catch {
            return []
        }
    }

    private func normalizeForMatch(_ value: String) -> String {
        let lower = value.lowercased()
            .folding(options: .diacriticInsensitive, locale: .current)
        let cleaned = lower.replacingOccurrences(of: "[^a-z0-9\\s]", with: " ", options: .regularExpression)
        return cleaned
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private func isStrongTextMatch(_ a: String, _ b: String) -> Bool {
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        if a.count >= 4 && b.contains(a) { return true }
        if b.count >= 4 && a.contains(b) { return true }

        // Token overlap check for slightly different edition subtitles
        let tokensA = Set(a.split(separator: " ").map(String.init))
        let tokensB = Set(b.split(separator: " ").map(String.init))
        guard !tokensA.isEmpty, !tokensB.isEmpty else { return false }
        let overlap = tokensA.intersection(tokensB).count
        let ratio = Double(overlap) / Double(min(tokensA.count, tokensB.count))
        return ratio >= 0.8 && overlap >= min(2, tokensA.count)
    }

    private func pickMatchingITunesItems(items: [ITunesItem], track: TrackInfo, entity: String) -> [MatchedCandidate] {
        let artistTarget = normalizeForMatch(track.cleanedArtist)
        let albumTarget = normalizeForMatch(track.cleanedAlbum)
        let titleTarget = normalizeForMatch(track.cleanedTitle)

        var matches: [MatchedCandidate] = []

        for item in items {
            guard item.collectionId != nil else { continue }

            let artist = normalizeForMatch(item.artistName ?? "")
            let album = normalizeForMatch(item.collectionName ?? "")
            let song = normalizeForMatch(item.trackName ?? "")

            // Must strictly match artist on whole-word boundaries (NEVER match "son" inside "osamason"!)
            let artistMatches: Bool = {
                guard !artistTarget.isEmpty, !artist.isEmpty else { return false }
                if artist == artistTarget { return true }
                // Allow multi-artist credits like "drake 21 savage" matching "drake" on whole words only
                let targetWords = Set(artistTarget.split(separator: " ").map(String.init))
                let itemWords = Set(artist.split(separator: " ").map(String.init))
                if targetWords.isSubset(of: itemWords) && artistTarget.count >= 3 { return true }
                if itemWords.isSubset(of: targetWords) && artist.count >= 4 { return true }
                return false
            }()
            guard artistMatches else { continue }

            let albumExact = !albumTarget.isEmpty && album == albumTarget
            let albumStrong = !albumTarget.isEmpty && isStrongTextMatch(albumTarget, album)
            let titleExact = !titleTarget.isEmpty && song == titleTarget
            let titleStrong = !titleTarget.isEmpty && isStrongTextMatch(titleTarget, song)

            if entity == "album" {
                // Album lookup MUST actually match the album name!
                guard albumExact || albumStrong else { continue }
            } else {
                // Song lookup MUST match the track title (or both exact album + close title)
                guard titleExact || titleStrong || albumExact else { continue }
            }

            var score = 0
            if artist == artistTarget { score += 50 } else { score += 25 }
            if albumExact { score += 80 } else if albumStrong { score += 45 }
            if titleExact { score += 70 } else if titleStrong { score += 35 }

            // Prefer exact/strong album match; never grab a random album cover for the wrong release
            if !albumTarget.isEmpty && !albumExact && !albumStrong {
                guard entity == "song" && (titleExact || titleStrong) && (album.isEmpty || album == titleTarget) else {
                    continue
                }
                score -= 25
            }

            if score >= 90 {
                matches.append(MatchedCandidate(item: item, score: score))
            }
        }

        return matches
    }

    // MARK: - Strategy A: Apple Music AMP API (Anonymous Web JWT)

    private func fetchEditorialVideoViaAMPAPI(
        albumID: Int,
        storefront: String,
        fallbackPageURL: URL?
    ) async -> (square: URL?, tall: URL?, otherVersionIDs: [Int])? {
        guard let token = await fetchAnonymousAppleMusicToken(seedURL: fallbackPageURL) else {
            logDiagnostic("AMP token unavailable for albumID=\(albumID)")
            return nil
        }
        guard let url = URL(string: "https://amp-api.music.apple.com/v1/catalog/\(storefront)/albums/\(albumID)?extend=editorialVideo&views=other-versions") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("https://music.apple.com", forHTTPHeaderField: "Origin")
        request.setValue("https://music.apple.com/", forHTTPHeaderField: "Referer")
        request.setValue(browserUserAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return nil }
            if http.statusCode == 401 {
                // Token rotated; clear cached JWT
                cachedAppleMusicToken = nil
                logDiagnostic("AMP API 401 for albumID=\(albumID) — cleared token")
                return nil
            }
            guard http.statusCode == 200 else {
                logDiagnostic("AMP API HTTP \(http.statusCode) for albumID=\(albumID)")
                return nil
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dataArray = json["data"] as? [[String: Any]],
                  let first = dataArray.first else {
                return (nil, nil, [])
            }

            // Collect alternate edition IDs (Explicit, Clean, Deluxe, Expanded) from views.other-versions
            var otherVersionIDs: [Int] = []
            if let views = first["views"] as? [String: Any],
               let otherVersions = views["other-versions"] as? [String: Any],
               let otherData = otherVersions["data"] as? [[String: Any]] {
                for entry in otherData {
                    if let idStr = entry["id"] as? String, let intID = Int(idStr), intID != albumID {
                        otherVersionIDs.append(intID)
                    }
                }
            }

            guard let attributes = first["attributes"] as? [String: Any],
                  let editorial = attributes["editorialVideo"] as? [String: Any] else {
                return (nil, nil, otherVersionIDs)
            }

            var squareURL = extractVideoURL(from: editorial, keys: [
                "motionDetailSquare",
                "motionSquareVideo1x1",
                "motionDetailSquareFallback",
                "motionSquare"
            ])
            var tallURL = extractVideoURL(from: editorial, keys: [
                "motionDetailTall",
                "motionTallVideo3x4",
                "motionDetailTallFallback",
                "motionTall"
            ])

            // Catch any newer/unlisted Apple editorialVideo keys containing an HLS video URL
            if squareURL == nil || tallURL == nil {
                for (key, value) in editorial {
                    guard let dict = value as? [String: Any],
                          let videoStr = dict["video"] as? String,
                          videoStr.contains(".m3u8"),
                          let candidate = URL(string: videoStr) else { continue }
                    let lowerKey = key.lowercased()
                    if lowerKey.contains("tall") || lowerKey.contains("3x4") || lowerKey.contains("vertical") {
                        if tallURL == nil { tallURL = candidate }
                    } else if squareURL == nil {
                        squareURL = candidate
                    }
                }
            }

            return (squareURL, tallURL, otherVersionIDs)
        } catch {
            return nil
        }
    }

    private func extractVideoURL(from editorial: [String: Any], keys: [String]) -> URL? {
        for key in keys {
            if let dict = editorial[key] as? [String: Any],
               let videoStr = dict["video"] as? String,
               let url = URL(string: videoStr) {
                return url
            }
        }
        return nil
    }

    private func fetchAnonymousAppleMusicToken(seedURL: URL?) async -> String? {
        if let cached = cachedAppleMusicToken {
            return cached
        }
        if let failed = tokenFetchFailedAt, Date().timeIntervalSince(failed) < 90 {
            return nil
        }

        var candidatePages: [URL] = []
        if let seedURL { candidatePages.append(seedURL) }
        if let newURL = URL(string: "https://music.apple.com/us/new") { candidatePages.append(newURL) }
        if let browseURL = URL(string: "https://music.apple.com/us/browse") { candidatePages.append(browseURL) }
        if let homeURL = URL(string: "https://music.apple.com/") { candidatePages.append(homeURL) }

        let scriptRegex = try? NSRegularExpression(
            pattern: #"src=["']((?:https://music\.apple\.com)?/assets/[A-Za-z0-9._~\-/]+\.js)["']"#
        )
        let jwtRegex = try? NSRegularExpression(
            pattern: #"eyJ[A-Za-z0-9_\-]{20,}\.eyJ[A-Za-z0-9_\-]{20,}\.[A-Za-z0-9_\-]{20,}"#
        )

        for pageURL in candidatePages {
            var req = URLRequest(url: pageURL)
            req.setValue(browserUserAgent, forHTTPHeaderField: "User-Agent")

            guard let (data, response) = try? await session.data(for: req),
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let html = String(data: data, encoding: .utf8) else {
                continue
            }

            // Check if token is already embedded in the HTML
            if let jwtRegex, let embedded = findAppleMusicJWT(in: html, using: jwtRegex) {
                cachedAppleMusicToken = embedded
                tokenFetchFailedAt = nil
                return embedded
            }

            // Otherwise inspect referenced JS bundles (prioritize index*.js and vendor*.js)
            guard let scriptRegex else { continue }
            let nsRange = NSRange(html.startIndex..., in: html)
            var scriptURLs: [URL] = []
            var seen = Set<String>()

            for match in scriptRegex.matches(in: html, range: nsRange) {
                guard let range = Range(match.range(at: 1), in: html) else { continue }
                var path = String(html[range])
                if path.hasPrefix("/") { path = "https://music.apple.com" + path }
                if seen.insert(path).inserted, let url = URL(string: path) {
                    scriptURLs.append(url)
                }
            }

            scriptURLs.sort { a, b in
                let la = a.lastPathComponent.lowercased()
                let lb = b.lastPathComponent.lowercased()
                let scoreA = (la.contains("index") ? 2 : 0) + (la.contains("vendor") ? 1 : 0)
                let scoreB = (lb.contains("index") ? 2 : 0) + (lb.contains("vendor") ? 1 : 0)
                return scoreA > scoreB
            }

            for jsURL in scriptURLs.prefix(6) {
                var jsReq = URLRequest(url: jsURL)
                jsReq.setValue(browserUserAgent, forHTTPHeaderField: "User-Agent")
                guard let (jsData, jsResp) = try? await session.data(for: jsReq),
                      let jsHTTP = jsResp as? HTTPURLResponse, jsHTTP.statusCode == 200,
                      let jsText = String(data: jsData, encoding: .utf8),
                      let jwtRegex,
                      let token = findAppleMusicJWT(in: jsText, using: jwtRegex) else {
                    continue
                }
                cachedAppleMusicToken = token
                tokenFetchFailedAt = nil
                return token
            }
        }

        tokenFetchFailedAt = Date()
        return nil
    }

    private func findAppleMusicJWT(in text: String, using regex: NSRegularExpression) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard let r = Range(match.range, in: text) else { continue }
            let token = String(text[r])
            // Validate it's an ES256 Apple Music developer JWT (not some unrelated token)
            let parts = token.split(separator: ".")
            guard parts.count == 3,
                  let headerData = decodeBase64URL(String(parts[0])),
                  let headerJSON = try? JSONSerialization.jsonObject(with: headerData) as? [String: Any],
                  (headerJSON["alg"] as? String) == "ES256" else {
                continue
            }
            if let payloadData = decodeBase64URL(String(parts[1])),
               let payloadJSON = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
               let exp = payloadJSON["exp"] as? Double,
               Date(timeIntervalSince1970: exp) < Date() {
                continue
            }
            return token
        }
        return nil
    }

    private func decodeBase64URL(_ input: String) -> Data? {
        var base64 = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }

    // MARK: - Strategy B: Direct Apple Music HTML Scrape

    private func scrapeAnimatedArtworkFromPage(url: URL) async -> (square: URL?, tall: URL?) {
        var req = URLRequest(url: url)
        req.setValue(browserUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let html = String(data: data, encoding: .utf8) else {
                return (nil, nil)
            }

            // Unescape JSON-encoded slashes if present
            let normalized = html
                .replacingOccurrences(of: "\\/", with: "/")
                .replacingOccurrences(of: "\\u002F", with: "/", options: .caseInsensitive)
            let regex = try NSRegularExpression(pattern: #"https://[a-z0-9\-]+\.itunes\.apple\.com/[^"'\s<>\\]+\.m3u8"#)
            let nsRange = NSRange(normalized.startIndex..., in: normalized)
            let matches = regex.matches(in: normalized, range: nsRange)

            var square: URL?
            var tall: URL?
            var first: URL?

            for match in matches {
                guard let range = Range(match.range, in: normalized) else { continue }
                let str = String(normalized[range])
                guard let found = URL(string: str) else { continue }
                if first == nil { first = found }
                let lower = str.lowercased()
                if lower.contains("1x1") || lower.contains("square") {
                    if square == nil { square = found }
                } else if lower.contains("3x4") || lower.contains("tall") {
                    if tall == nil { tall = found }
                }
            }

            return (square ?? first, tall)
        } catch {
            return (nil, nil)
        }
    }

    // MARK: - Strategy C: Community Fallback API

    private func fetchFromCommunityAPI(albumID: Int) async -> (square: URL?, tall: URL?) {
        var components = URLComponents(string: "https://artwork.boidu.dev/")!
        components.queryItems = [URLQueryItem(name: "id", value: String(albumID))]
        guard let url = components.url else { return (nil, nil) }

        var req = URLRequest(url: url)
        req.timeoutInterval = 5.0
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return (nil, nil)
            }
            let sq = (json["animated"] as? String).flatMap(URL.init(string:))
                ?? (json["videoUrl"] as? String).flatMap(URL.init(string:))
            let tl = (json["animatedVertical"] as? String).flatMap(URL.init(string:))
            return (sq, tl)
        } catch {
            return (nil, nil)
        }
    }

    // MARK: - Image Download & Cache

    private func downloadImage(from url: URL) async -> NSImage? {
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return NSImage(data: data)
        } catch {
            return nil
        }
    }

    private func extractStorefront(from url: URL?) -> String? {
        guard let url else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        if let first = parts.first, first.count == 2 {
            return first.lowercased()
        }
        return nil
    }

    private func cacheFileURL(for key: String) -> URL {
        let safe = key.data(using: .utf8)!.base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        return cacheDirectory.appendingPathComponent("\(String(safe.prefix(120))).json")
    }

    private func loadCache(for key: String) -> CachedAnimatedEntry? {
        let url = cacheFileURL(for: key)
        guard let data = try? Data(contentsOf: url),
              let entry = try? JSONDecoder().decode(CachedAnimatedEntry.self, from: data),
              entry.cacheVersion == currentCacheVersion else {
            return nil
        }
        let hasAnimated = entry.squareURL != nil || entry.tallURL != nil
        let maxAge: TimeInterval = hasAnimated ? 7 * 86400 : 3600
        guard Date().timeIntervalSince(entry.cachedAt) < maxAge else { return nil }
        return entry
    }

    private func logDiagnostic(_ message: String) {
        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(message)\n"
        let logURL = cacheDirectory.deletingLastPathComponent().appendingPathComponent("artwork.log")
        if let data = line.data(using: .utf8) {
            if let handle = try? FileHandle(forWritingTo: logURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: logURL)
            }
        }
    }

    /// Looks up the current album's tracklist via iTunes so Spotify (and Apple Music) can prefetch the next 1-2 songs' lyrics!
    func fetchUpcomingAlbumTracks(after track: TrackInfo, limit: Int = 2) async -> [TrackInfo] {
        let albumName = track.cleanedAlbum.trimmingCharacters(in: .whitespacesAndNewlines)
        let artistName = track.cleanedArtist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !albumName.isEmpty, !artistName.isEmpty else { return [] }

        let key = "\(artistName.lowercased())|\(albumName.lowercased())"
        let tracklist: [TrackInfo]
        if let cached = albumTracklistCache[key] {
            tracklist = cached
        } else {
            let fetched = await loadAlbumTracklistFromITunes(artist: artistName, album: albumName, source: track.source)
            albumTracklistCache[key] = fetched
            tracklist = fetched
        }

        guard !tracklist.isEmpty else { return [] }
        let targetTitle = track.cleanedTitle.lowercased()
        guard let idx = tracklist.firstIndex(where: {
            let candidate = $0.cleanedTitle.lowercased()
            return candidate == targetTitle || candidate.contains(targetTitle) || targetTitle.contains(candidate)
        }) else {
            return []
        }

        let start = idx + 1
        guard start < tracklist.count else { return [] }
        let end = min(tracklist.count, start + max(1, limit))
        return Array(tracklist[start..<end])
    }

    private struct ITunesLookupTrack: Decodable {
        let wrapperType: String?
        let kind: String?
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackTimeMillis: Double?
        let trackNumber: Int?
        let discNumber: Int?
    }

    private struct ITunesLookupResponse: Decodable {
        let results: [ITunesLookupTrack]
    }

    private func loadAlbumTracklistFromITunes(artist: String, album: String, source: MusicSource) async -> [TrackInfo] {
        guard var comps = URLComponents(string: "https://itunes.apple.com/search") else { return [] }
        comps.queryItems = [
            URLQueryItem(name: "term", value: "\(artist) \(album)"),
            URLQueryItem(name: "entity", value: "album"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let searchURL = comps.url else { return [] }

        do {
            let (data, resp) = try await session.data(from: searchURL)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
            let artistLow = artist.lowercased()
            let albumLow = album.lowercased()
            guard let match = decoded.results.first(where: { item in
                let a = (item.artistName ?? "").lowercased()
                let c = (item.collectionName ?? "").lowercased()
                return (a.contains(artistLow) || artistLow.contains(a)) && (c.contains(albumLow) || albumLow.contains(c))
            }) ?? decoded.results.first, let collectionID = match.collectionId else {
                return []
            }

            guard let lookupURL = URL(string: "https://itunes.apple.com/lookup?id=\(collectionID)&entity=song") else { return [] }
            let (lData, lResp) = try await session.data(from: lookupURL)
            guard let lHttp = lResp as? HTTPURLResponse, lHttp.statusCode == 200 else { return [] }
            let lookup = try JSONDecoder().decode(ITunesLookupResponse.self, from: lData)

            let songs = lookup.results
                .filter { $0.wrapperType == "track" && ($0.kind == "song" || $0.kind == nil) }
                .sorted {
                    let d1 = $0.discNumber ?? 1, d2 = $1.discNumber ?? 1
                    if d1 != d2 { return d1 < d2 }
                    return ($0.trackNumber ?? 0) < ($1.trackNumber ?? 0)
                }

            return songs.compactMap { item in
                guard let name = item.trackName, !name.isEmpty else { return nil }
                return TrackInfo(
                    title: name,
                    artist: item.artistName ?? artist,
                    album: item.collectionName ?? album,
                    duration: (item.trackTimeMillis ?? 0) / 1000.0,
                    source: source,
                    artworkURL: nil,
                    trackID: nil
                )
            }
        } catch {
            return []
        }
    }

    private func saveCache(_ entry: CachedAnimatedEntry, for key: String) {
        if let data = try? JSONEncoder().encode(entry) {
            try? data.write(to: cacheFileURL(for: key), options: .atomic)
        }
    }
}
