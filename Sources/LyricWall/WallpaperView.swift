import AppKit
import SwiftUI

struct LoopingVideoRepresentable: NSViewRepresentable {
    let url: URL?
    let shouldPlay: Bool
    let onReadyChange: (Bool) -> Void

    func makeNSView(context: Context) -> LoopingVideoNSView {
        LoopingVideoNSView(frame: .zero)
    }

    func updateNSView(_ nsView: LoopingVideoNSView, context: Context) {
        nsView.configure(url: url, shouldPlay: shouldPlay, onReadyChange: onReadyChange)
    }

    static func dismantleNSView(_ nsView: LoopingVideoNSView, coordinator: ()) {
        nsView.tearDown()
    }
}

struct LyricsStageRepresentable: NSViewRepresentable {
    let document: LyricsDocument
    let isPlaying: Bool
    let anchorPosition: TimeInterval
    let anchorTime: CFTimeInterval
    let trackDuration: TimeInterval
    let fontScale: Double
    let blurIntensity: Double
    let lyricsOffset: Double
    let useWordSyncInterpolation: Bool
    let palette: ArtworkPalette
    let visualEffect: LyricVisualEffect
    let visualEffectColorMode: VisualEffectColorMode
    let visualEffectIntensity: Double

    func makeNSView(context: Context) -> LyricsStageNSView {
        LyricsStageNSView(frame: .zero)
    }

    func updateNSView(_ nsView: LyricsStageNSView, context: Context) {
        nsView.update(
            document: document,
            isPlaying: isPlaying,
            anchorPosition: anchorPosition,
            anchorTime: anchorTime,
            trackDuration: trackDuration,
            fontScale: fontScale,
            blurIntensity: blurIntensity,
            lyricsOffset: lyricsOffset,
            useWordSyncInterpolation: useWordSyncInterpolation,
            palette: palette,
            visualEffect: visualEffect,
            visualEffectColorMode: visualEffectColorMode,
            visualEffectIntensity: visualEffectIntensity
        )
    }

    static func dismantleNSView(_ nsView: LyricsStageNSView, coordinator: ()) {
        nsView.stopDisplayLink()
    }
}

struct WallpaperView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    var safeInsets: EdgeInsets = EdgeInsets(top: 24, leading: 28, bottom: 24, trailing: 28)
    @State private var animatedVideoReady = false
    @State private var driftPhase = false

    var body: some View {
        Group {
            switch settings.wallpaperTheme {
            case .classic:
                classicWallpaperBody
            case .liveOS:
                if state.currentTrack == nil {
                    idleStateView(palette: state.palette)
                        .ignoresSafeArea()
                } else {
                    LiveOSThemeView(state: state, settings: settings, safeInsets: safeInsets)
                }
            case .terminal:
                TerminalStylePreviewCanvas(state: state, settings: settings)
            case .kineticEdit:
                if state.currentTrack == nil {
                    idleStateView(palette: state.palette)
                        .ignoresSafeArea()
                } else {
                    KineticEditThemeView(state: state, settings: settings, safeInsets: safeInsets)
                }
            }
        }
        .animation(.easeInOut(duration: 0.35), value: settings.wallpaperTheme)
    }

    private var classicWallpaperBody: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let artWidth = max(h * 0.72, min(w * 0.72, w * CGFloat(settings.artworkWidthFraction)))
            let palette = state.palette

            ZStack(alignment: .leading) {
                // 1. Rich atmospheric gradient backdrop derived from the album artwork
                ambientBackdrop(palette: palette, size: geo.size)

                // 2. Left album artwork (static high-res + Apple Music animated HLS crossfade)
                //    with a silky feathered right edge that dissolves seamlessly into the lyrics side
                artworkLayer(width: artWidth, height: h, palette: palette)

                // 3. Soft vertical seam blend over the right third of the artwork for zero hard edge
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: palette.edge.swiftUIColor.opacity(0.0), location: 0.34),
                        .init(color: palette.edge.swiftUIColor.opacity(0.32), location: 0.45),
                        .init(color: palette.mid.swiftUIColor.opacity(0.55), location: 0.54),
                        .init(color: palette.deep.swiftUIColor.opacity(0.32), location: 0.76),
                        .init(color: palette.deep.darkened(by: 0.62).swiftUIColor.opacity(0.58), location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .allowsHitTesting(false)

                // 4. Right-side real-time word-synced lyrics stage (matching the concept layout!)
                HStack(spacing: 0) {
                    Spacer()
                        .frame(width: w * max(0.46, min(0.62, CGFloat(settings.artworkWidthFraction) - 0.015)))

                    LyricsStageRepresentable(
                        document: state.lyrics,
                        isPlaying: state.isPlaying,
                        anchorPosition: state.anchorPosition,
                        anchorTime: state.anchorTime,
                        trackDuration: state.currentTrack?.duration ?? 0,
                        fontScale: settings.fontScale,
                        blurIntensity: settings.blurIntensity,
                        lyricsOffset: settings.lyricsOffset,
                        useWordSyncInterpolation: settings.useWordSyncInterpolation,
                        palette: palette,
                        visualEffect: settings.visualEffect,
                        visualEffectColorMode: settings.visualEffectColorMode,
                        visualEffectIntensity: settings.visualEffectIntensity
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.trailing, max(36, w * 0.035))
                }

                // 5. Optional subtle metadata chip (positionable & Dock/Menu-Bar aware)
                if settings.showSubtleMetadata, let track = state.currentTrack {
                    ZStack(alignment: settings.badgePosition.alignment) {
                        Color.clear
                        HStack(spacing: 8) {
                            Image(systemName: track.source.symbolName)
                                .font(.system(size: 11, weight: .semibold))
                            Text("\(track.title)  ·  \(track.artist)")
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                            if state.lyrics.syncMode == .wordSynced {
                                Circle()
                                    .fill(Color.white.opacity(0.8))
                                    .frame(width: 4, height: 4)
                                Text("WORD SYNC")
                                    .font(.system(size: 9, weight: .bold))
                                    .tracking(0.8)
                                    .opacity(0.7)
                            }
                        }
                        .foregroundColor(.white.opacity(0.76))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.30))
                        .clipShape(Capsule())
                        .padding(.top, safeInsets.top)
                        .padding(.bottom, safeInsets.bottom)
                        .padding(.leading, safeInsets.leading)
                        .padding(.trailing, safeInsets.trailing)
                    }
                    .frame(width: w, height: h)
                    .allowsHitTesting(false)
                    .animation(.easeInOut(duration: 0.25), value: settings.badgePosition)
                }

                // 6. Idle dim overlay when paused
                if !state.isPlaying && settings.idleBehavior == .dim {
                    Color.black.opacity(0.28)
                        .animation(.easeInOut(duration: 0.6), value: state.isPlaying)
                }

                // 7. No-track calm welcome state
                if state.currentTrack == nil {
                    idleStateView(palette: palette)
                }
            }
            .frame(width: w, height: h)
            .clipped()
            .onAppear {
                if settings.backgroundDrift {
                    withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) {
                        driftPhase.toggle()
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func ambientBackdrop(palette: ArtworkPalette, size: CGSize) -> some View {
        ZStack {
            // Base deep tone matching artwork
            LinearGradient(
                stops: [
                    .init(color: palette.edge.darkened(by: 0.85).swiftUIColor, location: 0.0),
                    .init(color: palette.mid.swiftUIColor, location: 0.52),
                    .init(color: palette.deep.darkened(by: 0.72).swiftUIColor, location: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Heavily blurred extended copy of album artwork underneath for natural hue continuity
            if let img = state.artworkImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .blur(radius: 95)
                    .saturation(1.25)
                    .opacity(0.42)
                    .clipped()
                    .animation(.easeInOut(duration: 0.9), value: state.albumVisualKey)
            }

            // Soft upper-right luminous wash (matches the lighter slate-blue glow in the concept top-right!)
            RadialGradient(
                colors: [
                    palette.accent.swiftUIColor.opacity(0.68),
                    palette.mid.swiftUIColor.opacity(0.32),
                    Color.clear
                ],
                center: driftPhase && settings.backgroundDrift
                    ? UnitPoint(x: 0.82, y: 0.14)
                    : UnitPoint(x: 0.90, y: 0.24),
                startRadius: 20,
                endRadius: size.width * 0.62
            )

            // Soft lower-right darkening for crisp lyric legibility
            RadialGradient(
                colors: [
                    palette.deep.darkened(by: 0.45).swiftUIColor.opacity(0.88),
                    Color.clear
                ],
                center: driftPhase && settings.backgroundDrift
                    ? UnitPoint(x: 0.72, y: 0.88)
                    : UnitPoint(x: 0.65, y: 0.82),
                startRadius: 40,
                endRadius: size.width * 0.58
            )
        }
        .animation(.easeInOut(duration: 1.1), value: palette)
    }

    @ViewBuilder
    private func artworkLayer(width: CGFloat, height: CGFloat, palette: ArtworkPalette) -> some View {
        let animatedURL = settings.preferAnimatedArtwork
            ? state.animatedArtworkURL(preferTall: settings.preferTallAnimatedArtwork)
            : nil

        ZStack {
            if let img = state.artworkImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width, height: height)
                    .clipped()
                    .transition(.opacity)
                    .id(state.albumVisualKey)
            } else {
                palette.deep.swiftUIColor
                    .frame(width: width, height: height)
            }

            // Keep the video player view permanently mounted so same-album track switches
            // never interrupt or restart the looping animated artwork.
            LoopingVideoRepresentable(
                url: animatedURL,
                shouldPlay: state.isPlaying || settings.idleBehavior == .keep,
                onReadyChange: { ready in
                    withAnimation(.easeInOut(duration: 0.5)) {
                        animatedVideoReady = ready
                    }
                }
            )
            .frame(width: width, height: height)
            .clipped()
            .opacity(animatedURL != nil && animatedVideoReady ? 1.0 : 0.0)
        }
        .frame(width: width, height: height)
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .white, location: 0.0),
                    .init(color: .white, location: 0.58),
                    .init(color: .white.opacity(0.88), location: 0.70),
                    .init(color: .white.opacity(0.56), location: 0.80),
                    .init(color: .white.opacity(0.24), location: 0.89),
                    .init(color: .white.opacity(0.06), location: 0.95),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .animation(.easeInOut(duration: 0.8), value: state.albumVisualKey)
        .onChange(of: animatedURL) { _, newValue in
            if newValue == nil {
                animatedVideoReady = false
            }
        }
    }

    @ViewBuilder
    private func idleStateView(palette: ArtworkPalette) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    RGBColor(r: 0.04, g: 0.09, b: 0.18).swiftUIColor,
                    RGBColor(r: 0.08, g: 0.16, b: 0.28).swiftUIColor
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 14) {
                Image(systemName: "waveform")
                    .font(.system(size: 46, weight: .light))
                    .foregroundColor(.white.opacity(0.45))
                Text("Play something on Spotify or Apple Music")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(.white.opacity(0.75))
                Text("Word-synced lyrics and animated artwork will appear here automatically.")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.white.opacity(0.42))
            }
        }
    }
}

extension RGBColor {
    var swiftUIColor: Color {
        Color(nsColor: nsColor)
    }
}
