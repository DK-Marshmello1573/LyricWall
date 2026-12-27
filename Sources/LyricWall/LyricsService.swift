import Foundation

private struct LRCLibRecord: Codable {
    let id: Int?
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
    let hasWordSync: Bool?
    let lyricsfile: String?
}

final class LyricsService {
    private let session: URLSession
    private let cacheLock = NSLock()
    private var memoryCache: [String: LyricsDocument] = [:]
    private var inFlightTasks: [String: Task<LyricsDocument, Never>] = [:]
    private let cacheDirectory: URL
    private let userAgent = "LyricWall/1.0 (macOS live lyrics wallpaper)"
    private let cacheVersionPrefix = "v3_"

    private static let censoredTokenRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(?:[a-z]+\*{2,}[a-z]*|[a-z]*\*{2,}[a-z]+|f-{2,}k|s-{2,}t|b-{2,}h|n-{2,}[as]|a-{2,})\b|\[(?:bleep|censored|clean|edited)\]"#
    )

    private static let explicitWordRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(?:fuck\w*|shit\w*|bitch\w*|nigg\w*|asshole\w*|motherfuck\w*|puss(?:y|ies)|cock\w*|dick\w*|cunt\w*|hoe?s|slut\w*|whore\w*|damn\w*)\b"#
    )

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        config.httpAdditionalHeaders = [
            "User-Agent": userAgent,
            "Accept": "application/json"
        ]
        self.session = URLSession(configuration: config)

        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.cacheDirectory = appSupport.appendingPathComponent("LyricWall/lyrics_cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    private func normalizedAliasKey(for track: TrackInfo) -> String {
        let a = track.cleanedArtist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let t = track.cleanedTitle.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return "norm|\(a)|\(t)"
    }

    func isCached(for track: TrackInfo) -> Bool {
        let alias = normalizedAliasKey(for: track)
        let inMem = cacheLock.withLock {
            memoryCache[track.uniqueKey] != nil || memoryCache[alias] != nil
        }
        if inMem { return true }
        return FileManager.default.fileExists(atPath: cacheFileURL(for: track.uniqueKey).path) ||
               FileManager.default.fileExists(atPath: cacheFileURL(for: alias).path)
    }

    func prefetchLyrics(for tracks: [TrackInfo]) async {
        for track in tracks {
            if Task.isCancelled { return }
            guard !track.title.isEmpty, !track.artist.isEmpty else { continue }
            if isCached(for: track) { continue }
            _ = await fetchLyrics(for: track, forceRefresh: false)
            // Be polite to LRCLIB between background prefetches
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
    }

    func fetchLyrics(for track: TrackInfo, forceRefresh: Bool = false) async -> LyricsDocument {
        let alias = normalizedAliasKey(for: track)

        if !forceRefresh {
            let memHit = cacheLock.withLock {
                memoryCache[track.uniqueKey] ?? memoryCache[alias]
            }
            if let memHit {
                return reboundDocument(memHit, toKey: track.uniqueKey)
            }
            if let disk = loadFromDisk(trackKey: track.uniqueKey) ?? loadFromDisk(trackKey: alias) {
                let bound = reboundDocument(disk, toKey: track.uniqueKey)
                cacheLock.withLock {
                    memoryCache[track.uniqueKey] = bound
                    memoryCache[alias] = bound
                }
                return bound
            }

            // Coalesce with an in-flight prefetch or fetch for the exact same song!
            let existingTask = cacheLock.withLock { inFlightTasks[alias] }
            if let existingTask {
                let result = await existingTask.value
                return reboundDocument(result, toKey: track.uniqueKey)
            }
        }

        let workTask = Task<LyricsDocument, Never> { [weak self] in
            guard let self else { return LyricsDocument.empty(for: track.uniqueKey, mode: .notFound) }
            return await self.performNetworkFetch(for: track, aliasKey: alias)
        }

        cacheLock.withLock {
            inFlightTasks[alias] = workTask
        }

        let doc = await workTask.value

        cacheLock.withLock {
            if inFlightTasks[alias] == workTask {
                inFlightTasks.removeValue(forKey: alias)
            }
        }

        return reboundDocument(doc, toKey: track.uniqueKey)
    }

    private func reboundDocument(_ doc: LyricsDocument, toKey key: String) -> LyricsDocument {
        if doc.trackKey == key { return doc }
        return LyricsDocument(
            trackKey: key,
            syncMode: doc.syncMode,
            lines: doc.lines,
            instrumental: doc.instrumental,
            matchedTitle: doc.matchedTitle,
            matchedArtist: doc.matchedArtist,
            sourceID: doc.sourceID
        )
    }

    private func performNetworkFetch(for track: TrackInfo, aliasKey: String) async -> LyricsDocument {
        // 1. Run exact /api/get and /api/search in parallel so we always see BOTH
        //    word-synced and uncensored explicit versions with zero extra latency.
        async let exactTask = fetchExact(
            title: track.title,
            artist: track.artist,
            album: track.album,
            duration: track.duration
        )
        async let searchTask = fetchSearch(
            title: track.cleanedTitle,
            artist: track.cleanedArtist
        )

        let (exactRecord, searchCandidates) = await (exactTask, searchTask)

        var allCandidates: [LRCLibRecord] = []
        if let exactRecord {
            allCandidates.append(exactRecord)
        }
        allCandidates.append(contentsOf: searchCandidates)

        var bestRecord = pickBestRecord(from: allCandidates, target: track)

        // 2. If we don't have a word-synced match yet, also check /api/search?q=...
        //    so word-synced entries with slightly different artist/title formatting aren't missed.
        if bestRecord == nil || !recordHasWordSync(bestRecord!) {
            let broad = await fetchSearchQuery("\(track.cleanedArtist) \(track.cleanedTitle)")
            if !broad.isEmpty {
                allCandidates.append(contentsOf: broad)
                bestRecord = pickBestRecord(from: allCandidates, target: track)
            }
        }

        // 3. Fallback /api/get with cleaned title/artist and no album
        if bestRecord == nil || (!recordHasWordSync(bestRecord!) && bestRecord?.syncedLyrics == nil) {
            if let fallback = await fetchExact(
                title: track.cleanedTitle,
                artist: track.cleanedArtist,
                album: nil,
                duration: track.duration
            ) {
                allCandidates.append(fallback)
                bestRecord = pickBestRecord(from: allCandidates, target: track)
            }
        }

        guard var finalRecord = bestRecord else {
            logDiagnostic("track='\(track.artist) - \(track.title)' candidates=\(allCandidates.count) result=notFound")
            return LyricsDocument.empty(for: track.uniqueKey, mode: .notFound)
        }

        // 4. If a search result indicates word sync (or has an ID) but omitted `lyricsfile`,
        //    fetch the full record directly from /api/get/{id}.
        if let recID = finalRecord.id,
           (finalRecord.lyricsfile == nil || finalRecord.lyricsfile?.isEmpty == true) {
            if let full = await fetchByID(recID) {
                finalRecord = full
            }
        }

        let doc = buildDocument(from: finalRecord, for: track)
        let wordSyncCount = allCandidates.filter { recordHasWordSync($0) }.count
        let snippet = (finalRecord.lyricsfile ?? "").prefix(180).replacingOccurrences(of: "\n", with: "\\n")
        logDiagnostic(
            "track='\(track.artist) - \(track.title)' candidates=\(allCandidates.count) " +
            "wordSyncCandidates=\(wordSyncCount) pickedID=\(finalRecord.id ?? -1) " +
            "apiHasWordSync=\(finalRecord.hasWordSync == true) mode=\(doc.syncMode.rawValue) " +
            "lines=\(doc.lines.count) lfLen=\(finalRecord.lyricsfile?.count ?? 0)" +
            (finalRecord.hasWordSync == true && doc.syncMode != .wordSynced ? " lfHead='\(snippet)'" : "")
        )
        cache(doc, aliasKey: aliasKey, rawRecord: finalRecord)
        return doc
    }

    // MARK: - LRCLIB API Calls

    private func fetchExact(title: String, artist: String, album: String?, duration: TimeInterval) async -> LRCLibRecord? {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if let album, !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if duration > 0 {
            items.append(URLQueryItem(name: "duration", value: String(Int(round(duration)))))
        }
        components.queryItems = items
        guard let url = components.url else { return nil }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(LRCLibRecord.self, from: data)
        } catch {
            return nil
        }
    }

    private func fetchSearch(title: String, artist: String) async -> [LRCLibRecord] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        guard let url = components.url else { return [] }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            return try JSONDecoder().decode([LRCLibRecord].self, from: data)
        } catch {
            return []
        }
    }

    private func fetchSearchQuery(_ q: String) async -> [LRCLibRecord] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [URLQueryItem(name: "q", value: q)]
        guard let url = components.url else { return [] }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
            return try JSONDecoder().decode([LRCLibRecord].self, from: data)
        } catch {
            return []
        }
    }

    private func fetchByID(_ id: Int) async -> LRCLibRecord? {
        guard let url = URL(string: "https://lrclib.net/api/get/\(id)") else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(LRCLibRecord.self, from: data)
        } catch {
            return nil
        }
    }

    private func recordHasWordSync(_ record: LRCLibRecord) -> Bool {
        if record.hasWordSync == true { return true }
        if let lf = record.lyricsfile, lf.contains("words:") { return true }
        if let synced = record.syncedLyrics, synced.contains("<") && synced.contains(">") { return true }
        return false
    }

    private func normalizeText(_ value: String) -> String {
        let folded = value
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: .current)
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
        let stripped = folded.replacingOccurrences(of: "[^a-z0-9\\s]", with: " ", options: .regularExpression)
        return stripped
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private func logDiagnostic(_ message: String) {
        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(message)\n"
        let logURL = cacheDirectory.deletingLastPathComponent().appendingPathComponent("lyrics.log")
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

    // MARK: - Candidate Ranking

    private func pickBestRecord(from candidates: [LRCLibRecord], target: TrackInfo) -> LRCLibRecord? {
        guard !candidates.isEmpty else { return nil }

        // Deduplicate by LRCLIB record id (preserving order)
        var unique: [LRCLibRecord] = []
        var seenIDs = Set<Int>()
        for c in candidates {
            if let id = c.id {
                if seenIDs.insert(id).inserted {
                    unique.append(c)
                }
            } else {
                unique.append(c)
            }
        }

        let targetWantsClean = isMarkedClean(title: target.title, album: target.album)

        // Check whether ANY strong matching candidate for this song contains uncensored explicit lyrics.
        // This lets us detect silent-omitted clean edits (clean versions without `****` that simply drop words).
        var maxExplicitCountAmongMatches = 0
        for candidate in unique {
            guard isBasicTrackMatch(record: candidate, target: target) else { continue }
            let count = explicitWordCount(in: candidate)
            if count > maxExplicitCountAmongMatches {
                maxExplicitCountAmongMatches = count
            }
        }
        let songHasExplicitVariant = maxExplicitCountAmongMatches >= 2

        var best: LRCLibRecord?
        var bestScore = Int.min

        for candidate in unique {
            let candidateScore = score(
                record: candidate,
                target: target,
                targetWantsClean: targetWantsClean,
                songHasExplicitVariant: songHasExplicitVariant
            )
            if candidateScore > bestScore && candidateScore > 0 {
                best = candidate
                bestScore = candidateScore
            }
        }
        return best
    }

    private func isBasicTrackMatch(record: LRCLibRecord, target: TrackInfo) -> Bool {
        let titleA = normalizeText(target.cleanedTitle)
        let titleB = normalizeText(record.trackName ?? "")
        let artistA = normalizeText(target.cleanedArtist)
        let artistB = normalizeText(record.artistName ?? "")

        let titleOK = !titleA.isEmpty && (titleB == titleA || titleB.contains(titleA) || titleA.contains(titleB))
        let artistOK = !artistA.isEmpty && (artistB == artistA || artistB.contains(artistA) || artistA.contains(artistB))
        guard titleOK && artistOK else { return false }

        if target.duration > 0, let recDur = record.duration, recDur > 0 {
            if abs(recDur - target.duration) > 12.0 { return false }
        }
        return true
    }

    private func score(
        record: LRCLibRecord,
        target: TrackInfo,
        targetWantsClean: Bool,
        songHasExplicitVariant: Bool
    ) -> Int {
        var s = 0

        let titleA = normalizeText(target.cleanedTitle)
        let titleB = normalizeText(record.trackName ?? "")
        let artistA = normalizeText(target.cleanedArtist)
        let artistB = normalizeText(record.artistName ?? "")
        let albumA = normalizeText(target.cleanedAlbum)
        let albumB = normalizeText(record.albumName ?? "")

        if titleB == titleA { s += 50 }
        else if titleB.contains(titleA) || titleA.contains(titleB) { s += 25 }
        else { return -100 }

        if artistB == artistA { s += 40 }
        else if artistB.contains(artistA) || artistA.contains(artistB) { s += 20 }
        else { return -100 }

        if !albumA.isEmpty && !albumB.isEmpty {
            if albumB == albumA { s += 30 }
            else if albumB.contains(albumA) || albumA.contains(albumB) { s += 15 }
        }

        if target.duration > 0, let recDur = record.duration, recDur > 0 {
            let diff = abs(recDur - target.duration)
            if diff <= 1.5 { s += 45 }
            else if diff <= 3.5 { s += 30 }
            else if diff <= 7.0 { s += 5 }
            else if diff > 15.0 { s -= 80 }
        }

        // Strongly prioritize word-synced lyrics!
        if record.hasWordSync == true {
            s += 120
        } else if let lf = record.lyricsfile, lf.contains("words:") {
            s += 110
        } else if let synced = record.syncedLyrics, synced.contains("<") && synced.contains(">") {
            s += 105
        } else if let synced = record.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            s += 55
        } else if record.instrumental == true {
            s += 30
        } else if let plain = record.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            s += 15
        } else {
            return -50
        }

        // Explicit vs Clean preference
        let recMarkedClean = isMarkedClean(title: record.trackName ?? "", album: record.albumName ?? "")
        let recMarkedExplicit = isMarkedExplicit(title: record.trackName ?? "", album: record.albumName ?? "")
        let censoredHits = censoredTokenCount(in: record)
        let explicitHits = explicitWordCount(in: record)

        if targetWantsClean {
            if recMarkedClean || censoredHits > 0 { s += 80 }
            if recMarkedExplicit || explicitHits >= 2 { s -= 80 }
        } else {
            if recMarkedClean { s -= 120 }
            if recMarkedExplicit { s += 25 }
            if censoredHits > 0 {
                // Strongly avoid asterisk/bleep-censored versions when an explicit version exists
                s -= min(130, 85 + censoredHits * 10)
            }
            if songHasExplicitVariant {
                if explicitHits >= 2 && censoredHits == 0 {
                    s += 50
                } else if explicitHits == 0 {
                    // Likely a silent-blank clean edit that dropped all profanity
                    s -= 90
                }
            }
        }

        return s
    }

    private func rawLyricsText(of record: LRCLibRecord) -> String {
        if let plain = record.plainLyrics, !plain.isEmpty {
            return plain
        }
        if let synced = record.syncedLyrics, !synced.isEmpty {
            return synced
        }
        return record.lyricsfile ?? ""
    }

    private func censoredTokenCount(in record: LRCLibRecord) -> Int {
        let text = rawLyricsText(of: record)
        guard !text.isEmpty else { return 0 }
        let range = NSRange(text.startIndex..., in: text)
        return Self.censoredTokenRegex.numberOfMatches(in: text, range: range)
    }

    private func explicitWordCount(in record: LRCLibRecord) -> Int {
        let text = rawLyricsText(of: record)
        guard !text.isEmpty else { return 0 }
        let range = NSRange(text.startIndex..., in: text)
        return Self.explicitWordRegex.numberOfMatches(in: text, range: range)
    }

    private func isMarkedClean(title: String, album: String) -> Bool {
        let combined = "\(title) \(album)".lowercased()
        let markers = [
            "(clean", "[clean", "clean version", "clean edit",
            "(edited", "[edited", "radio edit", "(censored", "[censored", "kidz bop"
        ]
        return markers.contains { combined.contains($0) }
    }

    private func isMarkedExplicit(title: String, album: String) -> Bool {
        let combined = "\(title) \(album)".lowercased()
        return combined.contains("(explicit") || combined.contains("[explicit") || combined.contains("explicit version")
    }

    // MARK: - Document Builder

    private func buildDocument(from record: LRCLibRecord, for track: TrackInfo) -> LyricsDocument {
        if record.instrumental == true {
            return LyricsDocument.empty(for: track.uniqueKey, mode: .instrumental)
        }

        // 1. Prefer LRCLIB YAML lyricsfile if word-synced
        if let lyricsfile = record.lyricsfile, !lyricsfile.isEmpty {
            if let parsed = LyricsParser.parseLyricsfileYAML(lyricsfile, fallbackDuration: track.duration) {
                if parsed.hasWordSync || record.hasWordSync == true {
                    return LyricsDocument(
                        trackKey: track.uniqueKey,
                        syncMode: .wordSynced,
                        lines: parsed.lines,
                        instrumental: false,
                        matchedTitle: record.trackName,
                        matchedArtist: record.artistName,
                        sourceID: record.id
                    )
                }
                // Keep YAML line-synced if no syncedLyrics
                if record.syncedLyrics == nil || record.syncedLyrics?.isEmpty == true {
                    return LyricsDocument(
                        trackKey: track.uniqueKey,
                        syncMode: .lineSynced,
                        lines: parsed.lines,
                        instrumental: false,
                        matchedTitle: record.trackName,
                        matchedArtist: record.artistName,
                        sourceID: record.id
                    )
                }
            }
        }

        // 2. Parse syncedLyrics (handles both enhanced <mm:ss.xx> word-sync and standard line-sync)
        if let synced = record.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = LyricsParser.parseLRC(synced, fallbackDuration: track.duration)
            if !parsed.lines.isEmpty {
                return LyricsDocument(
                    trackKey: track.uniqueKey,
                    syncMode: parsed.hasWordSync ? .wordSynced : .lineSynced,
                    lines: parsed.lines,
                    instrumental: false,
                    matchedTitle: record.trackName,
                    matchedArtist: record.artistName,
                    sourceID: record.id
                )
            }
        }

        // 3. Fallback to plain lyrics
        if let plain = record.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = LyricsParser.parsePlainLyrics(plain, duration: track.duration)
            if !lines.isEmpty {
                return LyricsDocument(
                    trackKey: track.uniqueKey,
                    syncMode: .plain,
                    lines: lines,
                    instrumental: false,
                    matchedTitle: record.trackName,
                    matchedArtist: record.artistName,
                    sourceID: record.id
                )
            }
        }

        return LyricsDocument.empty(for: track.uniqueKey, mode: .notFound)
    }

    // MARK: - Cache

    private func cacheFileURL(for trackKey: String) -> URL {
        let safe = trackKey.data(using: .utf8)!.base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        let trimmed = String(safe.prefix(115))
        return cacheDirectory.appendingPathComponent("\(cacheVersionPrefix)\(trimmed).json")
    }

    private func cache(_ doc: LyricsDocument, aliasKey: String, rawRecord: LRCLibRecord) {
        cacheLock.withLock {
            memoryCache[doc.trackKey] = doc
            memoryCache[aliasKey] = doc
        }
        // Don't persist empty misses forever
        guard doc.syncMode != .notFound else { return }
        if let data = try? JSONEncoder().encode(rawRecord) {
            try? data.write(to: cacheFileURL(for: doc.trackKey), options: .atomic)
            try? data.write(to: cacheFileURL(for: aliasKey), options: .atomic)
        }
    }

    private func loadFromDisk(trackKey: String) -> LyricsDocument? {
        let url = cacheFileURL(for: trackKey)
        guard let data = try? Data(contentsOf: url),
              let record = try? JSONDecoder().decode(LRCLibRecord.self, from: data) else {
            return nil
        }
        let dummyTrack = TrackInfo(title: "", artist: "", album: "", duration: record.duration ?? 0, source: .appleMusic, artworkURL: nil, trackID: nil)
        let doc = buildDocument(from: record, for: dummyTrack)
        return LyricsDocument(
            trackKey: trackKey,
            syncMode: doc.syncMode,
            lines: doc.lines,
            instrumental: doc.instrumental,
            matchedTitle: doc.matchedTitle,
            matchedArtist: doc.matchedArtist,
            sourceID: doc.sourceID
        )
    }
}
