import AppKit
import Combine
import Foundation
import QuartzCore

@MainActor
final class AppState: ObservableObject {
    @Published var currentTrack: TrackInfo?
    @Published var isPlaying: Bool = false
    @Published var anchorPosition: TimeInterval = 0
    @Published var anchorTime: CFTimeInterval = CACurrentMediaTime()

    @Published var artworkImage: NSImage?
    @Published var palette: ArtworkPalette = .default
    @Published var animatedSquareURL: URL?
    @Published var animatedTallURL: URL?
    @Published var appleMusicAlbumURL: URL?
    @Published var isFetchingArtwork: Bool = false

    @Published var lyrics: LyricsDocument = .empty(for: "none", mode: .notFound)
    @Published var isFetchingLyrics: Bool = false

    @Published var isPreviewOpen: Bool = false
    @Published var permissionWarningSource: MusicSource?

    private let lyricsService = LyricsService()
    private let artworkService = ArtworkService()
    private let playbackMonitor: PlaybackMonitor
    private var fetchTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private var lastTrackKey: String?

    init(playbackMonitor: PlaybackMonitor) {
        self.playbackMonitor = playbackMonitor
    }

    func animatedArtworkURL(preferTall: Bool) -> URL? {
        if preferTall {
            return animatedTallURL ?? animatedSquareURL
        }
        return animatedSquareURL ?? animatedTallURL
    }

    var hasAnimatedArtwork: Bool {
        animatedSquareURL != nil || animatedTallURL != nil
    }

    func handleTrackChange(_ track: TrackInfo?, appleMusicArtworkData: Data?, forceRefresh: Bool = false) {
        guard let track else {
            fetchTask?.cancel()
            prefetchTask?.cancel()
            lastTrackKey = nil
            currentTrack = nil
            isPlaying = false
            anchorPosition = 0
            anchorTime = CACurrentMediaTime()
            artworkImage = nil
            animatedSquareURL = nil
            animatedTallURL = nil
            appleMusicAlbumURL = nil
            palette = .default
            lyrics = .empty(for: "none", mode: .notFound)
            isFetchingArtwork = false
            isFetchingLyrics = false
            return
        }

        let previousTrack = currentTrack
        let isNewTrack = (lastTrackKey != track.uniqueKey) || forceRefresh
        let isSameAlbum = !forceRefresh && tracksShareSameAlbum(previousTrack, track)

        lastTrackKey = track.uniqueKey
        currentTrack = track
        permissionWarningSource = nil

        guard isNewTrack else { return }

        fetchTask?.cancel()
        prefetchTask?.cancel()
        isFetchingLyrics = true
        lyrics = .empty(for: track.uniqueKey, mode: .loading)

        if !isSameAlbum {
            isFetchingArtwork = true
        } else {
            isFetchingArtwork = false
        }

        let capturedKey = track.uniqueKey
        let capturedRawData = appleMusicArtworkData
        let shouldReuseArtwork = isSameAlbum && (artworkImage != nil || hasAnimatedArtwork)

        fetchTask = Task { [weak self] in
            guard let self else { return }

            async let fetchedLyrics = self.lyricsService.fetchLyrics(for: track, forceRefresh: forceRefresh)

            if !shouldReuseArtwork {
                // 1. Immediate static cover + color extraction
                async let immediateArt = self.artworkService.fetchImmediateStaticArtwork(for: track, rawData: capturedRawData)

                let (img, pal) = await immediateArt
                if !Task.isCancelled && self.currentTrack?.uniqueKey == capturedKey {
                    if let img {
                        self.artworkImage = img
                        self.palette = pal
                    }
                }

                // 2. Enhanced high-res cover + Apple Music animated artwork (.m3u8)
                let enhanced = await self.artworkService.fetchEnhancedArtwork(
                    for: track,
                    currentImage: img,
                    forceRefresh: forceRefresh
                )
                if !Task.isCancelled && self.currentTrack?.uniqueKey == capturedKey {
                    if let upgraded = enhanced.staticImage {
                        self.artworkImage = upgraded
                        self.palette = enhanced.palette
                    }
                    // Only swap video URLs when they actually differ so sibling editions
                    // sharing the same animated cover keep looping uninterrupted.
                    if self.animatedSquareURL != enhanced.animatedSquareURL {
                        self.animatedSquareURL = enhanced.animatedSquareURL
                    }
                    if self.animatedTallURL != enhanced.animatedTallURL {
                        self.animatedTallURL = enhanced.animatedTallURL
                    }
                    self.appleMusicAlbumURL = enhanced.appleMusicAlbumURL
                    self.isFetchingArtwork = false
                }
            }

            // 3. Apply LRCLIB lyrics (word-synced preferred!)
            let doc = await fetchedLyrics
            if !Task.isCancelled && self.currentTrack?.uniqueKey == capturedKey {
                self.lyrics = doc
                self.isFetchingLyrics = false
                self.scheduleLyricsPrefetch(after: track)
            }
        }
    }

    private func scheduleLyricsPrefetch(after track: TrackInfo) {
        prefetchTask?.cancel()
        let capturedKey = track.uniqueKey
        let monitor = self.playbackMonitor
        let artService = self.artworkService
        let lyrService = self.lyricsService
        prefetchTask = Task.detached(priority: .utility) { [weak self] in
            // Wait briefly so rapid track-skipping doesn't fire unnecessary prefetches
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }

            var upcoming: [TrackInfo] = []
            if track.source == .appleMusic {
                upcoming = await monitor.fetchUpcomingAppleMusicTracks(limit: 2)
            }
            if upcoming.isEmpty {
                upcoming = await artService.fetchUpcomingAlbumTracks(after: track, limit: 2)
            }
            guard !Task.isCancelled, !upcoming.isEmpty else { return }

            let stillSameTrack = await MainActor.run { [weak self] in
                self?.currentTrack?.uniqueKey == capturedKey
            }
            guard stillSameTrack else { return }

            await lyrService.prefetchLyrics(for: upcoming)
        }
    }

    private func tracksShareSameAlbum(_ lhs: TrackInfo?, _ rhs: TrackInfo) -> Bool {
        guard let lhs else { return false }
        let aArtist = lhs.cleanedArtist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let bArtist = rhs.cleanedArtist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let aAlbum = lhs.cleanedAlbum.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let bAlbum = rhs.cleanedAlbum.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !aArtist.isEmpty, aArtist == bArtist, !aAlbum.isEmpty, aAlbum == bAlbum else {
            return false
        }
        return true
    }

    var albumVisualKey: String {
        guard let track = currentTrack else { return "none" }
        let artist = track.cleanedArtist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let album = track.cleanedAlbum.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if !artist.isEmpty && !album.isEmpty {
            return "\(artist)|\(album)"
        }
        return track.uniqueKey
    }

    func handlePlaybackState(isPlaying: Bool, position: TimeInterval, capturedAt: CFTimeInterval) {
        self.isPlaying = isPlaying
        self.anchorPosition = position
        self.anchorTime = capturedAt
    }

    func refreshCurrentTrack() {
        guard let track = currentTrack else {
            playbackMonitor.triggerImmediatePoll(preferred: nil)
            return
        }
        handleTrackChange(track, appleMusicArtworkData: nil, forceRefresh: true)
    }

    func togglePlayPause() {
        playbackMonitor.togglePlayPause()
    }

    func nextTrack() {
        playbackMonitor.nextTrack()
    }

    func previousTrack() {
        playbackMonitor.previousTrack()
    }

    func seek(to seconds: TimeInterval) {
        anchorPosition = seconds
        anchorTime = CACurrentMediaTime()
        playbackMonitor.seek(to: seconds)
    }

    func currentProgress(now: CFTimeInterval = CACurrentMediaTime()) -> TimeInterval {
        let elapsed = isPlaying ? max(0, now - anchorTime) : 0
        let pos = anchorPosition + elapsed
        if let dur = currentTrack?.duration, dur > 0 {
            return min(pos, dur)
        }
        return pos
    }
}
