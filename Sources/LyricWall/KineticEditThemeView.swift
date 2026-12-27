import AppKit
import SwiftUI

// MARK: - Kinetic Edit Style (Apple-Commercial / Motion-Graphic Edit Wallpaper)

struct KineticEditThemeView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    var safeInsets: EdgeInsets

    @State private var storyboard: KineticEditStoryboard? = nil
    @State private var cachedBuildKey: String = ""
    @State private var buildTask: Task<Void, Never>? = nil
    @State private var animatedVideoReady: Bool = false

    var body: some View {
        let animatedURL = settings.preferAnimatedArtwork
            ? state.animatedArtworkURL(preferTall: settings.preferTallAnimatedArtwork)
            : nil

        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !state.isPlaying)) { _ in
            let songTime = currentSongTime()
            let audio = AudioSpectrumMonitor.shared.snapshot()
            let bassEnergy = computeBassEnergy(audio: audio, songTime: songTime)
            let lines = state.lyrics.lines
            let activeIdx = findActiveLineIndex(lines: lines, at: songTime)
            let activeLine: LyricLine? = (activeIdx >= 0 && activeIdx < lines.count) ? lines[activeIdx] : nil
            let activePlan = activeLine.flatMap { storyboard?.linePlans[$0.id] }

            let resolved = resolveActiveScene(
                lines: lines,
                activeIdx: activeIdx,
                activeLine: activeLine,
                activePlan: activePlan,
                songTime: songTime
            )

            let isDarkCanvas = resolveDarkCanvas(for: resolved.scene)
            let accentColor = resolveAccentColor(planHex: resolved.accentHex, isDark: isDarkCanvas)
            let primaryInk: Color = isDarkCanvas ? .white : Color(hex: 0x0B0B0D)
            let secondaryInk: Color = isDarkCanvas ? Color.white.opacity(0.56) : Color(hex: 0x6E6E73)
            let sceneID = resolved.sceneIdentity

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let sidePad = max(36, min(72, w * 0.048))
                let topPad = max(28, safeInsets.top + 8)
                let bottomPad = max(28, safeInsets.bottom + 8)

                ZStack {
                    // 1. Continuous Zero-Tear Studio Canvas Backdrop (silky Light <-> Dark crossfade)
                    kineticStudioBackdrop(isDark: isDarkCanvas, scene: resolved.scene, size: geo.size)
                        .animation(.easeInOut(duration: 0.42), value: isDarkCanvas)

                    // 2. Active Motion-Graphic Scene Stage (parent ZStack drives simultaneous insertion + removal!)
                    ZStack {
                        sceneStageView(
                            scene: resolved.scene,
                            activeLine: activeLine,
                            activeIdx: activeIdx,
                            lines: lines,
                            timedWords: resolved.timedWords,
                            wordEmojis: resolved.wordEmojis,
                            accentColor: accentColor,
                            primaryInk: primaryInk,
                            secondaryInk: secondaryInk,
                            isDarkCanvas: isDarkCanvas,
                            songTime: songTime,
                            bassEnergy: bassEnergy,
                            audioLevels: audio.bands,
                            hasLiveAudio: audio.hasLiveAudio,
                            animatedURL: animatedURL,
                            stageSize: CGSize(width: w - sidePad * 2, height: h - topPad - bottomPad)
                        )
                        .padding(.top, topPad)
                        .padding(.bottom, bottomPad)
                        .padding(.horizontal, sidePad)
                        .id(sceneID)
                        .transition(.kineticMotionBlur)
                    }
                    .animation(.spring(response: 0.48, dampingFraction: 0.86, blendDuration: 0.14), value: sceneID)

                    // 3. Subtle Bottom-Right Watermark Pill
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            HStack(spacing: 5) {
                                Image(systemName: "film.stack.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(accentColor)
                                Text("LyricWall · Kinetic Edit")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(secondaryInk)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(isDarkCanvas ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                            )
                        }
                        .padding(.trailing, max(24, sidePad * 0.6))
                        .padding(.bottom, max(16, safeInsets.bottom - 4))
                    }
                    .allowsHitTesting(false)

                    // 4. Idle Dim Overlay When Paused
                    if !state.isPlaying && settings.idleBehavior == .dim {
                        Color.black.opacity(isDarkCanvas ? 0.28 : 0.16)
                            .animation(.easeInOut(duration: 0.45), value: state.isPlaying)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: w, height: h)
                .clipped()
            }
        }
        .ignoresSafeArea()
        .onAppear {
            rebuildStoryboardIfNeeded()
            if state.isPlaying {
                AudioSpectrumMonitor.shared.start()
            }
        }
        .onDisappear {
            buildTask?.cancel()
            AudioSpectrumMonitor.shared.stop()
        }
        .onChange(of: state.lyrics.trackKey) { _, _ in
            rebuildStoryboardIfNeeded()
        }
        .onChange(of: state.lyrics.lines.count) { _, _ in
            rebuildStoryboardIfNeeded()
        }
        .onChange(of: settings.kineticShowContextualScenes) { _, _ in
            rebuildStoryboardIfNeeded()
        }
        .onChange(of: state.isPlaying) { _, playing in
            if playing {
                AudioSpectrumMonitor.shared.start()
            } else {
                AudioSpectrumMonitor.shared.stop()
            }
        }
        .onChange(of: animatedURL) { _, newValue in
            if newValue == nil {
                animatedVideoReady = false
            }
        }
    }

    // MARK: - Storyboard Pre-Computation (Off Main Thread)

    private func rebuildStoryboardIfNeeded() {
        let key = "\(state.lyrics.trackKey)|\(state.lyrics.lines.count)|\(settings.kineticShowContextualScenes)"
        guard key != cachedBuildKey else { return }
        cachedBuildKey = key

        let lines = state.lyrics.lines
        let track = state.currentTrack
        let allowContextual = settings.kineticShowContextualScenes

        buildTask?.cancel()
        buildTask = Task.detached(priority: .userInitiated) {
            let built = KineticEditDirector.buildStoryboard(
                lines: lines,
                track: track,
                allowContextualScenes: allowContextual
            )
            if Task.isCancelled { return }
            await MainActor.run {
                self.storyboard = built
            }
        }
    }

    // MARK: - Scene Resolution & Timing Helpers

    private struct ResolvedScene {
        let scene: KineticSceneKind
        let sceneIdentity: String
        let timedWords: [LyricTimedWord]
        let wordEmojis: [LyricWordEmoji]
        let accentHex: UInt32
    }

    private func resolveActiveScene(
        lines: [LyricLine],
        activeIdx: Int,
        activeLine: LyricLine?,
        activePlan: KineticScenePlan?,
        songTime: TimeInterval
    ) -> ResolvedScene {
        guard !lines.isEmpty else {
            return ResolvedScene(
                scene: .titleIntro,
                sceneIdentity: "titleIntro-empty",
                timedWords: [],
                wordEmojis: [],
                accentHex: KineticEditDirector.appleGreen
            )
        }

        // Before first lyric line starts -> Signature Title Intro Card (Video 2 00:00)
        if activeIdx < 0 || songTime < lines[0].startTime - 0.15 {
            return ResolvedScene(
                scene: .titleIntro,
                sceneIdentity: "titleIntro-start",
                timedWords: [],
                wordEmojis: [],
                accentHex: KineticEditDirector.appleBlue
            )
        }

        guard let line = activeLine else {
            return ResolvedScene(
                scene: .titleIntro,
                sceneIdentity: "titleIntro-fallback",
                timedWords: [],
                wordEmojis: [],
                accentHex: KineticEditDirector.appleGreen
            )
        }

        // Check instrumental gap after this line ends
        let gapAfterEnd = songTime - line.endTime
        let nextStart = (activeIdx + 1 < lines.count) ? lines[activeIdx + 1].startTime : (state.currentTrack?.duration ?? (line.endTime + 12))
        let totalInstrumentalGap = nextStart - line.endTime

        if totalInstrumentalGap > 5.5 && gapAfterEnd > 1.2 {
            // Long instrumental bridge / outro -> Studio Speakers & Title Intro
            if gapAfterEnd > 4.5 {
                return ResolvedScene(
                    scene: .titleIntro,
                    sceneIdentity: "titleIntro-outro-\(line.id)",
                    timedWords: [],
                    wordEmojis: [],
                    accentHex: KineticEditDirector.appleGreen
                )
            } else {
                return ResolvedScene(
                    scene: .studioSpeakers(closeUp: false, showHangup: false),
                    sceneIdentity: "speakers-gap-\(line.id)",
                    timedWords: [],
                    wordEmojis: [],
                    accentHex: KineticEditDirector.appleGreen
                )
            }
        }

        if let plan = activePlan {
            // Keep continuous multi-line stages mounted so chrome stays rock-steady while content flows!
            let identity: String
            switch plan.scene {
            case .darkMusicPlayerSplit(let runGroupID):
                identity = "darkSplit-group-\(runGroupID)"
            case .imessageFullScreen(let contact, _, _):
                identity = "imessage-thread-\(contact)"
            case .iphoneCallPill(let caller, _, _):
                identity = "callPill-\(caller)"
            case .studioSpeakers(let closeUp, _):
                identity = "speakers-\(closeUp ? "close" : "wide")"
            default:
                identity = "line-\(line.id)-\(plan.scene.sceneGroupKey)"
            }
            return ResolvedScene(
                scene: plan.scene,
                sceneIdentity: identity,
                timedWords: plan.timedWords,
                wordEmojis: plan.wordEmojis,
                accentHex: plan.accentHex
            )
        }

        // Instant fallback while Task.detached storyboard finishes (<25ms)
        let fallbackWords = LyricContextEngine.wordTimings(for: line)
        return ResolvedScene(
            scene: .kineticWordPop(
                accentWordIndex: max(0, fallbackWords.count - 1),
                accentHex: KineticEditDirector.appleGreen,
                stacked: fallbackWords.count >= 4,
                trailingEmoji: nil
            ),
            sceneIdentity: "fallback-\(line.id)",
            timedWords: fallbackWords,
            wordEmojis: [],
            accentHex: KineticEditDirector.appleGreen
        )
    }

    private func resolveDarkCanvas(for scene: KineticSceneKind) -> Bool {
        switch settings.kineticColorMode {
        case .autoCuts:
            return scene.prefersDarkCanvas
        case .studioLight:
            return false
        case .studioDark:
            return true
        }
    }

    private func resolveAccentColor(planHex: UInt32, isDark: Bool) -> Color {
        switch settings.kineticAccentMode {
        case .appleClassic:
            return Color(hex: planHex)
        case .albumAdaptive:
            let base = state.palette.accent
            if isDark {
                return base.swiftUIColor
            } else {
                return base.darkened(by: 0.85).swiftUIColor
            }
        }
    }

    private func currentSongTime() -> TimeInterval {
        let base: TimeInterval
        if state.isPlaying {
            let elapsed = CACurrentMediaTime() - state.anchorTime
            base = max(0, state.anchorPosition + elapsed)
        } else {
            base = max(0, state.anchorPosition)
        }
        return base + settings.lyricsOffset
    }

    private func findActiveLineIndex(lines: [LyricLine], at time: TimeInterval) -> Int {
        guard !lines.isEmpty else { return -1 }
        var lo = 0
        var hi = lines.count - 1
        var result = -1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].startTime <= time + 0.06 {
                result = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return result
    }

    private func computeBassEnergy(audio: (bands: [Float], hasLiveAudio: Bool), songTime: TimeInterval) -> Double {
        guard settings.kineticBeatPulse else { return 0.0 }
        if audio.hasLiveAudio && audio.bands.count >= 4 {
            let lowAvg = Double(audio.bands[0] + audio.bands[1] + audio.bands[2] + audio.bands[3]) / 4.0
            return min(1.0, max(0.0, lowAvg * 1.35))
        }
        guard state.isPlaying else { return 0.0 }
        // Crisp 120-BPM synthetic rhythmic pulse fallback when live audio tap isn't active
        let beat = pow(max(0.0, sin(songTime * .pi * 2.0)), 4.0)
        return beat * 0.42
    }

    // MARK: - Studio Backdrop (Permanent Dual-Layer for Silky Zero-Tear Crossfade)

    private func kineticStudioBackdrop(isDark: Bool, scene: KineticSceneKind, size: CGSize) -> some View {
        let maxDim = max(size.width, size.height)
        return ZStack {
            // Studio Light layer
            ZStack {
                Color(hex: 0xF7F7F9)
                RadialGradient(
                    colors: [
                        Color.white,
                        Color(hex: 0xF2F2F6)
                    ],
                    center: .center,
                    startRadius: 60,
                    endRadius: maxDim * 0.78
                )
            }

            // Studio Dark layer smoothly crossfading over light
            ZStack {
                Color(hex: 0x0D0D0F)
                RadialGradient(
                    colors: [
                        Color(hex: 0x1A1A1F).opacity(0.85),
                        Color(hex: 0x0A0A0C)
                    ],
                    center: .center,
                    startRadius: 40,
                    endRadius: maxDim * 0.72
                )
            }
            .opacity(isDark ? 1.0 : 0.0)
        }
    }

    // MARK: - 12 Scene Dispatcher

    @ViewBuilder
    private func sceneStageView(
        scene: KineticSceneKind,
        activeLine: LyricLine?,
        activeIdx: Int,
        lines: [LyricLine],
        timedWords: [LyricTimedWord],
        wordEmojis: [LyricWordEmoji],
        accentColor: Color,
        primaryInk: Color,
        secondaryInk: Color,
        isDarkCanvas: Bool,
        songTime: TimeInterval,
        bassEnergy: Double,
        audioLevels: [Float],
        hasLiveAudio: Bool,
        animatedURL: URL?,
        stageSize: CGSize
    ) -> some View {
        let fontScale = CGFloat(settings.fontScale)
        let prevLineText: String? = (activeIdx > 0 && activeIdx < lines.count)
            ? lines[activeIdx - 1].text.trimmingCharacters(in: .whitespacesAndNewlines)
            : nil

        switch scene {
        case .titleIntro:
            KineticTitleIntroScene(
                track: state.currentTrack,
                artwork: state.artworkImage,
                animatedURL: animatedURL,
                animatedVideoReady: $animatedVideoReady,
                isPlaying: state.isPlaying,
                isDarkCanvas: isDarkCanvas,
                primaryInk: primaryInk,
                secondaryInk: secondaryInk,
                bassEnergy: bassEnergy,
                audioLevels: audioLevels,
                hasLiveAudio: hasLiveAudio,
                songTime: songTime,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .kineticWordPop(let accentWordIndex, _, let stacked, let trailingEmoji):
            KineticWordPopScene(
                words: timedWords,
                wordEmojis: wordEmojis,
                accentWordIndex: accentWordIndex,
                accentColor: accentColor,
                primaryInk: primaryInk,
                secondaryInk: secondaryInk,
                isDarkCanvas: isDarkCanvas,
                stacked: stacked,
                trailingEmoji: trailingEmoji,
                ghostPrevLine: prevLineText,
                songTime: songTime,
                bassEnergy: bassEnergy,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .typewriterCursor(_, let glitchStutter):
            KineticTypewriterCursorScene(
                words: timedWords,
                lineStart: activeLine?.startTime ?? songTime,
                lineEnd: activeLine?.endTime ?? (songTime + 2.5),
                primaryInk: primaryInk,
                cursorColor: Color(hex: KineticEditDirector.appleBlue),
                isDarkCanvas: isDarkCanvas,
                glitchStutter: glitchStutter,
                songTime: songTime,
                bassEnergy: bassEnergy,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .iphoneCallPill(let caller, let direction, let subtitle):
            KineticIPhoneCallPillScene(
                caller: caller,
                direction: direction,
                subtitle: subtitle,
                words: timedWords,
                accentColor: accentColor,
                isDarkCanvas: isDarkCanvas,
                primaryInk: primaryInk,
                secondaryInk: secondaryInk,
                songTime: songTime,
                bassEnergy: bassEnergy,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .imessageFullScreen(let contact, let bubbles, let showTapback):
            KineticIMessageFullScreenScene(
                contact: contact,
                bubbles: bubbles,
                showTapback: showTapback,
                lineStart: activeLine?.startTime ?? songTime,
                lineEnd: activeLine?.endTime ?? (songTime + 3.0),
                fallbackLineText: activeLine?.text ?? "",
                isDarkCanvas: isDarkCanvas,
                accentColor: accentColor,
                songTime: songTime,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .floatingChatBubble(let isOutgoing):
            KineticFloatingChatBubbleScene(
                words: timedWords,
                isOutgoing: isOutgoing,
                accentColor: isOutgoing ? Color(hex: KineticEditDirector.appleBlue) : Color(hex: KineticEditDirector.appleGreen),
                songTime: songTime,
                bassEnergy: bassEnergy,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .calendarFlip(let fromWD, let fromDay, let toWD, let toDay, let ghostLine):
            KineticCalendarFlipScene(
                fromWeekday: fromWD,
                fromDay: fromDay,
                toWeekday: toWD,
                toDay: toDay,
                ghostLine: ghostLine,
                words: timedWords,
                lineStart: activeLine?.startTime ?? songTime,
                lineEnd: activeLine?.endTime ?? (songTime + 2.6),
                accentColor: accentColor,
                primaryInk: primaryInk,
                secondaryInk: secondaryInk,
                isDarkCanvas: isDarkCanvas,
                songTime: songTime,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .heartBreakPop(let isHeartbreak):
            KineticHeartBreakPopScene(
                words: timedWords,
                isHeartbreak: isHeartbreak,
                lineStart: activeLine?.startTime ?? songTime,
                lineEnd: activeLine?.endTime ?? (songTime + 2.6),
                primaryInk: primaryInk,
                songTime: songTime,
                bassEnergy: bassEnergy,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .studioSpeakers(let closeUp, let showHangup):
            KineticStudioSpeakersScene(
                closeUp: closeUp,
                showHangup: showHangup,
                track: state.currentTrack,
                artwork: state.artworkImage,
                words: timedWords,
                accentColor: Color(hex: 0x30D158),
                primaryInk: primaryInk,
                isDarkCanvas: isDarkCanvas,
                songTime: songTime,
                bassEnergy: bassEnergy,
                audioLevels: audioLevels,
                hasLiveAudio: hasLiveAudio,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .darkMusicPlayerSplit:
            KineticDarkMusicPlayerSplitScene(
                track: state.currentTrack,
                artwork: state.artworkImage,
                animatedURL: animatedURL,
                animatedVideoReady: $animatedVideoReady,
                isPlaying: state.isPlaying,
                lines: lines,
                activeIdx: activeIdx,
                wordEmojis: wordEmojis,
                isDarkCanvas: isDarkCanvas,
                primaryInk: primaryInk,
                secondaryInk: secondaryInk,
                songTime: songTime,
                bassEnergy: bassEnergy,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .artworkFullBleedOverlay:
            KineticArtworkFullBleedOverlayScene(
                artwork: state.artworkImage,
                animatedURL: animatedURL,
                animatedVideoReady: $animatedVideoReady,
                palette: state.palette,
                isPlaying: state.isPlaying,
                words: timedWords,
                wordEmojis: wordEmojis,
                accentColor: accentColor,
                songTime: songTime,
                bassEnergy: bassEnergy,
                fontScale: fontScale,
                stageSize: stageSize
            )

        case .contextualHeroSplit(let category, let widget, let heroEmoji, let heroSymbol, let heroAccentHex, let badge, let headline, let detail):
            KineticContextualHeroSplitScene(
                category: category,
                widget: widget,
                heroEmoji: heroEmoji,
                heroSymbol: heroSymbol,
                heroAccent: settings.kineticAccentMode == .albumAdaptive ? accentColor : Color(hex: heroAccentHex),
                badge: badge,
                headline: headline,
                detail: detail,
                words: timedWords,
                wordEmojis: wordEmojis,
                lineStart: activeLine?.startTime ?? songTime,
                lineEnd: activeLine?.endTime ?? (songTime + 3.0),
                artwork: state.artworkImage,
                primaryInk: primaryInk,
                secondaryInk: secondaryInk,
                isDarkCanvas: isDarkCanvas,
                songTime: songTime,
                bassEnergy: bassEnergy,
                audioLevels: audioLevels,
                hasLiveAudio: hasLiveAudio,
                fontScale: fontScale,
                stageSize: stageSize
            )
        }
    }
}

// MARK: - Scene 1: Title Intro Card (Album Art + 3D Metallic 5-Bar Waveform + Title & Artist)

private struct KineticTitleIntroScene: View {
    let track: TrackInfo?
    let artwork: NSImage?
    let animatedURL: URL?
    @Binding var animatedVideoReady: Bool
    let isPlaying: Bool
    let isDarkCanvas: Bool
    let primaryInk: Color
    let secondaryInk: Color
    let bassEnergy: Double
    let audioLevels: [Float]
    let hasLiveAudio: Bool
    let songTime: TimeInterval
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let artDim = min(stageSize.height * 0.48, stageSize.width * 0.28, 340)
        let titleSize = max(34, min(68, stageSize.width * 0.044)) * fontScale
        let artistSize = max(22, min(44, stageSize.width * 0.028)) * fontScale

        HStack(spacing: max(32, stageSize.width * 0.042)) {
            // Rounded square album artwork with studio drop shadow
            ZStack {
                if let img = artwork {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(
                        colors: [Color(hex: 0x2C2C2E), Color(hex: 0x1C1C1E)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: artDim * 0.34, weight: .bold))
                        .foregroundColor(.white.opacity(0.6))
                }

                if let url = animatedURL {
                    LoopingVideoRepresentable(url: url, shouldPlay: isPlaying) { ready in
                        animatedVideoReady = ready
                    }
                    .opacity(animatedVideoReady ? 1 : 0)
                }
            }
            .frame(width: artDim, height: artDim)
            .clipShape(RoundedRectangle(cornerRadius: max(20, artDim * 0.11), style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: max(20, artDim * 0.11), style: .continuous)
                    .strokeBorder(isDarkCanvas ? Color.white.opacity(0.14) : Color.black.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.18), radius: 34, y: 18)
            .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.024)

            // Right editorial metadata stack + 3D metallic 5-bar waveform
            VStack(alignment: .leading, spacing: 14) {
                KineticMetallicWaveformView(
                    audioLevels: audioLevels,
                    hasLiveAudio: hasLiveAudio,
                    isPlaying: isPlaying,
                    songTime: songTime,
                    isDark: isDarkCanvas,
                    barHeightMax: max(46, artDim * 0.24)
                )
                .padding(.bottom, 4)

                Text(track?.title ?? "LyricWall")
                    .font(.system(size: titleSize, weight: .heavy))
                    .tracking(-titleSize * 0.035)
                    .foregroundColor(primaryInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.68)

                Text(track?.artist ?? "Now Playing")
                    .font(.system(size: artistSize, weight: .medium))
                    .tracking(-artistSize * 0.02)
                    .foregroundColor(secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: stageSize.width * 0.52, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 3D Sculpted Metallic 5-Bar Waveform (Signature Video 2 Visual)

private struct KineticMetallicWaveformView: View {
    let audioLevels: [Float]
    let hasLiveAudio: Bool
    let isPlaying: Bool
    let songTime: TimeInterval
    let isDark: Bool
    let barHeightMax: CGFloat

    private let baseProfile: [CGFloat] = [0.44, 0.86, 1.0, 0.72, 0.48]

    var body: some View {
        HStack(alignment: .center, spacing: max(7, barHeightMax * 0.16)) {
            ForEach(0..<5, id: \.self) { idx in
                let level = barLevel(index: idx)
                let h = max(14, barHeightMax * level)
                let w = max(9, barHeightMax * 0.21)

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            stops: isDark
                                ? [
                                    .init(color: Color(hex: 0xF5F6FA), location: 0.0),
                                    .init(color: Color(hex: 0xA8AEBA), location: 0.38),
                                    .init(color: Color(hex: 0xE1E4EC), location: 0.65),
                                    .init(color: Color(hex: 0x676D78), location: 1.0)
                                ]
                                : [
                                    .init(color: Color(hex: 0xECEEF2), location: 0.0),
                                    .init(color: Color(hex: 0xB4BAC4), location: 0.42),
                                    .init(color: Color(hex: 0xFFFFFF), location: 0.68),
                                    .init(color: Color(hex: 0x8C929D), location: 1.0)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(isDark ? 0.35 : 0.85), lineWidth: 0.9)
                    )
                    .shadow(color: Color.black.opacity(isDark ? 0.5 : 0.16), radius: 7, y: 4)
                    .frame(width: w, height: h)
            }
        }
        .frame(height: barHeightMax, alignment: .center)
    }

    private func barLevel(index: Int) -> CGFloat {
        let base = baseProfile[index]
        guard isPlaying else { return base * 0.55 }
        if hasLiveAudio && audioLevels.count >= 12 {
            let bandIndices = [1, 3, 5, 8, 11]
            let raw = CGFloat(audioLevels[bandIndices[index]])
            return min(1.0, max(0.28, base * 0.45 + raw * 0.78))
        }
        let wave = 0.5 + 0.5 * sin(songTime * 6.2 + Double(index) * 1.15)
        return min(1.0, max(0.30, base * (0.52 + 0.48 * CGFloat(wave))))
    }
}

// MARK: - Scene 2: Kinetic Word-Pop (Video 1 Heavy Editorial Typography)

private struct KineticWordPopScene: View {
    let words: [LyricTimedWord]
    let wordEmojis: [LyricWordEmoji]
    let accentWordIndex: Int
    let accentColor: Color
    let primaryInk: Color
    let secondaryInk: Color
    let isDarkCanvas: Bool
    let stacked: Bool
    let trailingEmoji: String?
    let ghostPrevLine: String?
    let songTime: TimeInterval
    let bassEnergy: Double
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let totalChars = words.reduce(0) { $0 + $1.text.count + 1 }
        let baseSize: CGFloat = {
            if totalChars <= 14 { return min(108, stageSize.width * 0.088) }
            if totalChars <= 24 { return min(92, stageSize.width * 0.072) }
            if totalChars <= 38 { return min(76, stageSize.width * 0.058) }
            return min(62, stageSize.width * 0.048)
        }()
        let fontSize = max(36, baseSize * fontScale)

        VStack(spacing: 16) {
            if let ghost = ghostPrevLine, !ghost.isEmpty, ghost.count <= 34, !stacked {
                Text(ghost)
                    .font(.system(size: max(22, fontSize * 0.40), weight: .bold))
                    .tracking(-fontSize * 0.015)
                    .foregroundColor(secondaryInk.opacity(0.24))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            if stacked && words.count >= 3 {
                let splitIdx = max(1, min(words.count - 1, (words.count + 1) / 2))
                let topSlice = Array(words[0..<splitIdx])
                let bottomSlice = Array(words[splitIdx..<words.count])

                VStack(spacing: -fontSize * 0.06) {
                    wordRow(words: topSlice, indexOffset: 0, fontSize: fontSize, showEmojiAtEnd: false)
                    wordRow(words: bottomSlice, indexOffset: splitIdx, fontSize: fontSize, showEmojiAtEnd: true)
                }
            } else {
                KineticCenteredFlowLayout(
                    horizontalSpacing: max(12, fontSize * 0.24),
                    verticalSpacing: max(4, fontSize * 0.06)
                ) {
                    ForEach(Array(words.enumerated()), id: \.offset) { idx, word in
                        kineticWordToken(
                            word: word,
                            index: idx,
                            fontSize: fontSize,
                            isLast: idx == words.count - 1
                        )
                    }
                }
                .frame(maxWidth: stageSize.width * 0.88)
            }
        }
        .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.016)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wordRow(words: [LyricTimedWord], indexOffset: Int, fontSize: CGFloat, showEmojiAtEnd: Bool) -> some View {
        KineticCenteredFlowLayout(
            horizontalSpacing: max(12, fontSize * 0.24),
            verticalSpacing: 2
        ) {
            ForEach(Array(words.enumerated()), id: \.offset) { localIdx, word in
                let globalIdx = indexOffset + localIdx
                kineticWordToken(
                    word: word,
                    index: globalIdx,
                    fontSize: fontSize,
                    isLast: showEmojiAtEnd && localIdx == words.count - 1
                )
            }
        }
        .frame(maxWidth: stageSize.width * 0.86)
    }

    @ViewBuilder
    private func kineticWordToken(word: LyricTimedWord, index: Int, fontSize: CGFloat, isLast: Bool) -> some View {
        let revealed = songTime >= word.start - 0.05
        let isCurrent = songTime >= word.start - 0.05 && songTime <= word.end + 0.06
        let isAccent = index == accentWordIndex
        let colorMatch = LyricColorWordResolver.resolve(word: word.text, isDarkBackground: isDarkCanvas)
        let wordColor = colorMatch.map { Color(hex: $0.hex) } ?? (isAccent ? accentColor : primaryInk)
        let haloColor: Color = {
            if let halo = colorMatch?.contrastShadowHex {
                return Color(hex: halo).opacity(colorMatch?.contrastShadowOpacity ?? 0.5)
            }
            return .clear
        }()
        let inlineEmoji: String? = wordEmojis.first(where: { $0.wordIndex == index })?.emoji
            ?? (isLast && wordEmojis.isEmpty ? trailingEmoji : nil)

        HStack(spacing: 10) {
            Text(word.text)
                .font(.system(size: fontSize, weight: .heavy))
                .tracking(-fontSize * 0.042)
                .foregroundColor(wordColor)
                .shadow(color: haloColor, radius: haloColor == .clear ? 0 : 7)
                .scaleEffect(revealed ? (isCurrent ? 1.035 : 1.0) : 0.86, anchor: .bottom)
                .offset(y: revealed ? 0 : 18)
                .blur(radius: revealed ? 0 : 5)
                .opacity(revealed ? 1.0 : 0.0)
                .animation(.spring(response: 0.36, dampingFraction: 0.80), value: revealed)
                .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isCurrent)

            if let emoji = inlineEmoji, revealed {
                Text(emoji)
                    .font(.system(size: fontSize * 0.82))
                    .offset(y: isCurrent ? -fontSize * 0.14 : -fontSize * 0.04)
                    .scaleEffect(isCurrent ? 1.14 : 1.0)
                    .rotationEffect(.degrees(isCurrent ? 8 : -2))
                    .transition(.scale(scale: 0.25).combined(with: .opacity))
                    .animation(.spring(response: 0.36, dampingFraction: 0.58), value: revealed)
                    .animation(.spring(response: 0.28, dampingFraction: 0.65), value: isCurrent)
            }
        }
    }
}

// MARK: - Scene 3: Typewriter Blue Cursor `|` (Video 2 Iconic Light & Dark Cuts)

private struct KineticTypewriterCursorScene: View {
    let words: [LyricTimedWord]
    let lineStart: TimeInterval
    let lineEnd: TimeInterval
    let primaryInk: Color
    let cursorColor: Color
    let isDarkCanvas: Bool
    let glitchStutter: Bool
    let songTime: TimeInterval
    let bassEnergy: Double
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let fullText = words.map(\.text).joined(separator: " ")
        let typed = typedSubstring(fullText: fullText)
        let charCount = max(1, fullText.count)

        let baseSize: CGFloat = {
            if charCount <= 12 { return min(116, stageSize.width * 0.095) }
            if charCount <= 22 { return min(92, stageSize.width * 0.074) }
            if charCount <= 36 { return min(72, stageSize.width * 0.056) }
            return min(56, stageSize.width * 0.045)
        }()
        let fontSize = max(34, baseSize * fontScale)

        // Subtle kinetic stutter punch when hyphenated stutters ("Ca-ca-ca-can't") type in!
        let stutterKick: CGFloat = {
            guard glitchStutter, !typed.isEmpty else { return 0 }
            let phase = (typed.count % 2 == 0) ? 1.0 : -1.0
            return CGFloat(phase) * (typed.count < fullText.count ? 3.5 : 0)
        }()

        // Iconic iOS vertical rounded blue text-insertion caret
        let caretBlink: Double = (typed.count < fullText.count) ? 1.0 : (sin(songTime * 6.5) > -0.25 ? 1.0 : 0.22)

        HStack(alignment: .center, spacing: 4) {
            styledTypedText(typed: typed)
                .font(.system(size: fontSize, weight: .heavy))
                .tracking(-fontSize * 0.038)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.65)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(cursorColor)
                .frame(width: max(6, fontSize * 0.075), height: fontSize * 1.08)
                .shadow(color: cursorColor.opacity(0.45), radius: 10)
                .opacity(caretBlink)
        }
        .offset(x: stutterKick)
        .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.022 + (glitchStutter && typed.count < fullText.count ? 0.02 : 0))
        .frame(maxWidth: stageSize.width * 0.90, maxHeight: .infinity)
    }

    private func typedSubstring(fullText: String) -> String {
        guard !fullText.isEmpty else { return "" }
        guard !words.isEmpty else {
            let dur = max(0.35, lineEnd - lineStart)
            let p = min(1.0, max(0.0, (songTime - lineStart) / (dur * 0.82)))
            let count = max(1, Int((Double(fullText.count) * p).rounded(.up)))
            return String(fullText.prefix(min(fullText.count, count)))
        }

        // Character-accurate reveal synced smoothly to each word's exact start/end timestamp!
        var parts: [String] = []
        for word in words {
            if songTime < word.start - 0.03 {
                break
            } else if songTime >= word.end - 0.02 {
                parts.append(word.text)
            } else {
                let dur = max(0.10, word.end - word.start)
                let p = min(1.0, max(0.15, (songTime - word.start) / (dur * 0.86)))
                let chars = max(1, Int((Double(word.text.count) * p).rounded(.up)))
                parts.append(String(word.text.prefix(min(word.text.count, chars))))
                break
            }
        }

        if parts.isEmpty {
            return String(fullText.prefix(1))
        }
        return parts.joined(separator: " ")
    }

    private func styledTypedText(typed: String) -> Text {
        guard !typed.isEmpty else { return Text(" ").foregroundColor(primaryInk) }
        let pieces = typed.split(separator: " ", omittingEmptySubsequences: false)
        var result = Text("")
        for (idx, piece) in pieces.enumerated() {
            let wordStr = String(piece)
            let match = LyricColorWordResolver.resolve(word: wordStr, isDarkBackground: isDarkCanvas)
            let tokenColor = match.map { Color(hex: $0.hex) } ?? primaryInk
            if idx > 0 {
                result = result + Text(" ").foregroundColor(primaryInk)
            }
            result = result + Text(wordStr).foregroundColor(tokenColor)
        }
        return result
    }
}

// MARK: - Scene 4: Floating Studio iPhone Call Pill (Video 1: `iPhone · call me up?`)

private struct KineticIPhoneCallPillScene: View {
    let caller: String
    let direction: PhoneCallDirection
    let subtitle: String
    let words: [LyricTimedWord]
    let accentColor: Color
    let isDarkCanvas: Bool
    let primaryInk: Color
    let secondaryInk: Color
    let songTime: TimeInterval
    let bassEnergy: Double
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let ringColor = direction == .missed ? Color(hex: 0xFF3B30) : (direction == .outgoing ? Color(hex: 0x007AFF) : Color(hex: 0x34C759))
        let pillWidth = min(stageSize.width * 0.84, 780)
        let wordSize = max(24, min(42, stageSize.width * 0.030)) * fontScale
        let pulsePhase = (songTime * 0.85).truncatingRemainder(dividingBy: 1.0)

        ZStack {
            // Soft concentric studio green/blue/red radar rings radiating behind the pill (Video 1!)
            ForEach(0..<3, id: \.self) { ringIdx in
                let localPhase = (pulsePhase + Double(ringIdx) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let scale = 0.72 + localPhase * 0.85
                let alpha = (1.0 - localPhase) * (isDarkCanvas ? 0.24 : 0.17)

                Capsule(style: .continuous)
                    .stroke(ringColor.opacity(alpha), lineWidth: 2.2)
                    .frame(width: pillWidth * 0.88, height: 118)
                    .scaleEffect(scale)
            }

            // Floating studio-white iPhone Call Pill
            HStack(spacing: 22) {
                // Mini iPhone hardware illustration (Video 1 left side!)
                miniIPhoneIcon(accent: ringColor)

                // Caller label + live kinetic lyric words inside the pill
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(caller)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(secondaryInk)
                            .lineLimit(1)

                        Text(directionLabel)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(ringColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(ringColor.opacity(0.14))
                            .clipShape(Capsule())
                    }

                    // Live revealed words with the last/key word glowing in Apple Green/Blue/Red!
                    HStack(spacing: 7) {
                        let displayWords = Array(words.prefix(7))
                        ForEach(Array(displayWords.enumerated()), id: \.offset) { idx, w in
                            let revealed = songTime >= w.start - 0.06
                            let isAccentWord = idx == displayWords.count - 1 || w.lower.contains("call") || w.lower.contains("phone") || w.lower.contains("ring")
                            let colorMatch = LyricColorWordResolver.resolve(word: w.text, isDarkBackground: isDarkCanvas)

                            Text(w.text)
                                .font(.system(size: wordSize, weight: .heavy))
                                .tracking(-wordSize * 0.03)
                                .foregroundColor(colorMatch.map { Color(hex: $0.hex) } ?? (isAccentWord ? ringColor : primaryInk))
                                .opacity(revealed ? 1.0 : 0.14)
                                .scaleEffect(revealed ? 1.0 : 0.90)
                                .animation(.spring(response: 0.24, dampingFraction: 0.76), value: revealed)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                }

                Spacer(minLength: 10)

                // Glossy iOS Red Decline + Pulsing Green Accept buttons
                HStack(spacing: 14) {
                    Circle()
                        .fill(Color(hex: 0xFF3B30).gradient)
                        .frame(width: 58, height: 58)
                        .overlay(
                            Image(systemName: "phone.down.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                        )
                        .shadow(color: Color(hex: 0xFF3B30).opacity(0.32), radius: 10, y: 4)

                    Circle()
                        .fill(Color(hex: 0x34C759).gradient)
                        .frame(width: 58, height: 58)
                        .overlay(
                            Image(systemName: direction == .outgoing ? "phone.arrow.up.right.fill" : "phone.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                        )
                        .scaleEffect(1.0 + CGFloat(sin(songTime * 7.5)) * 0.05 + CGFloat(bassEnergy) * 0.04)
                        .shadow(color: Color(hex: 0x34C759).opacity(0.42), radius: 14, y: 4)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .frame(maxWidth: pillWidth)
            .background(
                Capsule(style: .continuous)
                    .fill(isDarkCanvas ? Color(hex: 0x1C1C1F) : Color.white)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isDarkCanvas ? Color.white.opacity(0.12) : Color.black.opacity(0.05), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.14), radius: 38, y: 20)
            .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.015)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var directionLabel: String {
        switch direction {
        case .incoming: return "INCOMING"
        case .outgoing: return "CALLING"
        case .missed: return "MISSED"
        }
    }

    private func miniIPhoneIcon(accent: Color) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(hex: 0x1C1C1E))
                .frame(width: 42, height: 68)
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.88), Color(hex: 0x0A84FF).opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .padding(3)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
                )

            Capsule()
                .fill(Color.black)
                .frame(width: 14, height: 4)
                .padding(.top, 6)
        }
        .shadow(color: Color.black.opacity(0.22), radius: 8, y: 4)
    }
}

// MARK: - Scene 5: Full-Screen Crisp iOS Messages UI (Video 1 Messages Scene + ❤️ Tapback)

private struct KineticIMessageFullScreenScene: View {
    let contact: String
    let bubbles: [ChatBubbleItem]
    let showTapback: Bool
    let lineStart: TimeInterval
    let lineEnd: TimeInterval
    let fallbackLineText: String
    let isDarkCanvas: Bool
    let accentColor: Color
    let songTime: TimeInterval
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let elapsed = max(0, songTime - lineStart)
        let lineDur = max(0.8, lineEnd - lineStart)
        let progress = min(1.0, elapsed / lineDur)

        let effectiveBubbles: [ChatBubbleItem] = bubbles.isEmpty
            ? [ChatBubbleItem(id: "fallback", text: fallbackLineText, direction: .incoming, staggerDelay: 0, isNewOnThisLine: true)]
            : Array(bubbles.suffix(4))

        let visibleBubbles = effectiveBubbles.filter { elapsed >= $0.staggerDelay - 0.04 }
        let hasPendingBubble = visibleBubbles.count < effectiveBubbles.count
        let tapbackPopped = showTapback && progress >= 0.48 && !visibleBubbles.isEmpty
        let cardWidth = min(stageSize.width * 0.76, 740)
        let bubbleFontSize = max(21, min(31, stageSize.width * 0.023)) * fontScale

        VStack(spacing: 0) {
            // Top iOS Navigation Bar (<  Avatar + Contact >  FaceTime)
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Messages")
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(Color(hex: 0x007AFF))

                Spacer()

                VStack(spacing: 5) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0xA0A5B1), Color(hex: 0x7A808D)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 48, height: 48)
                        Text(avatarInitial(contact))
                            .font(.system(size: 21, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    HStack(spacing: 3) {
                        Text(contact)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(isDarkCanvas ? .white : Color(hex: 0x111113))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                Image(systemName: "video")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundColor(Color(hex: 0x007AFF))
                    .frame(width: 96, alignment: .trailing)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 16)
            .background(isDarkCanvas ? Color(hex: 0x18181B) : Color(hex: 0xF9F9FB))
            .overlay(alignment: .bottom) {
                Divider().opacity(isDarkCanvas ? 0.2 : 0.65)
            }

            // Message Thread Canvas
            VStack(spacing: 14) {
                Text("Today  \(Self.timeFormatter.string(from: Date()))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.top, 12)

                Spacer(minLength: 6)

                ForEach(Array(visibleBubbles.enumerated()), id: \.element.id) { idx, item in
                    let isOut = item.direction == .outgoing
                    let isLast = idx == visibleBubbles.count - 1
                    let nextSameDir = (idx + 1 < visibleBubbles.count) && (visibleBubbles[idx + 1].direction == item.direction)

                    VStack(alignment: isOut ? .trailing : .leading, spacing: 5) {
                        HStack {
                            if isOut { Spacer(minLength: 64) }

                            Text(item.text)
                                .font(.system(size: bubbleFontSize, weight: .medium))
                                .foregroundColor(isOut ? .white : (isDarkCanvas ? .white : Color(hex: 0x111113)))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 14)
                                .background(
                                    KineticChatBubbleShape(isOutgoing: isOut, showTail: !nextSameDir)
                                        .fill(
                                            isOut
                                                ? (idx % 2 == 0 ? Color(hex: 0x34C759) : Color(hex: 0x007AFF))
                                                : (isDarkCanvas ? Color(hex: 0x2C2C2E) : Color(hex: 0xE9E9EB))
                                        )
                                )
                                .overlay(alignment: isOut ? .topLeading : .topTrailing) {
                                    if isLast && tapbackPopped {
                                        // Iconic popping ❤️ Tapback reaction badge!
                                        ZStack {
                                            Circle()
                                                .fill(Color(hex: 0x007AFF))
                                                .frame(width: 36, height: 36)
                                                .overlay(
                                                    Circle().strokeBorder(isDarkCanvas ? Color(hex: 0x141416) : Color.white, lineWidth: 2.5)
                                                )
                                                .shadow(color: Color.black.opacity(0.22), radius: 6, y: 3)
                                            Text("❤️")
                                                .font(.system(size: 17))
                                        }
                                        .offset(x: isOut ? -14 : 14, y: -16)
                                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                                    }
                                }
                                .transition(.asymmetric(
                                    insertion: .move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.92)),
                                    removal: .opacity
                                ))

                            if !isOut { Spacer(minLength: 64) }
                        }

                        if isLast && isOut {
                            Text("Delivered")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                                .padding(.trailing, 8)
                        }
                    }
                }

                // Animated `...` typing indicator bubble while awaiting next staggered message
                if hasPendingBubble {
                    HStack {
                        HStack(spacing: 6) {
                            ForEach(0..<3, id: \.self) { dot in
                                let wave = sin(songTime * 6.0 - Double(dot) * 0.9)
                                Circle()
                                    .fill(Color.secondary.opacity(0.55 + 0.35 * max(0, wave)))
                                    .frame(width: 10, height: 10)
                                    .offset(y: CGFloat(-max(0, wave) * 4.0))
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(
                            KineticChatBubbleShape(isOutgoing: false, showTail: true)
                                .fill(isDarkCanvas ? Color(hex: 0x2C2C2E) : Color(hex: 0xE9E9EB))
                        )
                        Spacer()
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }

                Spacer(minLength: 10)
            }
            .padding(.horizontal, 28)
            .animation(.spring(response: 0.32, dampingFraction: 0.78), value: visibleBubbles.count)
            .animation(.spring(response: 0.30, dampingFraction: 0.56), value: tapbackPopped)

            // Bottom iOS Text Input Bar (`+`  |  Text Message  |  ↑)
            HStack(spacing: 12) {
                Circle()
                    .fill(isDarkCanvas ? Color(hex: 0x2C2C2E) : Color(hex: 0xE5E5EA))
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.secondary)
                    )

                HStack {
                    Text("iMessage")
                        .font(.system(size: 15))
                        .foregroundColor(.secondary.opacity(0.7))
                    Spacer()
                    Image(systemName: "waveform")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(
                    Capsule(style: .continuous)
                        .strokeBorder(isDarkCanvas ? Color.white.opacity(0.18) : Color.black.opacity(0.14), lineWidth: 1)
                )
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(isDarkCanvas ? Color(hex: 0x151517) : Color.white)
        }
        .frame(width: cardWidth, height: min(stageSize.height * 0.86, 620))
        .background(isDarkCanvas ? Color(hex: 0x121214) : Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(isDarkCanvas ? Color.white.opacity(0.12) : Color.black.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.6 : 0.14), radius: 40, y: 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func avatarInitial(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()
}

// MARK: - Scene 6: Giant Floating Apple Blue iMessage Bubble (Video 2: `for you`)

private struct KineticFloatingChatBubbleScene: View {
    let words: [LyricTimedWord]
    let isOutgoing: Bool
    let accentColor: Color
    let songTime: TimeInterval
    let bassEnergy: Double
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let wordSize = max(36, min(68, stageSize.width * 0.052)) * fontScale

        KineticCenteredFlowLayout(horizontalSpacing: max(10, wordSize * 0.22), verticalSpacing: 4) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, w in
                let revealed = songTime >= w.start - 0.06
                Text(w.text)
                    .font(.system(size: wordSize, weight: .bold))
                    .tracking(-wordSize * 0.03)
                    .foregroundColor(.white)
                    .opacity(revealed ? 1.0 : 0.12)
                    .scaleEffect(revealed ? 1.0 : 0.88)
                    .animation(.spring(response: 0.24, dampingFraction: 0.72), value: revealed)
            }
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 26)
        .frame(maxWidth: stageSize.width * 0.78)
        .background(
            KineticChatBubbleShape(isOutgoing: isOutgoing, showTail: true)
                .fill(
                    LinearGradient(
                        colors: [accentColor, accentColor.opacity(0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .shadow(color: accentColor.opacity(0.34), radius: 32, y: 18)
        .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.03)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Scene 7: 3D Flipping Apple Calendar Tile (Video 1: `MON 14` -> `TUE 15` + `tomorrow,`)

private struct KineticCalendarFlipScene: View {
    let fromWeekday: String
    let fromDay: String
    let toWeekday: String
    let toDay: String
    let ghostLine: String?
    let words: [LyricTimedWord]
    let lineStart: TimeInterval
    let lineEnd: TimeInterval
    let accentColor: Color
    let primaryInk: Color
    let secondaryInk: Color
    let isDarkCanvas: Bool
    let songTime: TimeInterval
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let lineDur = max(0.8, lineEnd - lineStart)
        let progress = min(1.0, max(0.0, (songTime - lineStart) / lineDur))
        let flipped = progress >= 0.34
        let fontSize = max(36, min(78, stageSize.width * 0.058)) * fontScale
        let tileDim = min(158, max(112, stageSize.width * 0.115))

        VStack(spacing: 24) {
            // Fading ghost previous line floating above (just like Video 1 `of seeing you`!)
            if let ghost = ghostLine, !ghost.isEmpty {
                Text(ghost)
                    .font(.system(size: max(22, fontSize * 0.48), weight: .bold))
                    .tracking(-fontSize * 0.015)
                    .foregroundColor(secondaryInk.opacity(max(0.08, 0.32 - progress * 0.20)))
                    .offset(y: CGFloat(-progress * 14))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            HStack(spacing: 28) {
                // 3D Flipping Apple Calendar Date Tile
                ZStack {
                    calendarCardFace(weekday: fromWeekday, day: fromDay, dim: tileDim)
                        .opacity(flipped ? 0 : 1)
                        .rotation3DEffect(.degrees(flipped ? -90 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.45)

                    calendarCardFace(weekday: toWeekday, day: toDay, dim: tileDim)
                        .opacity(flipped ? 1 : 0)
                        .rotation3DEffect(.degrees(flipped ? 0 : 90), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
                }
                .animation(.spring(response: 0.46, dampingFraction: 0.70), value: flipped)

                // Giant kinetic words beside the flipping date tile
                KineticCenteredFlowLayout(horizontalSpacing: max(10, fontSize * 0.22), verticalSpacing: 4) {
                    ForEach(Array(words.enumerated()), id: \.offset) { idx, w in
                        let revealed = songTime >= w.start - 0.05
                        let isTimeWord = idx == words.count - 1 || w.lower.contains("tomorrow") || w.lower.contains("yesterday") || w.lower.contains("tonight") || w.lower.contains("day")
                        Text(w.text)
                            .font(.system(size: fontSize, weight: .heavy))
                            .tracking(-fontSize * 0.04)
                            .foregroundColor(isTimeWord ? accentColor : primaryInk)
                            .opacity(revealed ? 1.0 : 0.0)
                            .offset(y: revealed ? 0 : 16)
                            .animation(.spring(response: 0.26, dampingFraction: 0.74), value: revealed)
                    }
                }
                .frame(maxWidth: stageSize.width * 0.62)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func calendarCardFace(weekday: String, day: String, dim: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(weekday)
                .font(.system(size: dim * 0.19, weight: .heavy, design: .rounded))
                .tracking(1.4)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: dim * 0.31)
                .background(Color(hex: 0xFF3B30).gradient)

            Text(day)
                .font(.system(size: dim * 0.48, weight: .bold, design: .rounded))
                .foregroundColor(isDarkCanvas ? .white : Color(hex: 0x111113))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(isDarkCanvas ? Color(hex: 0x1E1E22) : Color.white)
        }
        .frame(width: dim, height: dim)
        .clipShape(RoundedRectangle(cornerRadius: dim * 0.22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: dim * 0.22, style: .continuous)
                .strokeBorder(isDarkCanvas ? Color.white.opacity(0.14) : Color.black.opacity(0.07), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.16), radius: 24, y: 14)
    }
}

// MARK: - Scene 8: Stacked Heart / Heartbreak Split Pop (Video 1: `fell in / love ❤️` -> `💔`)

private struct KineticHeartBreakPopScene: View {
    let words: [LyricTimedWord]
    let isHeartbreak: Bool
    let lineStart: TimeInterval
    let lineEnd: TimeInterval
    let primaryInk: Color
    let songTime: TimeInterval
    let bassEnergy: Double
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let lineDur = max(0.8, lineEnd - lineStart)
        let progress = min(1.0, max(0.0, (songTime - lineStart) / lineDur))
        let cracked = isHeartbreak && progress >= 0.46
        let fontSize = max(44, min(94, stageSize.width * 0.074)) * fontScale

        let splitIdx = max(1, words.count > 2 ? words.count - 2 : 1)
        let topWords = words.count > 1 ? Array(words[0..<splitIdx]) : []
        let bottomWords = words.count > 1 ? Array(words[splitIdx..<words.count]) : words

        VStack(spacing: -fontSize * 0.05) {
            if !topWords.isEmpty {
                HStack(spacing: max(12, fontSize * 0.22)) {
                    ForEach(Array(topWords.enumerated()), id: \.offset) { _, w in
                        let revealed = songTime >= w.start - 0.05
                        Text(w.text)
                            .font(.system(size: fontSize, weight: .heavy))
                            .tracking(-fontSize * 0.04)
                            .foregroundColor(primaryInk)
                            .opacity(revealed ? 1.0 : 0.0)
                            .offset(y: revealed ? 0 : 18)
                            .animation(.spring(response: 0.25, dampingFraction: 0.74), value: revealed)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.58)
            }

            HStack(spacing: max(14, fontSize * 0.24)) {
                ForEach(Array(bottomWords.enumerated()), id: \.offset) { _, w in
                    let revealed = songTime >= w.start - 0.05
                    Text(w.text)
                        .font(.system(size: fontSize, weight: .heavy))
                        .tracking(-fontSize * 0.04)
                        .foregroundColor(Color(hex: KineticEditDirector.appleRed))
                        .opacity(revealed ? 1.0 : 0.0)
                        .offset(y: revealed ? 0 : 18)
                        .animation(.spring(response: 0.26, dampingFraction: 0.72), value: revealed)
                }

                // Oversized beating heart that snaps into 💔 mid-line on heartbreak lyrics!
                Text(cracked ? "💔" : "❤️")
                    .font(.system(size: fontSize * 0.94))
                    .scaleEffect((cracked ? 1.16 : 1.0) + CGFloat(bassEnergy) * 0.14)
                    .rotationEffect(.degrees(cracked ? -10 : 4))
                    .shadow(color: Color(hex: 0xE53935).opacity(0.32), radius: 18)
                    .animation(.spring(response: 0.28, dampingFraction: 0.52), value: cracked)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.58)
        }
        .frame(maxWidth: stageSize.width * 0.88, maxHeight: .infinity)
    }
}

// MARK: - Scene 9: Flanking 3D Studio Speakers + Dynamic Island OR Macro Bass Woofer Cone (Video 1!)

private struct KineticStudioSpeakersScene: View {
    let closeUp: Bool
    let showHangup: Bool
    let track: TrackInfo?
    let artwork: NSImage?
    let words: [LyricTimedWord]
    let accentColor: Color
    let primaryInk: Color
    let isDarkCanvas: Bool
    let songTime: TimeInterval
    let bassEnergy: Double
    let audioLevels: [Float]
    let hasLiveAudio: Bool
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        if closeUp {
            macroWooferView
        } else {
            wideSpeakerRigView
        }
    }

    @ViewBuilder
    private var wideSpeakerRigView: some View {
        let speakerW = min(210, stageSize.width * 0.17)
        let speakerH = speakerW * 1.48
        let wordSize = max(32, min(60, stageSize.width * 0.046)) * fontScale

        VStack(spacing: 34) {
            HStack(spacing: max(28, stageSize.width * 0.045)) {
                speakerCabinet(width: speakerW, height: speakerH, tiltDegrees: 8)

                // Center Matte Black Dynamic Island Pill with Green Live Waveform
                HStack(spacing: 14) {
                    if let img = artwork {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 42, height: 42)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accentColor.opacity(0.25))
                            .frame(width: 42, height: 42)
                            .overlay(Image(systemName: "waveform").foregroundColor(accentColor))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track?.title ?? "Playing")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(track?.artist ?? "LyricWall")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.58))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: 130, alignment: .leading)

                    Spacer(minLength: 8)

                    if showHangup {
                        Circle()
                            .fill(Color(hex: 0xFF3B30))
                            .frame(width: 34, height: 34)
                            .overlay(
                                Image(systemName: "phone.down.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                            )
                    } else {
                        HStack(alignment: .center, spacing: 3.5) {
                            ForEach(0..<6, id: \.self) { i in
                                let level: CGFloat = (hasLiveAudio && audioLevels.count > i * 2)
                                    ? max(0.22, min(1.0, CGFloat(audioLevels[i * 2]) * 1.15))
                                    : max(0.24, CGFloat(0.45 + 0.55 * abs(sin(songTime * 7.2 + Double(i) * 0.85))))
                                Capsule()
                                    .fill(accentColor)
                                    .frame(width: 4, height: 28 * level)
                            }
                        }
                        .frame(height: 28)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .frame(minWidth: 270, maxWidth: 320)
                .background(Capsule().fill(Color.black))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                .shadow(color: Color.black.opacity(isDarkCanvas ? 0.65 : 0.22), radius: 28, y: 14)

                speakerCabinet(width: speakerW, height: speakerH, tiltDegrees: -8)
            }

            if !words.isEmpty {
                KineticCenteredFlowLayout(horizontalSpacing: 12, verticalSpacing: 4) {
                    ForEach(Array(words.enumerated()), id: \.offset) { idx, w in
                        let revealed = songTime >= w.start - 0.05
                        let colorMatch = LyricColorWordResolver.resolve(word: w.text, isDarkBackground: isDarkCanvas)
                        Text(w.text)
                            .font(.system(size: wordSize, weight: .heavy))
                            .tracking(-wordSize * 0.036)
                            .foregroundColor(colorMatch.map { Color(hex: $0.hex) } ?? (idx == words.count - 1 ? accentColor : primaryInk))
                            .opacity(revealed ? 1.0 : 0.12)
                            .animation(.spring(response: 0.25, dampingFraction: 0.74), value: revealed)
                    }
                }
                .frame(maxWidth: stageSize.width * 0.80)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var macroWooferView: some View {
        let coneDim = min(stageSize.height * 0.62, stageSize.width * 0.36, 400)
        let wordSize = max(36, min(70, stageSize.width * 0.055)) * fontScale

        HStack(spacing: max(36, stageSize.width * 0.05)) {
            if !words.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    KineticLeadingFlowLayout(horizontalSpacing: 12, verticalSpacing: 4) {
                        ForEach(Array(words.enumerated()), id: \.offset) { idx, w in
                            let revealed = songTime >= w.start - 0.05
                            let colorMatch = LyricColorWordResolver.resolve(word: w.text, isDarkBackground: isDarkCanvas)
                            Text(w.text)
                                .font(.system(size: wordSize, weight: .heavy))
                                .tracking(-wordSize * 0.04)
                                .foregroundColor(colorMatch.map { Color(hex: $0.hex) } ?? (idx == words.count - 1 ? accentColor : primaryInk))
                                .opacity(revealed ? 1.0 : 0.08)
                                .animation(.spring(response: 0.25, dampingFraction: 0.74), value: revealed)
                        }
                    }
                }
                .frame(maxWidth: stageSize.width * 0.48, alignment: .leading)
            }

            // Dramatic macro 3D white & carbon bass woofer with luminous green acoustic ring!
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: isDarkCanvas
                                ? [Color(hex: 0x2B2B30), Color(hex: 0x161619)]
                                : [Color.white, Color(hex: 0xE2E4EA)],
                            center: .topLeading,
                            startRadius: 20,
                            endRadius: coneDim * 0.65
                        )
                    )
                    .frame(width: coneDim, height: coneDim)
                    .shadow(color: Color.black.opacity(isDarkCanvas ? 0.6 : 0.16), radius: 34, y: 18)

                // Luminous emerald green surround ring pulsing on bass!
                Circle()
                    .stroke(accentColor.opacity(0.85), lineWidth: max(6, coneDim * 0.025))
                    .frame(width: coneDim * 0.80, height: coneDim * 0.80)
                    .shadow(color: accentColor.opacity(0.55), radius: 14 + CGFloat(bassEnergy) * 14)

                // Deep sculpted speaker cone
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x141417), Color(hex: 0x2E3036), Color(hex: 0x101012)],
                            center: .center,
                            startRadius: 8,
                            endRadius: coneDim * 0.38
                        )
                    )
                    .frame(width: coneDim * 0.74, height: coneDim * 0.74)
                    .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.075)

                // Glossy center dust cap
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x4A4D56), Color(hex: 0x18181B)],
                            center: UnitPoint(x: 0.35, y: 0.32),
                            startRadius: 2,
                            endRadius: coneDim * 0.16
                        )
                    )
                    .frame(width: coneDim * 0.28, height: coneDim * 0.28)
                    .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.11)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func speakerCabinet(width: CGFloat, height: CGFloat, tiltDegrees: Double) -> some View {
        VStack(spacing: height * 0.07) {
            // Top tweeter dome
            ZStack {
                Circle()
                    .fill(Color(hex: 0x1E1E22))
                    .frame(width: width * 0.30, height: width * 0.30)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x565963), Color(hex: 0x1A1A1D)],
                            center: .topLeading,
                            startRadius: 1,
                            endRadius: width * 0.14
                        )
                    )
                    .frame(width: width * 0.16, height: width * 0.16)
            }

            // Bottom bass woofer cone with emerald acoustic trim ring
            ZStack {
                Circle()
                    .stroke(accentColor.opacity(0.75), lineWidth: 3)
                    .frame(width: width * 0.70, height: width * 0.70)
                    .shadow(color: accentColor.opacity(0.4), radius: 8)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x121215), Color(hex: 0x33353C), Color(hex: 0x101012)],
                            center: .center,
                            startRadius: 4,
                            endRadius: width * 0.32
                        )
                    )
                    .frame(width: width * 0.64, height: width * 0.64)
                    .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.07)
                Circle()
                    .fill(Color(hex: 0x222328))
                    .frame(width: width * 0.24, height: width * 0.24)
                    .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.10)
            }
        }
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: width * 0.18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isDarkCanvas
                            ? [Color(hex: 0x2B2B30), Color(hex: 0x1B1B1F)]
                            : [Color.white, Color(hex: 0xE7E9EE)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: width * 0.18, style: .continuous)
                .strokeBorder(isDarkCanvas ? Color.white.opacity(0.14) : Color.black.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.16), radius: 26, y: 16)
        .rotation3DEffect(.degrees(tiltDegrees), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

// MARK: - Scene 10: Instant Cut to Dark Apple Music Split View (Video 2 00:06–00:08)

private struct KineticDarkMusicPlayerSplitScene: View {
    let track: TrackInfo?
    let artwork: NSImage?
    let animatedURL: URL?
    @Binding var animatedVideoReady: Bool
    let isPlaying: Bool
    let lines: [LyricLine]
    let activeIdx: Int
    let wordEmojis: [LyricWordEmoji]
    let isDarkCanvas: Bool
    let primaryInk: Color
    let secondaryInk: Color
    let songTime: TimeInterval
    let bassEnergy: Double
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let artDim = min(stageSize.height * 0.54, stageSize.width * 0.34, 380)
        let dur = max(1.0, track?.duration ?? 180)
        let progress = min(1.0, max(0.0, songTime / dur))
        let lyricFontSize = max(24, min(40, stageSize.width * 0.029)) * fontScale

        HStack(alignment: .center, spacing: max(42, stageSize.width * 0.06)) {
            // LEFT COLUMN: Rounded Square Artwork + Scrubber + Classic Apple Music Transport Icons
            VStack(spacing: 22) {
                ZStack {
                    if let img = artwork {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Color(hex: 0x262629)
                        Image(systemName: "music.note")
                            .font(.system(size: artDim * 0.30, weight: .bold))
                            .foregroundColor(.white.opacity(0.5))
                    }

                    if let url = animatedURL {
                        LoopingVideoRepresentable(url: url, shouldPlay: isPlaying) { ready in
                            animatedVideoReady = ready
                        }
                        .opacity(animatedVideoReady ? 1 : 0)
                    }
                }
                .frame(width: artDim, height: artDim)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: Color.black.opacity(isDarkCanvas ? 0.62 : 0.20), radius: 34, y: 18)
                .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.018)

                // Title / Artist
                VStack(alignment: .leading, spacing: 3) {
                    Text(track?.title ?? "Now Playing")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(primaryInk)
                        .lineLimit(1)
                    Text(track?.artist ?? "")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(secondaryInk)
                        .lineLimit(1)
                }
                .frame(width: artDim, alignment: .leading)

                // Thin Crisp Apple Music Scrubber Bar
                VStack(spacing: 7) {
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(primaryInk.opacity(0.18))
                            .frame(width: artDim, height: 5)
                        Capsule()
                            .fill(primaryInk.opacity(0.88))
                            .frame(width: max(8, artDim * CGFloat(progress)), height: 5)
                    }

                    HStack {
                        Text(formatClock(songTime))
                        Spacer()
                        Text("-\(formatClock(max(0, dur - songTime)))")
                    }
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(secondaryInk)
                }
                .frame(width: artDim)

                // Apple Music Transport Row (`◀◀   ⏸   ▶▶`)
                HStack(spacing: 46) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 24, weight: .bold))
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 34, weight: .bold))
                    Image(systemName: "forward.fill")
                        .font(.system(size: 24, weight: .bold))
                }
                .foregroundColor(primaryInk.opacity(0.92))
                .padding(.top, 2)
            }

            // RIGHT COLUMN: Smoothly Scrolling Apple Music Word-Synced Lyrics Window
            VStack(alignment: .leading, spacing: 20) {
                let startRow = max(0, activeIdx - 1)
                let endRow = min(lines.count - 1, activeIdx + 3)

                if startRow <= endRow {
                    ForEach(startRow...endRow, id: \.self) { idx in
                        let line = lines[idx]
                        let isActive = idx == activeIdx
                        let isPast = idx < activeIdx

                        if isActive {
                            let words = LyricContextEngine.wordTimings(for: line)
                            let emojiLookup = Dictionary(uniqueKeysWithValues: wordEmojis.map { ($0.wordIndex, $0.emoji) })
                            KineticLeadingFlowLayout(horizontalSpacing: 10, verticalSpacing: 4) {
                                ForEach(Array(words.enumerated()), id: \.offset) { wIdx, w in
                                    let sung = songTime >= w.start - 0.05
                                    let colorMatch = LyricColorWordResolver.resolve(word: w.text, isDarkBackground: isDarkCanvas)
                                    let wordColor: Color = {
                                        if sung, let match = colorMatch {
                                            return Color(hex: match.hex)
                                        }
                                        return sung ? primaryInk : primaryInk.opacity(0.32)
                                    }()
                                    HStack(spacing: 4) {
                                        Text(w.text)
                                            .font(.system(size: lyricFontSize * 1.12, weight: .heavy))
                                            .tracking(-lyricFontSize * 0.025)
                                            .foregroundColor(wordColor)
                                            .animation(.easeOut(duration: 0.14), value: sung)
                                        if let em = emojiLookup[wIdx], sung {
                                            Text(em)
                                                .font(.system(size: lyricFontSize * 0.92))
                                                .transition(.scale(scale: 0.3).combined(with: .opacity))
                                                .animation(.spring(response: 0.32, dampingFraction: 0.62), value: sung)
                                        }
                                    }
                                }
                            }
                        } else {
                            Text(line.text)
                                .font(.system(size: lyricFontSize, weight: .bold))
                                .tracking(-lyricFontSize * 0.02)
                                .foregroundColor(primaryInk.opacity(isPast ? 0.22 : 0.30))
                                .blur(radius: isPast ? 1.4 : 0.6)
                                .lineLimit(2)
                        }
                    }
                }
            }
            .frame(maxWidth: stageSize.width * 0.52, alignment: .leading)
            .animation(.spring(response: 0.42, dampingFraction: 0.84), value: activeIdx)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func formatClock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Scene 11: Full-Bleed Framed Artwork Pumping + Massive White Words Overlaid (Video 2 00:04)

private struct KineticArtworkFullBleedOverlayScene: View {
    let artwork: NSImage?
    let animatedURL: URL?
    @Binding var animatedVideoReady: Bool
    let palette: ArtworkPalette
    let isPlaying: Bool
    let words: [LyricTimedWord]
    let wordEmojis: [LyricWordEmoji]
    let accentColor: Color
    let songTime: TimeInterval
    let bassEnergy: Double
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let wordSize = max(44, min(98, stageSize.width * 0.078)) * fontScale
        let cardW = min(stageSize.width * 0.92, stageSize.height * 1.48)
        let cardH = stageSize.height * 0.88

        ZStack {
            // Full-bleed framed artwork canvas pumping subtly on bass
            Group {
                if let img = artwork {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(
                        colors: [palette.deep.swiftUIColor, palette.accent.swiftUIColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .frame(width: cardW, height: cardH)
            .scaleEffect(1.03 + CGFloat(bassEnergy) * 0.036)
            .overlay {
                if let url = animatedURL {
                    LoopingVideoRepresentable(url: url, shouldPlay: isPlaying) { ready in
                        animatedVideoReady = ready
                    }
                    .opacity(animatedVideoReady ? 1 : 0)
                }
            }
            .overlay(
                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.18), location: 0.0),
                        .init(color: Color.black.opacity(0.32), location: 0.55),
                        .init(color: Color.black.opacity(0.72), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .shadow(color: Color.black.opacity(0.45), radius: 36, y: 18)

            // Huge pure-white kinetic words slamming directly across the artwork!
            let overlayEmojiMap = Dictionary(uniqueKeysWithValues: wordEmojis.map { ($0.wordIndex, $0.emoji) })
            KineticCenteredFlowLayout(horizontalSpacing: max(14, wordSize * 0.24), verticalSpacing: 4) {
                ForEach(Array(words.enumerated()), id: \.offset) { wIdx, w in
                    let revealed = songTime >= w.start - 0.05
                    let colorMatch = LyricColorWordResolver.resolve(word: w.text, isDarkBackground: true)
                    HStack(spacing: 8) {
                        Text(w.text)
                            .font(.system(size: wordSize, weight: .heavy))
                            .tracking(-wordSize * 0.04)
                            .foregroundColor(colorMatch.map { Color(hex: $0.hex) } ?? .white)
                            .shadow(color: Color.black.opacity(0.55), radius: 18, y: 6)
                            .scaleEffect(revealed ? 1.0 : 0.84)
                            .opacity(revealed ? 1.0 : 0.0)
                            .animation(.spring(response: 0.24, dampingFraction: 0.70), value: revealed)

                        if let em = overlayEmojiMap[wIdx], revealed {
                            Text(em)
                                .font(.system(size: wordSize * 0.78))
                                .transition(.scale(scale: 0.25).combined(with: .opacity))
                                .animation(.spring(response: 0.34, dampingFraction: 0.60), value: revealed)
                        }
                    }
                }
            }
            .frame(maxWidth: cardW * 0.84)
            .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Scene 12: Giant Left Kinetic Typography + Right Oversized Apple-Ad Hero Prop (Video 2 `for you / kid`)

private struct KineticContextualHeroSplitScene: View {
    let category: LiveOSWidgetCategory
    let widget: ContextualWidgetKind
    let heroEmoji: String
    let heroSymbol: String
    let heroAccent: Color
    let badge: String
    let headline: String
    let detail: String
    let words: [LyricTimedWord]
    let wordEmojis: [LyricWordEmoji]
    let lineStart: TimeInterval
    let lineEnd: TimeInterval
    let artwork: NSImage?
    let primaryInk: Color
    let secondaryInk: Color
    let isDarkCanvas: Bool
    let songTime: TimeInterval
    let bassEnergy: Double
    let audioLevels: [Float]
    let hasLiveAudio: Bool
    let fontScale: CGFloat
    let stageSize: CGSize

    var body: some View {
        let wordSize = max(36, min(72, stageSize.width * 0.055)) * fontScale
        let heroDim = min(stageSize.height * 0.62, stageSize.width * 0.36, 390)

        HStack(alignment: .center, spacing: max(36, stageSize.width * 0.055)) {
            // LEFT: Giant stacked left-aligned kinetic words
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    Image(systemName: heroSymbol)
                        .font(.system(size: 11, weight: .bold))
                    Text(badge)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.2)
                }
                .foregroundColor(heroAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(heroAccent.opacity(isDarkCanvas ? 0.18 : 0.12))
                .clipShape(Capsule())

                let heroEmojiMap = Dictionary(uniqueKeysWithValues: wordEmojis.map { ($0.wordIndex, $0.emoji) })
                KineticLeadingFlowLayout(horizontalSpacing: max(12, wordSize * 0.22), verticalSpacing: 4) {
                    ForEach(Array(words.enumerated()), id: \.offset) { idx, w in
                        let revealed = songTime >= w.start - 0.05
                        let isAccentWord = idx == words.count - 1
                        let colorMatch = LyricColorWordResolver.resolve(word: w.text, isDarkBackground: isDarkCanvas)
                        HStack(spacing: 8) {
                            Text(w.text)
                                .font(.system(size: wordSize, weight: .heavy))
                                .tracking(-wordSize * 0.04)
                                .foregroundColor(colorMatch.map { Color(hex: $0.hex) } ?? (isAccentWord ? heroAccent : primaryInk))
                                .scaleEffect(revealed ? 1.0 : 0.86, anchor: .leading)
                                .opacity(revealed ? 1.0 : 0.0)
                                .animation(.spring(response: 0.25, dampingFraction: 0.74), value: revealed)

                            if let em = heroEmojiMap[idx], revealed {
                                Text(em)
                                    .font(.system(size: wordSize * 0.76))
                                    .transition(.scale(scale: 0.25).combined(with: .opacity))
                                    .animation(.spring(response: 0.34, dampingFraction: 0.60), value: revealed)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: stageSize.width * 0.50, alignment: .leading)

            // RIGHT: Bespoke Apple-Ad Studio Product / Contextual Hero Card
            heroPropCard(dim: heroDim)
                .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.025)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func heroPropCard(dim: CGFloat) -> some View {
        switch widget {
        case .timer(let totalSecs, let label, _):
            timerHeroProp(totalSecs: totalSecs, label: label, dim: dim)
        case .wallet(let cardTitle, let balance, let merchant, let amount):
            walletHeroProp(cardTitle: cardTitle, balance: balance, merchant: merchant, amount: amount, dim: dim)
        case .siri(let query, let reply):
            siriHeroProp(query: query, reply: reply, dim: dim)
        case .spotlight(let query, let hint, let isGoogle):
            searchHeroProp(query: query, hint: hint, isGoogle: isGoogle, dim: dim)
        case .maps(let destination, let subtitle, let statusTag, _):
            mapsHeroProp(destination: destination, subtitle: subtitle, statusTag: statusTag, dim: dim)
        case .boardingPass(let origin, let dest, let flight, let gate, _):
            boardingPassHeroProp(origin: origin, dest: dest, flight: flight, gate: gate, dim: dim)
        case .weather(let condition, let temp, let detail, let symbol, _, _):
            weatherHeroProp(condition: condition, temp: temp, detail: detail, symbol: symbol, dim: dim)
        default:
            genericEditorialHeroProp(dim: dim)
        }
    }

    private func timerHeroProp(totalSecs: Int, label: String, dim: CGFloat) -> some View {
        let elapsed = max(0, songTime - lineStart)
        let dur = max(1.0, lineEnd - lineStart)
        let frac = max(0.06, 1.0 - min(0.88, (elapsed / dur) * 0.65))
        let displaySecs = max(0, totalSecs - Int(elapsed))
        let clockStr = String(format: "%02d:%02d", displaySecs / 60, displaySecs % 60)

        return ZStack {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(isDarkCanvas ? Color(hex: 0x1A1A1E) : Color.white)
                .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.14), radius: 34, y: 18)

            ZStack {
                Circle()
                    .stroke(Color(hex: 0xFF9500).opacity(0.18), lineWidth: 16)
                Circle()
                    .trim(from: 0, to: CGFloat(frac))
                    .stroke(
                        Color(hex: 0xFF9500).gradient,
                        style: StrokeStyle(lineWidth: 16, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: Color(hex: 0xFF9500).opacity(0.45), radius: 10)

                VStack(spacing: 6) {
                    Text(clockStr)
                        .font(.system(size: dim * 0.21, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(primaryInk)
                    Text(label)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(secondaryInk)
                        .lineLimit(1)
                }
            }
            .padding(34)
        }
        .frame(width: dim, height: dim)
    }

    private func walletHeroProp(cardTitle: String, balance: String, merchant: String, amount: String, dim: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Image(systemName: "apple.logo")
                    .font(.system(size: 26, weight: .bold))
                Text("Pay")
                    .font(.system(size: 26, weight: .semibold))
                Spacer()
                Image(systemName: "wave.3.right")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white.opacity(0.8))
            }
            .foregroundColor(.white)

            Spacer()

            VStack(alignment: .leading, spacing: 4) {
                Text(amount)
                    .font(.system(size: dim * 0.17, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(merchant)  ·  \(balance)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.76))
                    .lineLimit(1)
            }

            HStack {
                Text(cardTitle)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white.opacity(0.68))
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("Approved")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(hex: 0x30D158))
            }
        }
        .padding(28)
        .frame(width: dim * 1.12, height: dim * 0.72)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x1D1E22), Color(hex: 0x2F3138), Color(hex: 0x121215)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.65 : 0.24), radius: 34, y: 18)
    }

    private func siriHeroProp(query: String, reply: String, dim: CGFloat) -> some View {
        let elapsed = max(0, songTime - lineStart)
        let dur = max(0.8, lineEnd - lineStart)
        let typedCount = max(1, Int((Double(query.count) * min(1.0, elapsed / (dur * 0.72))).rounded(.up)))
        let typedQuery = String(query.prefix(min(query.count, typedCount)))

        return VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [Color(hex: 0x5E5CE6), Color(hex: 0xFF2D55), Color(hex: 0x32ADE6), Color(hex: 0xBF5AF2), Color(hex: 0x5E5CE6)],
                            center: .center,
                            angle: .degrees(songTime * 110)
                        )
                    )
                    .frame(width: dim * 0.34, height: dim * 0.34)
                    .blur(radius: 10)
                    .opacity(0.85)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white, Color(hex: 0xBF5AF2), Color(hex: 0x0A84FF)],
                            center: .topLeading,
                            startRadius: 4,
                            endRadius: dim * 0.17
                        )
                    )
                    .frame(width: dim * 0.28, height: dim * 0.28)
                    .scaleEffect(1.0 + CGFloat(bassEnergy) * 0.12)
            }

            VStack(spacing: 8) {
                Text("\"\(typedQuery)\"")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(primaryInk)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(reply)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(secondaryInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(28)
        .frame(width: dim, height: dim)
        .background(
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(isDarkCanvas ? Color(hex: 0x1A1A1E) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(Color(hex: 0xAF52DE).opacity(0.28), lineWidth: 1.5)
        )
        .shadow(color: Color(hex: 0xAF52DE).opacity(isDarkCanvas ? 0.32 : 0.16), radius: 34, y: 18)
    }

    private func searchHeroProp(query: String, hint: String, isGoogle: Bool, dim: CGFloat) -> some View {
        let elapsed = max(0, songTime - lineStart)
        let dur = max(0.8, lineEnd - lineStart)
        let count = max(1, Int((Double(query.count) * min(1.0, elapsed / (dur * 0.72))).rounded(.up)))
        let typed = String(query.prefix(min(query.count, count)))

        return VStack(alignment: .leading, spacing: 18) {
            if isGoogle {
                HStack(spacing: 1) {
                    Text("G").foregroundColor(Color(hex: 0x4285F4))
                    Text("o").foregroundColor(Color(hex: 0xEA4335))
                    Text("o").foregroundColor(Color(hex: 0xFBBC05))
                    Text("g").foregroundColor(Color(hex: 0x4285F4))
                    Text("l").foregroundColor(Color(hex: 0x34A853))
                    Text("e").foregroundColor(Color(hex: 0xEA4335))
                }
                .font(.system(size: 32, weight: .bold, design: .rounded))
            } else {
                Label("Spotlight Search", systemImage: "magnifyingglass")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Color(hex: 0x007AFF))
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.secondary)
                Text(typed)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(primaryInk)
                    .lineLimit(1)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(hex: 0x007AFF))
                    .frame(width: 3, height: 24)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(
                Capsule()
                    .fill(isDarkCanvas ? Color(hex: 0x26262A) : Color(hex: 0xF2F2F7))
            )

            Text(hint)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(secondaryInk)
                .lineLimit(2)
        }
        .padding(28)
        .frame(width: dim * 1.12)
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(isDarkCanvas ? Color(hex: 0x1A1A1E) : Color.white)
        )
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.14), radius: 32, y: 16)
    }

    private func mapsHeroProp(destination: String, subtitle: String, statusTag: String, dim: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            // Crisp clean Apple Maps vector grid + snapped road route
            ZStack {
                Color(hex: isDarkCanvas ? 0x1E2329 : 0xEDF3EC)

                // Soft road grid matching the route path!
                Path { p in
                    p.move(to: CGPoint(x: dim * 0.15, y: 0))
                    p.addLine(to: CGPoint(x: dim * 0.15, y: dim))
                    p.move(to: CGPoint(x: dim * 0.68, y: 0))
                    p.addLine(to: CGPoint(x: dim * 0.68, y: dim))
                    p.move(to: CGPoint(x: 0, y: dim * 0.55))
                    p.addLine(to: CGPoint(x: dim, y: dim * 0.55))
                    p.move(to: CGPoint(x: 0, y: dim * 0.28))
                    p.addLine(to: CGPoint(x: dim, y: dim * 0.28))
                }
                .stroke(isDarkCanvas ? Color.white.opacity(0.14) : Color.white, lineWidth: 12)

                // Exact road-aligned Apple Maps blue route line!
                Path { p in
                    p.move(to: CGPoint(x: dim * 0.15, y: dim * 0.85))
                    p.addLine(to: CGPoint(x: dim * 0.15, y: dim * 0.55))
                    p.addLine(to: CGPoint(x: dim * 0.68, y: dim * 0.55))
                    p.addLine(to: CGPoint(x: dim * 0.68, y: dim * 0.28))
                }
                .stroke(Color(hex: 0x007AFF), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))

                // Destination red pin at exact route terminus (0.68, 0.28)
                ZStack {
                    Circle().fill(Color(hex: 0xFF3B30).opacity(0.24)).frame(width: 44, height: 44)
                    Circle().fill(Color(hex: 0xFF3B30)).frame(width: 24, height: 24)
                        .overlay(Image(systemName: "mappin").font(.system(size: 12, weight: .bold)).foregroundColor(.white))
                }
                .position(x: dim * 0.68, y: dim * 0.28)
            }

            // Bottom floating ETA pill
            VStack(alignment: .leading, spacing: 3) {
                Text(statusTag.uppercased())
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundColor(Color(hex: 0x34C759))
                Text(destination)
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundColor(primaryInk)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(secondaryInk)
                    .lineLimit(1)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isDarkCanvas ? Color(hex: 0x1A1A1E).opacity(0.94) : Color.white.opacity(0.95))
            )
            .padding(14)
        }
        .frame(width: dim, height: dim)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.16), radius: 34, y: 18)
    }

    private func boardingPassHeroProp(origin: String, dest: String, flight: String, gate: String, dim: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label(flight, systemImage: "airplane")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(Color(hex: 0x007AFF))
                Spacer()
                Text("GATE \(gate)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            HStack(alignment: .center, spacing: 14) {
                Text(origin)
                    .font(.system(size: dim * 0.14, weight: .heavy, design: .rounded))
                    .foregroundColor(primaryInk)
                Image(systemName: "airplane")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Color(hex: 0x007AFF))
                Text(dest)
                    .font(.system(size: dim * 0.14, weight: .heavy, design: .rounded))
                    .foregroundColor(primaryInk)
            }
            .frame(maxWidth: .infinity)

            Divider()

            // Crisp vector boarding barcode strip
            HStack(spacing: 3) {
                ForEach(0..<28, id: \.self) { i in
                    Rectangle()
                        .fill(primaryInk.opacity(i % 3 == 0 ? 0.85 : 0.45))
                        .frame(width: (i % 4 == 0) ? 4 : 2, height: 32)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(26)
        .frame(width: dim * 1.06)
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(isDarkCanvas ? Color(hex: 0x1A1A1E) : Color.white)
        )
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.15), radius: 34, y: 18)
    }

    private func weatherHeroProp(condition: String, temp: String, detail: String, symbol: String, dim: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: dim * 0.22))

            Text(temp)
                .font(.system(size: dim * 0.24, weight: .bold, design: .rounded))
                .foregroundColor(.white)

            Text(condition)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white.opacity(0.92))

            Text(detail)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(.white.opacity(0.75))
                .lineLimit(2)
        }
        .padding(28)
        .frame(width: dim, height: dim, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x2B7DE9), Color(hex: 0x5AC8FA)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .shadow(color: Color(hex: 0x007AFF).opacity(0.32), radius: 34, y: 18)
    }

    private func genericEditorialHeroProp(dim: CGFloat) -> some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(heroAccent.opacity(isDarkCanvas ? 0.22 : 0.14))
                    .frame(width: dim * 0.44, height: dim * 0.44)
                    .blur(radius: 10)
                Text(heroEmoji)
                    .font(.system(size: dim * 0.27))
                    .shadow(color: heroAccent.opacity(0.32), radius: 14, y: 6)
            }

            VStack(spacing: 6) {
                Text(headline)
                    .font(.system(size: max(22, dim * 0.105), weight: .heavy))
                    .tracking(-0.6)
                    .foregroundColor(primaryInk)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)

                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(heroAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(heroAccent.opacity(isDarkCanvas ? 0.18 : 0.12))
                        .clipShape(Capsule())
                        .lineLimit(1)
                }
            }
        }
        .padding(28)
        .frame(width: dim, height: dim)
        .background(
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(isDarkCanvas ? Color(hex: 0x1A1A1E) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(isDarkCanvas ? Color.white.opacity(0.12) : Color.black.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(isDarkCanvas ? 0.55 : 0.14), radius: 36, y: 18)
    }
}

// MARK: - Crisp Large-Scale Continuous iMessage Bubble Shape (Zero Winding-Order Slit!)

private struct KineticChatBubbleShape: Shape {
    let isOutgoing: Bool
    let showTail: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let r = min(24, min(w, h) * 0.45)

        guard showTail && w > r * 2 && h > 24 else {
            return Path(roundedRect: rect, cornerRadius: r, style: .continuous)
        }

        let ox = rect.minX
        let oy = rect.minY
        let tailRise = min(18, r * 0.85)
        let tailOut: CGFloat = min(9.0, max(5.5, r * 0.34))
        let tailSweep: CGFloat = min(20.0, max(13.0, r * 0.85))
        var p = Path()

        if isOutgoing {
            // Single continuous clockwise outline with smooth Apple iMessage bottom-right tail
            let tailStartY = max(r, h - tailRise)
            p.move(to: CGPoint(x: ox + r, y: oy))
            p.addLine(to: CGPoint(x: ox + w - r, y: oy))
            p.addQuadCurve(to: CGPoint(x: ox + w, y: oy + r), control: CGPoint(x: ox + w, y: oy))
            p.addLine(to: CGPoint(x: ox + w, y: oy + tailStartY))
            p.addCurve(
                to: CGPoint(x: ox + w + tailOut, y: oy + h + 1.5),
                control1: CGPoint(x: ox + w, y: oy + h - tailRise * 0.32),
                control2: CGPoint(x: ox + w + tailOut * 0.42, y: oy + h - 0.8)
            )
            p.addCurve(
                to: CGPoint(x: ox + w - tailSweep, y: oy + h),
                control1: CGPoint(x: ox + w - tailOut * 0.25, y: oy + h + 1.8),
                control2: CGPoint(x: ox + w - tailSweep * 0.55, y: oy + h + 0.5)
            )
            p.addLine(to: CGPoint(x: ox + r, y: oy + h))
            p.addQuadCurve(to: CGPoint(x: ox, y: oy + h - r), control: CGPoint(x: ox, y: oy + h))
            p.addLine(to: CGPoint(x: ox, y: oy + r))
            p.addQuadCurve(to: CGPoint(x: ox + r, y: oy), control: CGPoint(x: ox, y: oy))
            p.closeSubpath()
        } else {
            // Exact mirror continuous outline with smooth Apple iMessage bottom-left tail
            let tailStartY = max(r, h - tailRise)
            p.move(to: CGPoint(x: ox + w - r, y: oy))
            p.addLine(to: CGPoint(x: ox + r, y: oy))
            p.addQuadCurve(to: CGPoint(x: ox, y: oy + r), control: CGPoint(x: ox, y: oy))
            p.addLine(to: CGPoint(x: ox, y: oy + tailStartY))
            p.addCurve(
                to: CGPoint(x: ox - tailOut, y: oy + h + 1.5),
                control1: CGPoint(x: ox, y: oy + h - tailRise * 0.32),
                control2: CGPoint(x: ox - tailOut * 0.42, y: oy + h - 0.8)
            )
            p.addCurve(
                to: CGPoint(x: ox + tailSweep, y: oy + h),
                control1: CGPoint(x: ox + tailOut * 0.25, y: oy + h + 1.8),
                control2: CGPoint(x: ox + tailSweep * 0.55, y: oy + h + 0.5)
            )
            p.addLine(to: CGPoint(x: ox + w - r, y: oy + h))
            p.addQuadCurve(to: CGPoint(x: ox + w, y: oy + h - r), control: CGPoint(x: ox + w, y: oy + h))
            p.addLine(to: CGPoint(x: ox + w, y: oy + r))
            p.addQuadCurve(to: CGPoint(x: ox + w - r, y: oy), control: CGPoint(x: ox + w, y: oy))
            p.closeSubpath()
        }
        return p
    }
}

// MARK: - Centered & Leading Wrapping Flow Layouts for Massive Editorial Words

private struct KineticCenteredFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 14
    var verticalSpacing: CGFloat = 6

    private struct Row {
        var indices: [Int]
        var sizes: [CGSize]
        var width: CGFloat
        var height: CGFloat
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var curIndices: [Int] = []
        var curSizes: [CGSize] = []
        var curW: CGFloat = 0
        var curH: CGFloat = 0

        for (i, sub) in subviews.enumerated() {
            let s = sub.sizeThatFits(.unspecified)
            if !curIndices.isEmpty && curW + horizontalSpacing + s.width > maxWidth {
                rows.append(Row(indices: curIndices, sizes: curSizes, width: curW, height: curH))
                curIndices = [i]
                curSizes = [s]
                curW = s.width
                curH = s.height
            } else {
                curW = curIndices.isEmpty ? s.width : curW + horizontalSpacing + s.width
                curH = max(curH, s.height)
                curIndices.append(i)
                curSizes.append(s)
            }
        }
        if !curIndices.isEmpty {
            rows.append(Row(indices: curIndices, sizes: curSizes, width: curW, height: curH))
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let limit = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: limit, subviews: subviews)
        let totalH = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * verticalSpacing
        let maxW = rows.map(\.width).max() ?? 0
        return CGSize(width: limit.isFinite ? min(limit, maxW) : maxW, height: max(0, totalH))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = computeRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX + (bounds.width - row.width) * 0.5
            for (k, subIdx) in row.indices.enumerated() {
                let s = row.sizes[k]
                let yOffset = (row.height - s.height) * 0.5
                subviews[subIdx].place(at: CGPoint(x: x, y: y + yOffset), proposal: ProposedViewSize(s))
                x += s.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }
}

private struct KineticLeadingFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 12
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let limit = proposal.width ?? .infinity
        var rowW: CGFloat = 0
        var rowH: CGFloat = 0
        var totalH: CGFloat = 0
        var maxW: CGFloat = 0

        for sub in subviews {
            let s = sub.sizeThatFits(.unspecified)
            if rowW > 0 && rowW + horizontalSpacing + s.width > limit {
                totalH += rowH + verticalSpacing
                maxW = max(maxW, rowW)
                rowW = s.width
                rowH = s.height
            } else {
                rowW = rowW == 0 ? s.width : rowW + horizontalSpacing + s.width
                rowH = max(rowH, s.height)
            }
        }
        totalH += rowH
        maxW = max(maxW, rowW)
        return CGSize(width: limit.isFinite ? limit : maxW, height: max(0, totalH))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowH: CGFloat = 0

        for sub in subviews {
            let s = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX {
                x = bounds.minX
                y += rowH + verticalSpacing
                rowH = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + horizontalSpacing
            rowH = max(rowH, s.height)
        }
    }
}

// MARK: - Apple-Commercial Motion-Blur + Glide Scene Transition

private struct KineticMotionBlurModifier: ViewModifier {
    let offsetY: CGFloat
    let scale: CGFloat
    let blur: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .offset(y: offsetY)
            .blur(radius: blur)
            .opacity(opacity)
    }
}

private extension AnyTransition {
    static var kineticMotionBlur: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: KineticMotionBlurModifier(offsetY: 32, scale: 0.935, blur: 11, opacity: 0),
                identity: KineticMotionBlurModifier(offsetY: 0, scale: 1.0, blur: 0, opacity: 1)
            ),
            removal: .modifier(
                active: KineticMotionBlurModifier(offsetY: -24, scale: 1.03, blur: 9, opacity: 0),
                identity: KineticMotionBlurModifier(offsetY: 0, scale: 1.0, blur: 0, opacity: 1)
            )
        )
    }
}
