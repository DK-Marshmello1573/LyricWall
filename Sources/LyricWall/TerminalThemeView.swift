import AppKit
import SwiftUI

// MARK: - Album-Matched macOS Terminal Color Scheme

struct TerminalAlbumPalette: Equatable {
    let background: Color
    let titlebar: Color
    let previewToolbar: Color
    let previewCanvas: Color
    let primaryText: Color
    let scrollbackText: Color
    let dimText: Color
    let promptAccent: Color
    let secondaryAccent: Color
    let cursorColor: Color
    let borderStroke: Color

    static func from(palette: ArtworkPalette, opacity: Double) -> TerminalAlbumPalette {
        // Compute a deeply album-tinted, high-contrast macOS Terminal surface
        let deepR = palette.deep.r
        let deepG = palette.deep.g
        let deepB = palette.deep.b
        let midR = palette.mid.r
        let midG = palette.mid.g
        let midB = palette.mid.b

        // Keep terminal background rich & dark (luminance ~0.10-0.14) while unmistakably carrying the album's hue!
        let baseR = min(0.22, max(0.05, deepR * 0.52 + midR * 0.18 + 0.03))
        let baseG = min(0.22, max(0.05, deepG * 0.52 + midG * 0.18 + 0.03))
        let baseB = min(0.24, max(0.06, deepB * 0.52 + midB * 0.18 + 0.04))

        let barR = min(0.28, baseR + 0.045)
        let barG = min(0.28, baseG + 0.045)
        let barB = min(0.30, baseB + 0.05)

        // Lifted vibrant album accent for prompt, folder badge & block cursor
        let maxC = max(palette.accent.r, max(palette.accent.g, palette.accent.b))
        let nr = maxC > 0.01 ? palette.accent.r / maxC : 0.35
        let ng = maxC > 0.01 ? palette.accent.g / maxC : 0.78
        let nb = maxC > 0.01 ? palette.accent.b / maxC : 1.0
        let liftR = min(1.0, nr * 0.65 + 0.35)
        let liftG = min(1.0, ng * 0.65 + 0.35)
        let liftB = min(1.0, nb * 0.65 + 0.35)

        // Softly album-tinted high-contrast foreground text
        let txtR = min(1.0, 0.88 + liftR * 0.12)
        let txtG = min(1.0, 0.88 + liftG * 0.12)
        let txtB = min(1.0, 0.88 + liftB * 0.12)

        return TerminalAlbumPalette(
            background: Color(red: baseR, green: baseG, blue: baseB).opacity(opacity),
            titlebar: Color(red: barR, green: barG, blue: barB).opacity(min(1.0, opacity + 0.03)),
            previewToolbar: Color(red: min(0.22, baseR * 0.7 + 0.09), green: min(0.22, baseG * 0.7 + 0.09), blue: min(0.23, baseB * 0.7 + 0.095)).opacity(min(1.0, opacity + 0.03)),
            previewCanvas: Color(red: min(0.16, baseR * 0.6 + 0.055), green: min(0.16, baseG * 0.6 + 0.055), blue: min(0.17, baseB * 0.6 + 0.06)).opacity(opacity),
            primaryText: Color(red: txtR, green: txtG, blue: txtB),
            scrollbackText: Color(red: txtR, green: txtG, blue: txtB).opacity(0.56),
            dimText: Color(red: txtR, green: txtG, blue: txtB).opacity(0.38),
            promptAccent: Color(red: liftR, green: liftG, blue: liftB),
            secondaryAccent: Color(red: min(1.0, liftR * 0.75 + 0.25), green: min(1.0, liftG * 0.75 + 0.25), blue: min(1.0, liftB * 0.75 + 0.25)).opacity(0.82),
            cursorColor: Color(red: liftR, green: liftG, blue: liftB),
            borderStroke: Color(red: liftR, green: liftG, blue: liftB).opacity(0.28)
        )
    }
}

// MARK: - Character-by-Character Lyric Typing Calculator

enum TerminalTypingEngine {
    /// Returns how many characters of `line.text` have been typed at `songTime`,
    /// locked smoothly to word timestamps when available (or line duration when line-synced).
    static func visibleCharacterCount(for line: LyricLine, at songTime: TimeInterval) -> Int {
        let text = line.text
        let totalChars = text.count
        guard totalChars > 0 else { return 0 }
        if songTime < line.startTime { return 0 }

        let timedWords = LyricContextEngine.wordTimings(for: line)
        guard !timedWords.isEmpty else {
            let dur = max(0.45, (line.endTime - line.startTime) * 0.86)
            let frac = max(0, min(1, (songTime - line.startTime) / dur))
            return max(1, Int((Double(totalChars) * frac).rounded(.up)))
        }

        // Walk each word's exact [start, end] timing window so typing speeds up on rapid verses
        // and slows gracefully on held words!
        var charCursor = 0
        for (idx, word) in timedWords.enumerated() {
            let wordLen = word.text.count
            let spaceBefore = idx > 0 ? 1 : 0
            let wordStartChar = charCursor + spaceBefore

            if songTime < word.start {
                return min(totalChars, charCursor)
            }
            if songTime <= word.end {
                let wDur = max(0.08, word.end - word.start)
                let wFrac = max(0.0, min(1.0, (songTime - word.start) / wDur))
                let typedInWord = max(1, Int((Double(wordLen) * wFrac).rounded(.up)))
                return min(totalChars, wordStartChar + typedInWord)
            }
            charCursor = wordStartChar + wordLen
        }

        return totalChars
    }
}

// MARK: - Fake macOS Preview Window (Album Artwork)

struct FakePreviewWindowView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    var isFocusedWindow: Bool = false
    var includeShadow: Bool = true

    @State private var animatedVideoReady = false

    var body: some View {
        let theme = TerminalAlbumPalette.from(palette: state.palette, opacity: settings.terminalWindowOpacity)
        let animatedURL = settings.preferAnimatedArtwork
            ? state.animatedArtworkURL(preferTall: false)
            : nil
        let fileName: String = {
            if let track = state.currentTrack {
                let base = track.cleanedAlbum.isEmpty ? track.cleanedTitle : track.cleanedAlbum
                let slug = base.replacingOccurrences(of: "/", with: "-")
                return "\(slug).jpg"
            }
            return "3000x3000bb.jpg"
        }()

        VStack(spacing: 0) {
            // Authentic macOS Sequoia/Tahoe Preview Toolbar
            HStack(spacing: 8) {
                // Traffic light buttons (colored when active, subtly dimmed when inactive like real macOS!)
                HStack(spacing: 7) {
                    Circle().fill(isFocusedWindow ? Color(hex: 0xFF5F56) : Color.white.opacity(0.20)).frame(width: 11.5, height: 11.5)
                    Circle().fill(isFocusedWindow ? Color(hex: 0xFFBD2E) : Color.white.opacity(0.20)).frame(width: 11.5, height: 11.5)
                    Circle().fill(isFocusedWindow ? Color(hex: 0x27C93F) : Color.white.opacity(0.20)).frame(width: 11.5, height: 11.5)
                }
                .padding(.trailing, 4)

                // Sidebar pill
                previewToolbarPill {
                    HStack(spacing: 4) {
                        Image(systemName: "sidebar.left")
                        Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold))
                    }
                }

                // Filename title
                Text(fileName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.72))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 2)

                // Zoom segmented pill
                previewToolbarPill {
                    HStack(spacing: 8) {
                        Image(systemName: "minus.magnifyingglass")
                        Divider().frame(height: 11).opacity(0.35)
                        Image(systemName: "magnifyingglass")
                        Divider().frame(height: 11).opacity(0.35)
                        Image(systemName: "plus.magnifyingglass")
                    }
                }

                // Markup pill
                previewToolbarPill {
                    HStack(spacing: 5) {
                        Image(systemName: "pencil.tip.crop.circle")
                        Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold))
                    }
                }

                // Search circle button
                Circle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 24, height: 24)
                    .overlay(
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.55))
                    )
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.75))
            }
            .padding(.horizontal, 13)
            .frame(height: 40)
            .background(theme.previewToolbar)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 0.75)

            // Preview Image Canvas (Square Album Artwork + Animated Apple Music HLS Cover!)
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                ZStack {
                    theme.previewCanvas

                    ZStack {
                        if let img = state.artworkImage {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: side, height: side)
                                .clipped()
                                .id(state.albumVisualKey)
                                .transition(.opacity)
                        } else {
                            LinearGradient(
                                colors: [
                                    state.palette.deep.swiftUIColor,
                                    state.palette.accent.darkened(by: 0.5).swiftUIColor
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .frame(width: side, height: side)
                            .overlay(
                                VStack(spacing: 8) {
                                    Image(systemName: "music.note")
                                        .font(.system(size: 36, weight: .light))
                                        .foregroundColor(.white.opacity(0.45))
                                    Text("No Artwork")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.white.opacity(0.38))
                                }
                            )
                        }

                        LoopingVideoRepresentable(
                            url: animatedURL,
                            shouldPlay: state.isPlaying || settings.idleBehavior == .keep,
                            onReadyChange: { ready in
                                withAnimation(.easeInOut(duration: 0.45)) {
                                    animatedVideoReady = ready
                                }
                            }
                        )
                        .frame(width: side, height: side)
                        .clipped()
                        .opacity(animatedURL != nil && animatedVideoReady ? 1.0 : 0.0)
                    }
                    .frame(width: side, height: side)
                    .clipped()
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.9)
        )
        .overlay(alignment: .bottomTrailing) {
            if settings.terminalWindowsDraggable {
                ResizeCornerGrip(tint: theme.promptAccent)
                    .padding(6)
            }
        }
        .shadow(color: includeShadow ? Color.black.opacity(0.42) : .clear, radius: includeShadow ? 26 : 0, x: 0, y: includeShadow ? 14 : 0)
        .animation(.easeInOut(duration: 0.65), value: state.palette)
        .onChange(of: animatedURL) { _, newValue in
            if newValue == nil { animatedVideoReady = false }
        }
    }

    private func previewToolbarPill<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .font(.system(size: 10.5, weight: .medium))
            .foregroundColor(Color.white.opacity(0.55))
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.75))
    }
}

// MARK: - Fake macOS Terminal Window (Character-by-Character Typed Lyrics!)

struct FakeTerminalWindowView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    var includeShadow: Bool = true

    private static let username: String = NSUserName()
    private static let hostName: String = {
        let raw = Host.current().localizedName ?? "MacBook"
        let cleaned = raw
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
            .replacingOccurrences(of: " ", with: "-")
        return cleaned.isEmpty ? "MacBook" : cleaned
    }()
    private static let loginDateString: String = {
        let f = DateFormatter()
        f.dateFormat = "EEE MMM d HH:mm:ss"
        return f.string(from: Date())
    }()

    var body: some View {
        let theme = TerminalAlbumPalette.from(palette: state.palette, opacity: settings.terminalWindowOpacity)

        // 30 fps while playing so character-by-character typing feels crisp & tactile;
        // 2 fps when paused just for the authentic blinking terminal block cursor!
        TimelineView(.animation(minimumInterval: state.isPlaying ? (1.0 / 30.0) : 0.45)) { timeline in
            let songTime = currentSongTime()
            let lines = state.lyrics.lines
            let activeIdx = findActiveLineIndex(lines: lines, at: songTime)
            let blinkOn = state.isPlaying || Int(timeline.date.timeIntervalSinceReferenceDate * 1.8) % 2 == 0

            GeometryReader { geo in
                let fontSize = CGFloat(max(10.5, min(22.0, settings.terminalFontSize * settings.fontScale)))
                let charW = fontSize * 0.61
                let lineH = fontSize * 1.48
                let cols = max(40, Int((geo.size.width - 28) / max(1, charW)))
                let rows = max(12, Int((geo.size.height - 44) / max(1, lineH)))

                VStack(spacing: 0) {
                    // Authentic macOS Terminal.app Titlebar
                    ZStack {
                        theme.titlebar

                        HStack(spacing: 7) {
                            Circle().fill(Color(hex: 0xFF5F56)).frame(width: 11.5, height: 11.5)
                            Circle().fill(Color(hex: 0xFFBD2E)).frame(width: 11.5, height: 11.5)
                            Circle().fill(Color(hex: 0x27C93F)).frame(width: 11.5, height: 11.5)
                            Spacer()
                        }
                        .padding(.horizontal, 12)

                        HStack(spacing: 5) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(theme.promptAccent)
                            Text("\(Self.username) — -zsh — \(cols)×\(rows)")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(theme.primaryText.opacity(0.84))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 74)
                    }
                    .frame(height: 29)

                    Rectangle()
                        .fill(theme.borderStroke)
                        .frame(height: 0.75)

                    // Terminal Body (Scrollback + Live Character-by-Character Typed Active Line)
                    ZStack(alignment: .topLeading) {
                        theme.background

                        // Subtle ambient radial sheen matching album accent
                        RadialGradient(
                            colors: [theme.promptAccent.opacity(0.08), Color.clear],
                            center: .bottomTrailing,
                            startRadius: 10,
                            endRadius: max(geo.size.width, geo.size.height) * 0.75
                        )
                        .allowsHitTesting(false)

                        VStack(alignment: .leading, spacing: 2) {
                            // Authentic macOS zsh login & now-playing command header
                            Text("Last login: \(Self.loginDateString) on ttys000")
                                .font(.system(size: fontSize * 0.84, weight: .regular, design: .monospaced))
                                .foregroundColor(theme.dimText)
                                .lineLimit(1)

                            commandHeaderLine(theme: theme, fontSize: fontSize, songTime: songTime)

                            if let track = state.currentTrack {
                                statusMetaLine(track: track, theme: theme, fontSize: fontSize, songTime: songTime)
                                    .padding(.bottom, 2)
                            }

                            if state.currentTrack == nil {
                                HStack(spacing: 0) {
                                    Text("\(Self.username)@\(Self.hostName) ~ % ")
                                        .foregroundColor(theme.promptAccent)
                                    Text("waiting for Spotify or Apple Music...")
                                        .foregroundColor(theme.scrollbackText)
                                    terminalCursor(theme: theme, fontSize: fontSize, visible: blinkOn)
                                }
                                .font(.system(size: fontSize, weight: .regular, design: .monospaced))
                                .padding(.top, 2)
                            } else if lines.isEmpty {
                                HStack(spacing: 0) {
                                    Text("› ")
                                        .foregroundColor(theme.promptAccent)
                                    Text(state.lyrics.syncMode == .instrumental ? "[instrumental]" : (state.lyrics.syncMode == .loading ? "fetching synced lyrics..." : "no synced lyrics found"))
                                        .foregroundColor(theme.scrollbackText)
                                    terminalCursor(theme: theme, fontSize: fontSize, visible: blinkOn)
                                }
                                .font(.system(size: fontSize, weight: .regular, design: .monospaced))
                                .padding(.top, 2)
                            } else {
                                // Show recent non-empty past scrollback lines + the currently typing line!
                                let maxHistory = max(4, min(14, rows - 5))
                                let visibleIndices: [Int] = {
                                    guard activeIdx >= 0 else { return [] }
                                    let clampedLast = min(lines.count - 1, activeIdx)
                                    var collected: [Int] = []
                                    var i = clampedLast
                                    while i >= 0 && collected.count < maxHistory + 1 {
                                        let trimmed = lines[i].text.trimmingCharacters(in: .whitespacesAndNewlines)
                                        if i == activeIdx || !trimmed.isEmpty {
                                            collected.append(i)
                                        }
                                        i -= 1
                                    }
                                    return collected.reversed()
                                }()

                                VStack(alignment: .leading, spacing: fontSize * 0.34) {
                                    if activeIdx >= 0 {
                                        ForEach(visibleIndices, id: \.self) { idx in
                                            let line = lines[idx]
                                            let isCurrent = (idx == activeIdx)
                                            if isCurrent {
                                                activeTypingLine(
                                                    line: line,
                                                    songTime: songTime,
                                                    theme: theme,
                                                    fontSize: fontSize,
                                                    blinkOn: blinkOn
                                                )
                                            } else {
                                                pastScrollbackLine(
                                                    line: line,
                                                    distance: activeIdx - idx,
                                                    theme: theme,
                                                    fontSize: fontSize
                                                )
                                            }
                                        }
                                    } else {
                                        // Pre-first-lyric intro waiting prompt
                                        HStack(spacing: 0) {
                                            Text("› ")
                                                .foregroundColor(theme.promptAccent)
                                            terminalCursor(theme: theme, fontSize: fontSize, visible: blinkOn)
                                        }
                                        .font(.system(size: fontSize, weight: .medium, design: .monospaced))
                                    }
                                    Spacer(minLength: 0)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .clipped()
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.top, 6)
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(theme.borderStroke, lineWidth: 1)
        )
        .overlay(alignment: .bottomTrailing) {
            if settings.terminalWindowsDraggable {
                ResizeCornerGrip(tint: theme.promptAccent)
                    .padding(6)
            }
        }
        .shadow(color: includeShadow ? Color.black.opacity(0.48) : .clear, radius: includeShadow ? 28 : 0, x: 0, y: includeShadow ? 16 : 0)
        .animation(.easeInOut(duration: 0.65), value: state.palette)
    }

    // MARK: - Terminal Line Renderers

    private func commandHeaderLine(theme: TerminalAlbumPalette, fontSize: CGFloat, songTime: TimeInterval) -> some View {
        let titleArg = state.currentTrack?.cleanedTitle ?? "idle"
        let artistArg = state.currentTrack?.cleanedArtist ?? "lyricwall"
        return (
            Text("\(Self.username)@\(Self.hostName) ")
                .foregroundColor(theme.promptAccent)
                .fontWeight(.semibold)
            + Text("~ % ")
                .foregroundColor(theme.dimText)
            + Text("lyricwall ")
                .foregroundColor(theme.primaryText)
                .fontWeight(.medium)
            + Text("--play \"\(titleArg)\" ")
                .foregroundColor(theme.secondaryAccent)
            + Text("--by \"\(artistArg)\"")
                .foregroundColor(theme.dimText)
        )
        .font(.system(size: fontSize * 0.88, design: .monospaced))
        .lineLimit(1)
        .truncationMode(.tail)
    }

    private func statusMetaLine(track: TrackInfo, theme: TerminalAlbumPalette, fontSize: CGFloat, songTime: TimeInterval) -> some View {
        let dur = max(1.0, track.duration)
        let frac = max(0.0, min(1.0, songTime / dur))
        let totalSlots = 18
        let filled = Int((frac * Double(totalSlots)).rounded())
        let bar = String(repeating: "━", count: filled) + String(repeating: "─", count: max(0, totalSlots - filled))
        let stateTag = state.isPlaying ? "▶ PLAYING" : "❚❚ PAUSED"

        return HStack(spacing: 8) {
            Text(stateTag)
                .foregroundColor(theme.promptAccent)
                .fontWeight(.bold)
            Text("[\(bar)]")
                .foregroundColor(theme.secondaryAccent)
            Text("\(formatTime(songTime)) / \(formatTime(dur))")
                .foregroundColor(theme.dimText)
            Spacer(minLength: 0)
        }
        .font(.system(size: fontSize * 0.78, design: .monospaced))
        .lineLimit(1)
    }

    private func pastScrollbackLine(line: LyricLine, distance: Int, theme: TerminalAlbumPalette, fontSize: CGFloat) -> some View {
        let fade = max(0.24, 0.72 - Double(distance) * 0.065)
        return (
            Text(settings.terminalShowTimestamps ? "[\(formatTime(line.startTime))] " : "› ")
                .foregroundColor(theme.promptAccent.opacity(fade * 0.85))
            + Text(line.text)
                .foregroundColor(theme.primaryText.opacity(fade))
        )
        .font(.system(size: fontSize * 0.94, weight: .regular, design: .monospaced))
        .fixedSize(horizontal: false, vertical: true)
    }

    private func activeTypingLine(
        line: LyricLine,
        songTime: TimeInterval,
        theme: TerminalAlbumPalette,
        fontSize: CGFloat,
        blinkOn: Bool
    ) -> some View {
        let charCount = TerminalTypingEngine.visibleCharacterCount(for: line, at: songTime)
        let typed = String(line.text.prefix(charCount))
        let prefix = settings.terminalShowTimestamps ? "[\(formatTime(line.startTime))] " : "❯ "

        // Inline Text composition keeps the solid macOS Terminal block cursor glued to the exact last typed character even across wrapped lines!
        return (
            Text(prefix)
                .foregroundColor(theme.promptAccent)
                .fontWeight(.bold)
            + Text(typed)
                .foregroundColor(theme.primaryText)
                .fontWeight(.semibold)
            + Text(blinkOn ? "█" : " ")
                .foregroundColor(theme.cursorColor)
        )
        .font(.system(size: fontSize, design: .monospaced))
        .shadow(color: theme.promptAccent.opacity(0.32), radius: 6)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func terminalCursor(theme: TerminalAlbumPalette, fontSize: CGFloat, visible: Bool) -> some View {
        Rectangle()
            .fill(visible ? theme.cursorColor : Color.clear)
            .frame(width: fontSize * 0.56, height: fontSize * 1.15)
            .padding(.leading, 2)
    }

    // MARK: - Playback Timing Helpers

    private func currentSongTime() -> TimeInterval {
        let elapsed = state.isPlaying ? max(0, CACurrentMediaTime() - state.anchorTime) : 0
        var t = state.anchorPosition + elapsed + settings.lyricsOffset
        if let dur = state.currentTrack?.duration, dur > 0 {
            t = min(t, dur + 0.5)
        }
        return max(0, t)
    }

    private func findActiveLineIndex(lines: [LyricLine], at songTime: TimeInterval) -> Int {
        guard !lines.isEmpty else { return -1 }
        let query = songTime + 0.04
        var idx = -1
        for i in 0..<lines.count {
            if lines[i].startTime <= query {
                idx = i
            } else {
                break
            }
        }
        return idx
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct ResizeCornerGrip: View {
    let tint: Color

    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 9, y: 1))
            p.addLine(to: CGPoint(x: 1, y: 9))
            p.move(to: CGPoint(x: 9, y: 5))
            p.addLine(to: CGPoint(x: 5, y: 9))
        }
        .stroke(tint.opacity(0.38), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        .frame(width: 10, height: 10)
        .allowsHitTesting(false)
    }
}

// MARK: - In-App Preview Canvas (Shows User's Real Wallpaper + Draggable Fake Windows!)

struct TerminalStylePreviewCanvas: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings

    @State private var desktopWallpaperImage: NSImage? = nil
    @State private var previewDragDelta: CGSize = .zero
    @State private var terminalDragDelta: CGSize = .zero
    @State private var terminalOnTop: Bool = true

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            let prevW = max(220, min(w * 0.65, w * CGFloat(settings.terminalPreviewW)))
            let prevH = max(210, min(h * 0.80, h * CGFloat(settings.terminalPreviewH)))
            let termW = max(280, min(w * 0.78, w * CGFloat(settings.terminalWindowW)))
            let termH = max(200, min(h * 0.75, h * CGFloat(settings.terminalWindowH)))

            // Convert macOS bottom-left normalized Y to SwiftUI top-left Y
            let prevOriginX = CGFloat(settings.terminalPreviewX) * w + previewDragDelta.width
            let prevOriginY = (1.0 - CGFloat(settings.terminalPreviewY)) * h - prevH + previewDragDelta.height
            let termOriginX = CGFloat(settings.terminalWindowX) * w + terminalDragDelta.width
            let termOriginY = (1.0 - CGFloat(settings.terminalWindowY)) * h - termH + terminalDragDelta.height

            ZStack(alignment: .topLeading) {
                // User's real macOS desktop wallpaper (or clean fallback gradient)
                if let bg = desktopWallpaperImage {
                    Image(nsImage: bg)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: w, height: h)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [Color(hex: 0x1E5E35), Color(hex: 0x144526)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: w, height: h)
                }

                // Fake macOS Preview window (Album Cover)
                FakePreviewWindowView(state: state, settings: settings, isFocusedWindow: !terminalOnTop)
                    .frame(width: prevW, height: prevH)
                    .position(x: prevOriginX + prevW / 2, y: prevOriginY + prevH / 2)
                    .zIndex(terminalOnTop ? 1 : 2)
                    .gesture(
                        DragGesture()
                            .onChanged { val in
                                guard settings.terminalWindowsDraggable else { return }
                                terminalOnTop = false
                                previewDragDelta = val.translation
                            }
                            .onEnded { val in
                                guard settings.terminalWindowsDraggable else { return }
                                let newX = max(0.0, min(1.0 - settings.terminalPreviewW, Double(CGFloat(settings.terminalPreviewX) + val.translation.width / max(1, w))))
                                let newY = max(0.0, min(1.0 - settings.terminalPreviewH, Double(CGFloat(settings.terminalPreviewY) - val.translation.height / max(1, h))))
                                settings.terminalPreviewX = newX
                                settings.terminalPreviewY = newY
                                previewDragDelta = .zero
                            }
                    )

                // Fake macOS Terminal window (Typed Lyrics)
                FakeTerminalWindowView(state: state, settings: settings)
                    .frame(width: termW, height: termH)
                    .position(x: termOriginX + termW / 2, y: termOriginY + termH / 2)
                    .zIndex(terminalOnTop ? 2 : 1)
                    .gesture(
                        DragGesture()
                            .onChanged { val in
                                guard settings.terminalWindowsDraggable else { return }
                                terminalOnTop = true
                                terminalDragDelta = val.translation
                            }
                            .onEnded { val in
                                guard settings.terminalWindowsDraggable else { return }
                                let newX = max(0.0, min(1.0 - settings.terminalWindowW, Double(CGFloat(settings.terminalWindowX) + val.translation.width / max(1, w))))
                                let newY = max(0.0, min(1.0 - settings.terminalWindowH, Double(CGFloat(settings.terminalWindowY) - val.translation.height / max(1, h))))
                                settings.terminalWindowX = newX
                                settings.terminalWindowY = newY
                                terminalDragDelta = .zero
                            }
                    )
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .onAppear {
            loadCurrentDesktopWallpaper()
        }
    }

    private func loadCurrentDesktopWallpaper() {
        guard desktopWallpaperImage == nil,
              let screen = NSScreen.main ?? NSScreen.screens.first,
              let url = NSWorkspace.shared.desktopImageURL(for: screen),
              let img = NSImage(contentsOf: url) else { return }
        desktopWallpaperImage = img
    }
}
