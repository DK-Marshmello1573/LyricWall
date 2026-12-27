import AppKit
import SwiftUI

struct LiveOSThemeView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    var safeInsets: EdgeInsets

    @State private var animatedVideoReady = false
    @State private var cachedEvents: [Int: LyricContextEvent] = [:]
    @State private var cachedCues: [LyricCueEvent] = []
    @State private var cachedTrackKey: String = ""

    @State private var activeWidget: ContextualWidgetKind = .ambientAudio
    @State private var activeWidgetTrigger: Int = 0
    @State private var activeNotification: ContextualNotification? = nil
    @State private var activeNotificationID: String = ""
    @State private var activeSiriPopup: SiriPopupEvent? = nil
    @State private var activeSiriPopupID: Int = -1
    @State private var activeIslandEvent: DynamicIslandEvent? = nil
    @State private var lastProcessedCueID: String = ""
    @State private var lastNotificationApp: String = ""
    @State private var lastNotificationLineID: Int = -99
    @State private var lastNotificationTime: CFTimeInterval = 0
    @State private var lastSiriLineID: Int = -99
    @State private var lastSiriTime: CFTimeInterval = 0
    @State private var notificationDismissTask: Task<Void, Never>? = nil
    @State private var siriDismissTask: Task<Void, Never>? = nil
    @State private var islandDismissTask: Task<Void, Never>? = nil
    @State private var contextAnalysisTask: Task<Void, Never>? = nil

    var body: some View {
        let style = LiveOSStyle.from(palette: state.palette)
        let animatedURL = settings.preferAnimatedArtwork
            ? state.animatedArtworkURL(preferTall: settings.preferTallAnimatedArtwork)
            : nil

        // Pause animation timeline when playback is paused to drop idle CPU usage to near zero
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !state.isPlaying)) { timeline in
            let now = timeline.date
            let songTime = currentSongTime()
            let audio = AudioSpectrumMonitor.shared.snapshot()
            let lines = state.lyrics.lines
            let activeIdx = findActiveLineIndex(lines: lines, at: songTime)
            let activeLine = (activeIdx >= 0 && activeIdx < lines.count) ? lines[activeIdx] : nil
            let activeCue = findActiveCue(cues: cachedCues, at: songTime)
            let activeEvent = activeLine.map { event(for: $0) }
            let accentColor = activeCue?.highlightAccentHex.map { Color(hex: $0) }
                ?? activeEvent?.highlightAccentHex.map { Color(hex: $0) }
                ?? style.accent

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let sidePad = max(28, min(54, w * 0.036))
                let leftWidth = max(290, min(420, w * 0.34))

                ZStack(alignment: .top) {
                    // 1. Adaptive frosted atmospheric backdrop derived from album art
                    liveOSBackdrop(style: style, size: geo.size)

                    // 2. Main split layout
                    VStack(spacing: 0) {
                        // Top status bar + morphing Dynamic Island
                        topStatusBar(
                            date: now,
                            style: style,
                            islandEvent: activeIslandEvent,
                            songTime: songTime,
                            accentColor: accentColor,
                            audioLevels: audio.bands,
                            hasLiveAudio: audio.hasLiveAudio
                        )
                        .padding(.horizontal, sidePad)
                        .padding(.top, max(16, safeInsets.top - 10))
                        .padding(.bottom, max(14, h * 0.02))

                        // Content columns
                        HStack(alignment: .center, spacing: max(30, w * 0.042)) {
                            // LEFT COLUMN: Artwork Card + Scrubber Card + Contextual Live Widget
                            VStack(spacing: 14) {
                                artworkCard(
                                    width: leftWidth,
                                    height: max(180, min(260, h * 0.30)),
                                    style: style,
                                    animatedURL: animatedURL,
                                    songTime: songTime
                                )

                                nowPlayingScrubberCard(style: style, songTime: songTime, accentColor: accentColor)

                                if settings.liveOSShowWidgets {
                                    ContextualLiveWidgetView(
                                        kind: activeWidget,
                                        style: style,
                                        triggerKey: activeWidgetTrigger,
                                        isPlaying: state.isPlaying,
                                        songTime: songTime,
                                        audioLevels: audio.bands,
                                        hasLiveAudio: audio.hasLiveAudio
                                    )
                                    .transition(
                                        .opacity.combined(with: .scale(scale: 0.96))
                                    )
                                    .id(activeWidget.category?.rawValue ?? "ambient")
                                }
                            }
                            .frame(width: leftWidth)

                            // RIGHT COLUMN: Apple-Motion Lyrics with Color Word Highlight & Popping Emojis
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 7) {
                                    Text("Lyrics")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(style.secondaryText)
                                    Text(state.lyrics.syncMode == .wordSynced ? "LIVE" : "SYNC")
                                        .font(.system(size: 9, weight: .bold, design: .rounded))
                                        .tracking(0.6)
                                        .foregroundColor(style.primaryText.opacity(0.85))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(style.trackFill))
                                    Spacer()
                                }
                                .padding(.leading, 4)

                                LiveOSLyricsColumnView(
                                    lines: lines,
                                    syncMode: state.lyrics.syncMode,
                                    activeIndex: activeIdx,
                                    songTime: songTime,
                                    fontScale: settings.fontScale,
                                    blurIntensity: settings.blurIntensity,
                                    showEmojis: settings.liveOSShowEmojis,
                                    style: style,
                                    eventProvider: { event(for: $0) }
                                )
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .padding(.horizontal, sidePad)
                        .padding(.bottom, max(24, safeInsets.bottom))
                    }
                    .frame(width: w, height: h)

                    // 3. Top-center Siri Pop-up Overlay (when "ask siri" / "siri" is sung)
                    if settings.liveOSShowSiriPopup, let siri = activeSiriPopup {
                        SiriTopPopupBanner(
                            event: siri,
                            style: style,
                            songTime: songTime,
                            triggerID: activeSiriPopupID
                        )
                        .padding(.top, max(62, safeInsets.top + 38))
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .top).combined(with: .scale(scale: 0.85, anchor: .top)).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            )
                        )
                        .allowsHitTesting(false)
                    }

                    // 4. Floating iOS-Style Contextual Notification Banner (top-right)
                    if settings.liveOSShowNotifications, let notif = activeNotification {
                        HStack {
                            Spacer()
                            FloatingNotificationBanner(notification: notif, style: style)
                                .id(activeNotificationID)
                                .transition(
                                    .asymmetric(
                                        insertion: .move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.90, anchor: .topTrailing)),
                                        removal: .move(edge: .top).combined(with: .opacity)
                                    )
                                )
                        }
                        .padding(.top, max(54, safeInsets.top + 30))
                        .padding(.trailing, sidePad)
                        .allowsHitTesting(false)
                    }

                    // 4. Subtle Live OS watermark pill bottom-right
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            HStack(spacing: 5) {
                                Image(systemName: "waveform")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(accentColor)
                                Text("LyricWall · Live OS")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(style.secondaryText)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(style.isDark ? Color.black.opacity(0.32) : Color.white.opacity(0.62))
                            )
                        }
                        .padding(.trailing, sidePad)
                        .padding(.bottom, max(16, safeInsets.bottom - 4))
                    }
                    .allowsHitTesting(false)

                    // 5. Idle dim overlay when paused
                    if !state.isPlaying && settings.idleBehavior == .dim {
                        Color.black.opacity(0.24)
                            .animation(.easeInOut(duration: 0.5), value: state.isPlaying)
                            .allowsHitTesting(false)
                    }
                }
                .onChange(of: activeCue?.id) { _, _ in
                    handleCueChange(activeCue)
                }
                .onChange(of: activeLine?.id) { _, _ in
                    handleCalmLineSettle(activeLine: activeLine, activeCue: activeCue)
                }
                .onChange(of: state.lyrics.trackKey) { _, newKey in
                    rebuildContextCache(trackKey: newKey)
                }
                .onChange(of: state.lyrics.lines.count) { _, _ in
                    rebuildContextCache(trackKey: state.lyrics.trackKey)
                }
                .onAppear {
                    rebuildContextCache(trackKey: state.lyrics.trackKey)
                    handleCueChange(activeCue)
                    if state.isPlaying {
                        AudioSpectrumMonitor.shared.start()
                    }
                }
                .onDisappear {
                    contextAnalysisTask?.cancel()
                    AudioSpectrumMonitor.shared.stop()
                }
                .onChange(of: state.isPlaying) { _, playing in
                    if playing {
                        AudioSpectrumMonitor.shared.start()
                    } else {
                        AudioSpectrumMonitor.shared.stop()
                    }
                }
            }
        }
        .ignoresSafeArea()
        .onChange(of: animatedURL) { _, newValue in
            if newValue == nil {
                animatedVideoReady = false
            }
        }
    }

    // MARK: - Backdrop

    @ViewBuilder
    private func liveOSBackdrop(style: LiveOSStyle, size: CGSize) -> some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: state.palette.deep.darkened(by: style.isDark ? 0.65 : 1.05).swiftUIColor, location: 0.0),
                    .init(color: state.palette.mid.darkened(by: style.isDark ? 0.78 : 1.15).swiftUIColor, location: 0.55),
                    .init(color: state.palette.accent.darkened(by: style.isDark ? 0.58 : 1.0).swiftUIColor, location: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if let img = state.artworkImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .blur(radius: 105)
                    .saturation(style.isDark ? 1.35 : 1.18)
                    .opacity(style.isDark ? 0.44 : 0.36)
                    .clipped()
                    .animation(.easeInOut(duration: 0.9), value: state.albumVisualKey)
            }

            if !style.isDark {
                Color.white.opacity(0.62)
            } else {
                RadialGradient(
                    colors: [
                        state.palette.accent.swiftUIColor.opacity(0.28),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.78, y: 0.18),
                    startRadius: 20,
                    endRadius: size.width * 0.6
                )
                Color.black.opacity(0.22)
            }
        }
    }

    // MARK: - Top Status Bar & Morphing Dynamic Island

    private func topStatusBar(
        date: Date,
        style: LiveOSStyle,
        islandEvent: DynamicIslandEvent?,
        songTime: TimeInterval,
        accentColor: Color,
        audioLevels: [Float],
        hasLiveAudio: Bool
    ) -> some View {
        HStack {
            // Left: Time & Date
            HStack(spacing: 10) {
                Text(Self.timeFormatter.string(from: date))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(style.primaryText)
                Text(Self.dateFormatter.string(from: date))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(style.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center: Morphing Dynamic Island Pill (toggleable)
            if settings.liveOSShowDynamicIsland {
                DynamicIslandPill(
                    track: state.currentTrack,
                    artwork: state.artworkImage,
                    event: islandEvent,
                    isPlaying: state.isPlaying,
                    songTime: songTime,
                    accentColor: accentColor,
                    audioLevels: audioLevels,
                    hasLiveAudio: hasLiveAudio
                )
                .animation(.spring(response: 0.46, dampingFraction: 0.76), value: islandEvent)
            }

            // Right: Subtle handle / Live status
            HStack(spacing: 7) {
                if let source = state.currentTrack?.source {
                    Text(source.rawValue)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(style.secondaryText)
                }
                Circle()
                    .fill(state.isPlaying ? Color(hex: 0x30D158) : style.secondaryText.opacity(0.6))
                    .frame(width: 6, height: 6)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - Left Column Cards

    private func artworkCard(
        width: CGFloat,
        height: CGFloat,
        style: LiveOSStyle,
        animatedURL: URL?,
        songTime: TimeInterval
    ) -> some View {
        ZStack(alignment: .bottomLeading) {
            ZStack {
                if let img = state.artworkImage {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: width, height: height)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [state.palette.mid.swiftUIColor, state.palette.deep.swiftUIColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: width, height: height)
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
                .frame(width: width, height: height)
                .clipped()
                .opacity(animatedURL != nil && animatedVideoReady ? 1.0 : 0.0)
            }

            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.72)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack {
                HStack {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(state.isPlaying ? Color(hex: 0x30D158) : Color.white.opacity(0.5))
                            .frame(width: 6, height: 6)
                        Text(state.isPlaying ? "Now playing" : "Paused")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.42)))
                    Spacer()
                }
                Spacer()
                HStack(alignment: .bottom) {
                    Text("\((state.currentTrack?.artist ?? "ARTIST").uppercased()) · \((state.currentTrack?.title ?? "TRACK").uppercased())")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(.white.opacity(0.88))
                        .lineLimit(1)
                    Spacer()
                    Text(formatClock(songTime))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                }
            }
            .padding(12)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(style.isDark ? 0.16 : 0.65), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(style.isDark ? 0.34 : 0.12), radius: 24, x: 0, y: 12)
    }

    private func nowPlayingScrubberCard(style: LiveOSStyle, songTime: TimeInterval, accentColor: Color) -> some View {
        let dur = max(1, state.currentTrack?.duration ?? 1)
        let frac = max(0, min(1, songTime / dur))

        return FrostedGlassCard(style: style, cornerRadius: 20, padding: 15) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.currentTrack?.title ?? "Nothing Playing")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(style.primaryText)
                            .lineLimit(1)
                        Text(state.currentTrack?.artist ?? "Play Spotify or Apple Music")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(style.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                    if state.hasAnimatedArtwork {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(accentColor)
                    }
                }

                VStack(spacing: 4) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(style.trackFill)
                                .frame(height: 5)
                            Capsule()
                                .fill(style.primaryText)
                                .frame(width: max(4, g.size.width * CGFloat(frac)), height: 5)
                        }
                    }
                    .frame(height: 5)

                    HStack {
                        Text(formatShort(songTime))
                        Spacer()
                        Text("-\(formatShort(max(0, dur - songTime)))")
                    }
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(style.secondaryText)
                }

                HStack(spacing: 28) {
                    Spacer()
                    Image(systemName: "backward.fill")
                        .font(.system(size: 13))
                        .foregroundColor(style.primaryText.opacity(0.75))
                    Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17))
                        .foregroundColor(style.primaryText)
                    Image(systemName: "forward.fill")
                        .font(.system(size: 13))
                        .foregroundColor(style.primaryText.opacity(0.75))
                    Spacer()
                }
            }
        }
    }

    // MARK: - Word-Timed Cue Logic & Async Off-Main-Thread Caching

    private func rebuildContextCache(trackKey: String) {
        let lines = state.lyrics.lines
        let track = state.currentTrack
        let cacheSig = "\(trackKey)#\(lines.count)"
        guard cacheSig != cachedTrackKey else { return }
        cachedTrackKey = cacheSig

        // Cancel any previous song's analysis immediately — ZERO main-thread freeze on song switch!
        contextAnalysisTask?.cancel()
        cachedEvents = [:]
        cachedCues = []
        lastProcessedCueID = ""
        lastNotificationApp = ""
        lastNotificationLineID = -99
        lastNotificationTime = 0
        lastSiriLineID = -99
        lastSiriTime = 0
        activeWidget = .ambientAudio
        activeNotification = nil
        activeSiriPopup = nil
        activeIslandEvent = nil

        guard !lines.isEmpty else { return }

        contextAnalysisTask = Task.detached(priority: .userInitiated) {
            let timeline = LyricContextEngine.analyzeTrackTimeline(lines: lines, track: track)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard cachedTrackKey == cacheSig else { return }
                cachedEvents = timeline.lineEvents
                cachedCues = timeline.cues
                let currentCue = findActiveCue(cues: timeline.cues, at: currentSongTime())
                handleCueChange(currentCue)
            }
        }
    }

    private func event(for line: LyricLine) -> LyricContextEvent {
        // Never run heavy NLP synchronously inside SwiftUI body!
        if let cached = cachedEvents[line.id] {
            return cached
        }
        return LyricContextEvent(
            lineID: line.id,
            widget: .ambientAudio,
            notification: nil,
            siriPopup: nil,
            islandEvent: nil,
            wordEmojis: [],
            highlightAccentHex: nil,
            isImportantLine: false
        )
    }

    private func findActiveCue(cues: [LyricCueEvent], at songTime: TimeInterval) -> LyricCueEvent? {
        guard !cues.isEmpty else { return nil }
        let query = songTime + 0.04
        var match: LyricCueEvent? = nil
        for cue in cues {
            if cue.triggerTime <= query {
                match = cue
            } else {
                break
            }
        }
        return match
    }

    private func handleCalmLineSettle(activeLine: LyricLine?, activeCue: LyricCueEvent?) {
        guard let line = activeLine else { return }
        guard activeWidget != .ambientAudio else { return }
        if !settings.liveOSShowWidgets {
            withAnimation(.spring(response: 0.50, dampingFraction: 0.90)) {
                activeWidget = .ambientAudio
                activeWidgetTrigger += 1
            }
            return
        }
        // Keep the last contextual widget steady across up to 3 calm filler lines before gently settling
        if let cue = activeCue, (line.id - cue.lineID) >= 4 {
            withAnimation(.spring(response: 0.52, dampingFraction: 0.90)) {
                activeWidget = .ambientAudio
                activeWidgetTrigger += 1
            }
        }
    }

    private func handleCueChange(_ cue: LyricCueEvent?) {
        guard let cue else {
            if activeWidget != .ambientAudio {
                withAnimation(.spring(response: 0.50, dampingFraction: 0.90)) {
                    activeWidget = .ambientAudio
                    activeWidgetTrigger += 1
                }
            }
            return
        }
        guard cue.id != lastProcessedCueID else { return }
        lastProcessedCueID = cue.id

        // 1. Transition widget smoothly whenever an ENABLED contextual cue fires on its trigger keyword
        let widgetAllowed: Bool = {
            guard settings.liveOSShowWidgets else { return false }
            if let cat = cue.widget.category {
                return settings.isWidgetEnabled(cat)
            }
            return false
        }()

        if widgetAllowed && cue.widget != .ambientAudio {
            let isSameCategory = (cue.widget.category != nil && cue.widget.category == activeWidget.category)
            if isSameCategory {
                // Update content smoothly IN PLACE (stacks new iMessage bubbles & keeps Timers ticking without bounce!)
                withAnimation(.easeInOut(duration: 0.24)) {
                    activeWidget = cue.widget
                }
            } else {
                withAnimation(.spring(response: 0.44, dampingFraction: 0.88)) {
                    activeWidget = cue.widget
                    activeWidgetTrigger += 1
                }
            }
        }

        // 2. Dynamic Island morph (respects disabled widget categories)
        let islandCategoryAllowed = cue.widget.category.map { !settings.liveOSDisabledWidgets.contains($0.rawValue) } ?? true
        if settings.liveOSShowDynamicIsland, islandCategoryAllowed, let island = cue.islandEvent {
            islandDismissTask?.cancel()
            withAnimation(.spring(response: 0.44, dampingFraction: 0.74)) {
                activeIslandEvent = island
            }
            islandDismissTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_800_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.48, dampingFraction: 0.80)) {
                    activeIslandEvent = nil
                }
            }
        }

        // 3. Top-center Siri Pop-up (deduplicated across back-to-back cues)
        if settings.liveOSShowSiriPopup, !settings.liveOSDisabledWidgets.contains(LiveOSWidgetCategory.siri.rawValue), let siri = cue.siriPopup {
            let now = CACurrentMediaTime()
            let isRepeat = (cue.lineID - lastSiriLineID <= 2) && (now - lastSiriTime < 6.0)
            if !isRepeat {
                lastSiriLineID = cue.lineID
                lastSiriTime = now
                siriDismissTask?.cancel()
                withAnimation(.spring(response: 0.44, dampingFraction: 0.76)) {
                    activeSiriPopup = siri
                    activeSiriPopupID = cue.id.hashValue
                }
                siriDismissTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 3_600_000_000)
                    guard !Task.isCancelled else { return }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                        activeSiriPopup = nil
                    }
                }
            }
        }

        // 4. Floating iOS Notification Banner (triggers on exact keyword, respects category toggles & deduplicates!)
        if settings.liveOSShowNotifications, let notif = cue.notification {
            let notifCategory = notif.category ?? cue.widget.category
            let notifAllowed = notifCategory.map { !settings.liveOSDisabledWidgets.contains($0.rawValue) } ?? true
            if notifAllowed {
                let now = CACurrentMediaTime()
                let sameApp = (notif.appLabel == lastNotificationApp)
                let isBackToBack = sameApp && ((cue.lineID - lastNotificationLineID <= 4) || (now - lastNotificationTime < 10.0))
                let isHighPriority = ["PHONE", "MESSAGES", "SOS", "FACETIME", "TIMER"].contains(notif.appLabel)
                let tooRapidOther = !sameApp && !isHighPriority && (now - lastNotificationTime < 0.85)

                if !isBackToBack && !tooRapidOther {
                    lastNotificationApp = notif.appLabel
                    lastNotificationLineID = cue.lineID
                    lastNotificationTime = now
                    notificationDismissTask?.cancel()
                    withAnimation(.spring(response: 0.44, dampingFraction: 0.76)) {
                        activeNotification = notif
                        activeNotificationID = cue.id
                    }
                    notificationDismissTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 2_900_000_000)
                        guard !Task.isCancelled else { return }
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                            activeNotification = nil
                        }
                    }
                } else if isBackToBack {
                    lastNotificationLineID = cue.lineID
                }
            }
        }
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
        let query = songTime + 0.06
        var idx = 0
        for i in 0..<lines.count {
            if lines[i].startTime <= query {
                idx = i
            } else {
                break
            }
        }
        return idx
    }

    private func formatShort(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func formatClock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm"
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE MMM d"
        return f
    }()
}

// MARK: - Dynamic Island Pill

private struct DynamicIslandPill: View {
    let track: TrackInfo?
    let artwork: NSImage?
    let event: DynamicIslandEvent?
    let isPlaying: Bool
    let songTime: TimeInterval
    let accentColor: Color
    var audioLevels: [Float] = []
    var hasLiveAudio: Bool = false

    var body: some View {
        HStack(spacing: event != nil ? 12 : 9) {
            if let ev = event {
                HStack(spacing: 6) {
                    if let emoji = ev.emoji {
                        Text(emoji)
                            .font(.system(size: 13))
                    } else if let sym = ev.symbolName {
                        Image(systemName: sym)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(hex: ev.accentHex))
                    }
                    Text(ev.leadingText)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                }

                Spacer(minLength: 18)

                Text(ev.trailingText)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(Color(hex: ev.accentHex))
                    .lineLimit(1)
            } else {
                Group {
                    if let img = artwork {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Circle().fill(accentColor.opacity(0.6))
                    }
                }
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 0) {
                    Text(track?.title ?? "LyricWall")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(track?.artist ?? "Live")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                }
                .frame(maxWidth: 115, alignment: .leading)

                HStack(spacing: 2.5) {
                    ForEach(0..<4, id: \.self) { i in
                        let h: CGFloat = {
                            if isPlaying && hasLiveAudio && audioLevels.count >= 16 {
                                let lvl = Double(audioLevels[i * 4 + 1])
                                return CGFloat(max(4, 4 + lvl * 12))
                            }
                            return isPlaying ? CGFloat(5 + 9 * abs(sin(songTime * 5.8 + Double(i) * 1.1))) : 4
                        }()
                        Capsule()
                            .fill(accentColor)
                            .frame(width: 2.5, height: h)
                            .animation(.easeOut(duration: 0.08), value: h)
                    }
                }
            }
        }
        .padding(.horizontal, event != nil ? 16 : 12)
        .frame(height: 36)
        .frame(minWidth: event != nil ? 230 : 185)
        .background(Capsule().fill(Color.black))
        .overlay(
            Capsule()
                .strokeBorder(
                    event.map { Color(hex: $0.accentHex, opacity: 0.45) } ?? Color.white.opacity(0.14),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.35), radius: 14, y: 6)
    }
}

// MARK: - Floating iOS Notification Banner

private struct FloatingNotificationBanner: View {
    let notification: ContextualNotification
    let style: LiveOSStyle

    var body: some View {
        let accent = Color(hex: notification.accentHex)
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(accent.opacity(0.22))
                    .frame(width: 34, height: 34)
                if let emoji = notification.emoji {
                    Text(emoji)
                        .font(.system(size: 17))
                } else {
                    Image(systemName: notification.symbolName)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(accent)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(notification.appLabel)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.5)
                        .foregroundColor(accent)
                    Text("· now")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(style.secondaryText)
                }
                Text(notification.title)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(style.primaryText)
                    .lineLimit(1)
                Text(notification.subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 280)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(style.isDark ? .ultraThinMaterial : .regularMaterial)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(style.isDark ? Color.black.opacity(0.35) : Color.white.opacity(0.65))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(accent.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(style.isDark ? 0.36 : 0.14), radius: 20, y: 10)
    }
}

// MARK: - Live OS Scrolling Lyrics Column with Animated Words & Emoji Pops

private struct LiveOSLyricsColumnView: View {
    let lines: [LyricLine]
    let syncMode: LyricsSyncMode
    let activeIndex: Int
    let songTime: TimeInterval
    let fontScale: Double
    let blurIntensity: Double
    let showEmojis: Bool
    let style: LiveOSStyle
    let eventProvider: (LyricLine) -> LyricContextEvent

    var body: some View {
        GeometryReader { geo in
            let fontSize = max(24, min(52, min(geo.size.width * 0.056, geo.size.height * 0.058))) * CGFloat(fontScale)

            if lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(syncMode == .instrumental ? "Instrumental" : (syncMode == .loading ? "Loading lyrics…" : "No synced lyrics found"))
                        .font(.system(size: fontSize * 0.72, weight: .bold))
                        .foregroundColor(style.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                let startIdx = max(0, activeIndex - 2)
                let endIdx = min(lines.count - 1, activeIndex + 4)

                ZStack(alignment: .leading) {
                    VStack(alignment: .leading, spacing: fontSize * 0.56) {
                        ForEach(startIdx...endIdx, id: \.self) { idx in
                            let line = lines[idx]
                            let dist = abs(idx - activeIndex)
                            let isActive = idx == activeIndex
                            let ev = eventProvider(line)
                            let accent = ev.highlightAccentHex.map { Color(hex: $0) } ?? style.accent

                            LiveOSLyricLineRow(
                                line: line,
                                isActive: isActive,
                                isPast: idx < activeIndex,
                                distance: dist,
                                songTime: songTime,
                                fontSize: fontSize,
                                maxWidth: max(180, geo.size.width - 8),
                                blurIntensity: blurIntensity,
                                style: style,
                                accent: accent,
                                wordEmojis: showEmojis ? ev.wordEmojis : [],
                                cachedTimedWords: ev.timedWords
                            )
                            .id(line.id)
                        }
                    }
                    .frame(width: max(180, geo.size.width - 8), alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .animation(.spring(response: 0.56, dampingFraction: 0.84), value: activeIndex)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                .clipped()
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .white, location: 0.14),
                            .init(color: .white, location: 0.84),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
    }
}

private struct LiveOSLyricLineRow: View {
    let line: LyricLine
    let isActive: Bool
    let isPast: Bool
    let distance: Int
    let songTime: TimeInterval
    let fontSize: CGFloat
    let maxWidth: CGFloat
    let blurIntensity: Double
    let style: LiveOSStyle
    let accent: Color
    let wordEmojis: [LyricWordEmoji]
    let cachedTimedWords: [LyricTimedWord]

    var body: some View {
        let opacity: Double = {
            if isActive { return 1.0 }
            switch distance {
            case 1: return 0.36
            case 2: return 0.24
            default: return 0.14
            }
        }()

        let blurRadius: CGFloat = {
            if isActive { return 0 }
            return CGFloat(min(6.0, Double(distance) * 1.45 * blurIntensity))
        }()

        let tokens = computeWordTimings()
        let emojiLookup = Dictionary(uniqueKeysWithValues: wordEmojis.map { ($0.wordIndex, $0.emoji) })

        FlowWrapLayout(horizontalSpacing: fontSize * 0.28, verticalSpacing: fontSize * 0.18) {
            ForEach(Array(tokens.enumerated()), id: \.offset) { idx, item in
                let state = wordState(for: item)
                let isCurrent = isActive && state == .current
                let isSung = isActive && (state == .sung || state == .current)
                let emoji = emojiLookup[idx]
                let colorMatch = LyricColorWordResolver.resolve(word: item.text, isDarkBackground: style.isDark)
                let resolvedColor: Color = {
                    if let match = colorMatch, isSung {
                        return Color(hex: match.hex)
                    }
                    if isCurrent { return accent }
                    if isSung { return style.primaryText }
                    return isActive ? style.primaryText.opacity(0.32) : style.primaryText
                }()
                let resolvedShadowColor: Color = {
                    if let match = colorMatch, isSung {
                        if let halo = match.contrastShadowHex {
                            return Color(hex: halo).opacity(match.contrastShadowOpacity)
                        }
                        return Color(hex: match.hex).opacity(isCurrent ? 0.62 : 0.32)
                    }
                    return isCurrent ? accent.opacity(0.55) : .clear
                }()
                let resolvedShadowRadius: CGFloat = {
                    if let match = colorMatch, isSung {
                        return match.contrastShadowHex != nil ? 6 : (isCurrent ? 14 : 7)
                    }
                    return isCurrent ? 14 : 0
                }()

                HStack(spacing: 2) {
                    Text(item.text)
                        .font(.system(size: fontSize, weight: .heavy))
                        .foregroundColor(resolvedColor)
                        .shadow(color: resolvedShadowColor, radius: resolvedShadowRadius)
                        .scaleEffect(isCurrent ? 1.05 : 1.0, anchor: .bottomLeading)
                        .offset(y: isCurrent ? -2.0 : 0)
                        .animation(.spring(response: 0.30, dampingFraction: 0.72), value: isCurrent)

                    if let emoji, isActive && (state == .current || state == .sung) {
                        Text(emoji)
                            .font(.system(size: fontSize * 0.76))
                            .offset(y: isCurrent ? -fontSize * 0.22 : -fontSize * 0.10)
                            .rotationEffect(.degrees(isCurrent ? 8 : -3))
                            .transition(.scale(scale: 0.25).combined(with: .opacity))
                            .animation(.spring(response: 0.38, dampingFraction: 0.60), value: isSung)
                    }
                }
            }
        }
        .frame(width: maxWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(opacity)
        .blur(radius: blurRadius)
        .scaleEffect(isActive ? 1.0 : max(0.92, 1.0 - CGFloat(distance) * 0.025), anchor: .leading)
    }

    private enum WordState {
        case upcoming
        case current
        case sung
    }

    private struct TimedToken {
        let text: String
        let start: TimeInterval
        let end: TimeInterval
    }

    private func wordState(for item: TimedToken) -> WordState {
        if songTime < item.start { return .upcoming }
        if songTime <= item.end { return .current }
        return .sung
    }

    private func computeWordTimings() -> [TimedToken] {
        let source = cachedTimedWords.isEmpty ? LyricContextEngine.wordTimings(for: line) : cachedTimedWords
        return source.map { TimedToken(text: $0.text, start: $0.start, end: $0.end) }
    }
}

// MARK: - Lightweight Wrapping Flow Layout (macOS 14+)

private struct FlowWrapLayout: Layout {
    var horizontalSpacing: CGFloat = 10
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if rowWidth > 0 && rowWidth + horizontalSpacing + size.width > maxWidth {
                totalHeight += rowHeight + verticalSpacing
                maxRowWidth = max(maxRowWidth, rowWidth)
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth = rowWidth == 0 ? size.width : rowWidth + horizontalSpacing + size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        totalHeight += rowHeight
        maxRowWidth = max(maxRowWidth, rowWidth)
        let finalWidth = maxWidth.isFinite ? maxWidth : maxRowWidth
        return CGSize(width: finalWidth, height: max(0, totalHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
