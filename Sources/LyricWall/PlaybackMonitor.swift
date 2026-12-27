import AppKit
import Foundation
import QuartzCore

struct PlaybackSnapshot: Equatable {
    let track: TrackInfo
    let isPlaying: Bool
    let position: TimeInterval
    let capturedAt: CFTimeInterval
    let appleMusicArtworkData: Data?

    static func == (lhs: PlaybackSnapshot, rhs: PlaybackSnapshot) -> Bool {
        lhs.track == rhs.track &&
        lhs.isPlaying == rhs.isPlaying &&
        abs(lhs.position - rhs.position) < 0.05 &&
        abs(lhs.capturedAt - rhs.capturedAt) < 0.05
    }
}

final class PlaybackMonitor: @unchecked Sendable {
    typealias TrackChangeHandler = (TrackInfo?, Data?) -> Void
    typealias PlaybackStateHandler = (Bool, TimeInterval, CFTimeInterval) -> Void

    var onTrackChanged: TrackChangeHandler?
    var onPlaybackStateChanged: PlaybackStateHandler?
    var onPermissionError: ((MusicSource) -> Void)?

    private let queue = DispatchQueue(label: "com.lyricwall.playback-monitor", qos: .userInitiated)
    private var pollTimer: Timer?
    private var distributedObservers: [NSObjectProtocol] = []

    private var currentTrack: TrackInfo?
    private var currentIsPlaying = false
    private var activeSource: MusicSource?
    private var lastAppleMusicTrackKey: String?
    private var lastSpotifyPosition: TimeInterval = 0
    private var lastArtworkDataKey: String?

    private let delimiter = "||LW_SEP||"

    func start() {
        let dnc = DistributedNotificationCenter.default()

        let spotifyObs = dnc.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.triggerImmediatePoll(preferred: .spotify)
        }

        let musicObs = dnc.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.triggerImmediatePoll(preferred: .appleMusic)
        }

        distributedObservers = [spotifyObs, musicObs]

        triggerImmediatePoll(preferred: nil)

        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.poll(preferred: nil)
        }
        pollTimer?.tolerance = 0.25
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        let dnc = DistributedNotificationCenter.default()
        for obs in distributedObservers {
            dnc.removeObserver(obs)
        }
        distributedObservers.removeAll()
    }

    func triggerImmediatePoll(preferred: MusicSource?) {
        queue.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.pollOnQueue(preferred: preferred)
        }
    }

    func currentInterpolatedPosition(anchorPosition: TimeInterval, anchorTime: CFTimeInterval, isPlaying: Bool, duration: TimeInterval) -> TimeInterval {
        guard isPlaying else { return min(max(0, anchorPosition), max(duration, anchorPosition)) }
        let elapsed = CACurrentMediaTime() - anchorTime
        let raw = anchorPosition + max(0, elapsed)
        if duration > 0 {
            return min(raw, duration)
        }
        return raw
    }

    // MARK: - Controls

    func togglePlayPause() {
        let source = activeSource ?? detectRunningSource()
        guard let source else { return }
        queue.async { [weak self] in
            let script: String
            switch source {
            case .spotify:
                script = "tell application \"Spotify\" to playpause"
            case .appleMusic:
                script = "tell application \"Music\" to playpause"
            }
            _ = self?.runAppleScript(script)
            self?.queue.asyncAfter(deadline: .now() + 0.12) {
                self?.pollOnQueue(preferred: source)
            }
        }
    }

    func nextTrack() {
        let source = activeSource ?? detectRunningSource()
        guard let source else { return }
        queue.async { [weak self] in
            let script: String
            switch source {
            case .spotify:
                script = "tell application \"Spotify\" to next track"
            case .appleMusic:
                script = "tell application \"Music\" to next track"
            }
            _ = self?.runAppleScript(script)
            self?.queue.asyncAfter(deadline: .now() + 0.25) {
                self?.pollOnQueue(preferred: source)
            }
        }
    }

    func previousTrack() {
        let source = activeSource ?? detectRunningSource()
        guard let source else { return }
        queue.async { [weak self] in
            let script: String
            switch source {
            case .spotify:
                script = "tell application \"Spotify\" to previous track"
            case .appleMusic:
                script = "tell application \"Music\" to previous track"
            }
            _ = self?.runAppleScript(script)
            self?.queue.asyncAfter(deadline: .now() + 0.25) {
                self?.pollOnQueue(preferred: source)
            }
        }
    }

    func seek(to position: TimeInterval) {
        let source = activeSource ?? detectRunningSource()
        guard let source else { return }
        let clamped = max(0, position)
        queue.async { [weak self] in
            let script: String
            switch source {
            case .spotify:
                script = "tell application \"Spotify\" to set player position to \(clamped)"
            case .appleMusic:
                script = "tell application \"Music\" to set player position to \(clamped)"
            }
            _ = self?.runAppleScript(script)
            self?.queue.asyncAfter(deadline: .now() + 0.1) {
                self?.pollOnQueue(preferred: source)
            }
        }
    }

    // MARK: - Polling

    private func poll(preferred: MusicSource?) {
        queue.async { [weak self] in
            self?.pollOnQueue(preferred: preferred)
        }
    }

    private func isAppRunning(bundleID: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
    }

    private func detectRunningSource() -> MusicSource? {
        if isAppRunning(bundleID: MusicSource.appleMusic.bundleIdentifier) {
            return .appleMusic
        }
        if isAppRunning(bundleID: MusicSource.spotify.bundleIdentifier) {
            return .spotify
        }
        return nil
    }

    private func pollOnQueue(preferred: MusicSource?) {
        let spotifyRunning = isAppRunning(bundleID: MusicSource.spotify.bundleIdentifier)
        let musicRunning = isAppRunning(bundleID: MusicSource.appleMusic.bundleIdentifier)

        let spotifyState = spotifyRunning ? fetchSpotifySnapshot() : nil
        let musicState = musicRunning ? fetchAppleMusicSnapshot() : nil

        let chosen: PlaybackSnapshot?
        if let s = spotifyState, s.isPlaying, let m = musicState, m.isPlaying {
            if let preferred {
                chosen = (preferred == .spotify) ? s : m
            } else if activeSource == .appleMusic {
                chosen = m
            } else {
                chosen = s
            }
        } else if let s = spotifyState, s.isPlaying {
            chosen = s
        } else if let m = musicState, m.isPlaying {
            chosen = m
        } else if let preferred {
            chosen = (preferred == .spotify) ? (spotifyState ?? musicState) : (musicState ?? spotifyState)
        } else if let activeSource {
            chosen = (activeSource == .spotify) ? (spotifyState ?? musicState) : (musicState ?? spotifyState)
        } else {
            chosen = spotifyState ?? musicState
        }

        guard let snapshot = chosen else {
            if currentTrack != nil || currentIsPlaying {
                currentTrack = nil
                currentIsPlaying = false
                activeSource = nil
                DispatchQueue.main.async { [weak self] in
                    self?.onTrackChanged?(nil, nil)
                    self?.onPlaybackStateChanged?(false, 0, CACurrentMediaTime())
                }
            }
            return
        }

        activeSource = snapshot.track.source
        let trackDidChange = currentTrack?.uniqueKey != snapshot.track.uniqueKey
            || (currentTrack?.artworkURL == nil && snapshot.track.artworkURL != nil)

        var artworkData = snapshot.appleMusicArtworkData
        if trackDidChange && snapshot.track.source == .appleMusic && artworkData == nil {
            artworkData = fetchAppleMusicArtworkData()
            lastArtworkDataKey = snapshot.track.uniqueKey
        }

        if trackDidChange {
            currentTrack = snapshot.track
            currentIsPlaying = snapshot.isPlaying
            let track = snapshot.track
            let data = artworkData
            DispatchQueue.main.async { [weak self] in
                self?.onTrackChanged?(track, data)
                self?.onPlaybackStateChanged?(snapshot.isPlaying, snapshot.position, snapshot.capturedAt)
            }
        } else {
            currentIsPlaying = snapshot.isPlaying
            DispatchQueue.main.async { [weak self] in
                self?.onPlaybackStateChanged?(snapshot.isPlaying, snapshot.position, snapshot.capturedAt)
            }
        }
    }

    private func fetchSpotifySnapshot() -> PlaybackSnapshot? {
        let now = CACurrentMediaTime()
        let script = """
        tell application "Spotify"
            set pState to player state as string
            if pState is "stopped" then
                return "STOPPED"
            end if
            set tName to ""
            set tArtist to ""
            set tAlbum to ""
            set tDur to 0
            set tPos to 0
            set tArt to ""
            set tID to ""
            try
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                set tArt to artwork url of current track
                set tID to id of current track
            end try
            return pState & "\(delimiter)" & tName & "\(delimiter)" & tArtist & "\(delimiter)" & tAlbum & "\(delimiter)" & (tDur as string) & "\(delimiter)" & (tPos as string) & "\(delimiter)" & tArt & "\(delimiter)" & tID
        end tell
        """
        guard let output = runAppleScript(script, source: .spotify), output != "STOPPED" else {
            return nil
        }

        let parts = output.components(separatedBy: delimiter)
        guard parts.count >= 8 else { return nil }

        let stateStr = parts[0].lowercased()
        let isPlaying = stateStr == "playing"
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let artist = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        let rawDuration = parseAppleScriptDouble(parts[4])
        let duration = rawDuration > 1000 ? rawDuration / 1000.0 : rawDuration
        let position = parseAppleScriptDouble(parts[5])
        let artURL = parts[6].trimmingCharacters(in: .whitespacesAndNewlines)
        let trackID = parts[7].trimmingCharacters(in: .whitespacesAndNewlines)

        lastSpotifyPosition = position

        let track = TrackInfo(
            title: title,
            artist: artist,
            album: album,
            duration: max(0, duration),
            source: .spotify,
            artworkURL: artURL.isEmpty ? nil : artURL,
            trackID: trackID.isEmpty ? nil : trackID
        )

        return PlaybackSnapshot(
            track: track,
            isPlaying: isPlaying,
            position: max(0, position),
            capturedAt: now,
            appleMusicArtworkData: nil
        )
    }

    private func fetchAppleMusicSnapshot() -> PlaybackSnapshot? {
        let now = CACurrentMediaTime()
        let script = """
        tell application "Music"
            set pState to player state as string
            if pState is "stopped" then
                return "STOPPED"
            end if
            set tName to ""
            set tArtist to ""
            set tAlbum to ""
            set tDur to 0
            set tPos to 0
            set tID to ""
            try
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                set tID to persistent ID of current track
            end try
            return pState & "\(delimiter)" & tName & "\(delimiter)" & tArtist & "\(delimiter)" & tAlbum & "\(delimiter)" & (tDur as string) & "\(delimiter)" & (tPos as string) & "\(delimiter)" & tID
        end tell
        """
        guard let output = runAppleScript(script, source: .appleMusic), output != "STOPPED" else {
            return nil
        }

        let parts = output.components(separatedBy: delimiter)
        guard parts.count >= 7 else { return nil }

        let stateStr = parts[0].lowercased()
        let isPlaying = stateStr == "playing"
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let artist = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = parseAppleScriptDouble(parts[4])
        let position = parseAppleScriptDouble(parts[5])
        let trackID = parts[6].trimmingCharacters(in: .whitespacesAndNewlines)

        let track = TrackInfo(
            title: title,
            artist: artist,
            album: album,
            duration: max(0, duration),
            source: .appleMusic,
            artworkURL: nil,
            trackID: trackID.isEmpty ? nil : trackID
        )

        var artworkData: Data?
        if track.uniqueKey != lastAppleMusicTrackKey {
            lastAppleMusicTrackKey = track.uniqueKey
            artworkData = fetchAppleMusicArtworkData()
        }

        return PlaybackSnapshot(
            track: track,
            isPlaying: isPlaying,
            position: max(0, position),
            capturedAt: now,
            appleMusicArtworkData: artworkData
        )
    }

    private func fetchAppleMusicArtworkData() -> Data? {
        let script = """
        tell application "Music"
            if (count of artworks of current track) > 0 then
                return raw data of artwork 1 of current track
            end if
        end tell
        """
        var errorDict: NSDictionary?
        guard let appleScript = NSAppleScript(source: script) else { return nil }
        let descriptor = appleScript.executeAndReturnError(&errorDict)
        guard errorDict == nil, descriptor.data.count > 100 else { return nil }
        return descriptor.data
    }

    private func runAppleScript(_ source: String, source appSource: MusicSource? = nil) -> String? {
        var errorDict: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&errorDict)
        if let error = errorDict {
            if let num = error[NSAppleScript.errorNumber] as? Int, num == -1743, let appSource {
                DispatchQueue.main.async { [weak self] in
                    self?.onPermissionError?(appSource)
                }
            }
            return nil
        }
        return result.stringValue
    }

    /// Peeks at the next 1-2 tracks in Apple Music's current playlist so LyricWall can silently prefetch their lyrics!
    func fetchUpcomingAppleMusicTracks(limit: Int = 2) async -> [TrackInfo] {
        guard isAppRunning(bundleID: MusicSource.appleMusic.bundleIdentifier) else { return [] }
        let sep = delimiter
        let script = """
        tell application "Music"
            if player state is stopped then return ""
            set curPl to current playlist
            set curIdx to index of current track
            set totalCount to count of tracks of curPl
            set outLines to {}
            repeat with offsetIdx from 1 to \(max(1, limit))
                set nextIdx to curIdx + offsetIdx
                if nextIdx <= totalCount then
                    set nt to track nextIdx of curPl
                    set tName to name of nt
                    set tArtist to artist of nt
                    set tAlbum to album of nt
                    set tDur to duration of nt
                    set end of outLines to (tName & "\(sep)" & tArtist & "\(sep)" & tAlbum & "\(sep)" & (tDur as text))
                end if
            end repeat
            set AppleScript's text item delimiters to linefeed
            return outLines as text
        end tell
        """
        return await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self, let raw = self.runAppleScript(script), !raw.isEmpty else {
                    continuation.resume(returning: [])
                    return
                }
                let lines = raw.components(separatedBy: .newlines).filter { !$0.isEmpty }
                var tracks: [TrackInfo] = []
                for line in lines {
                    let parts = line.components(separatedBy: sep)
                    guard parts.count >= 4 else { continue }
                    let title = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    let artist = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                    let album = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
                    let dur = self.parseAppleScriptDouble(parts[3])
                    guard !title.isEmpty, !artist.isEmpty else { continue }
                    tracks.append(TrackInfo(
                        title: title,
                        artist: artist,
                        album: album,
                        duration: max(0, dur),
                        source: .appleMusic,
                        artworkURL: nil,
                        trackID: nil
                    ))
                }
                continuation.resume(returning: tracks)
            }
        }
    }

    private func parseAppleScriptDouble(_ raw: String) -> TimeInterval {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(cleaned) ?? 0
    }
}
