import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    let onTogglePreview: () -> Void
    let onSyncWindows: () -> Void
    let onQuit: () -> Void

    @State private var showControls = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            if let warnSource = state.permissionWarningSource {
                permissionBanner(source: warnSource)
            }

            nowPlayingCard

            quickActionsRow

            Divider()
                .opacity(0.4)

            displayAndPlaybackSection

            DisclosureGroup(isExpanded: $showControls) {
                tuningSection
                    .padding(.top, 8)
            } label: {
                Text("Appearance & Timing")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)
            }

            Divider()
                .opacity(0.4)

            footerRow
        }
        .padding(16)
        .frame(width: 328)
    }

    private var headerSection: some View {
        HStack {
            HStack(spacing: 7) {
                Image(systemName: "music.note.tv.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.accentColor)
                Text("LyricWall")
                    .font(.system(size: 14, weight: .bold))
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { settings.isWallpaperEnabled },
                set: { val in
                    settings.isWallpaperEnabled = val
                    onSyncWindows()
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
        }
    }

    private func permissionBanner(source: MusicSource) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.system(size: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text("Allow access to \(source.rawValue)")
                    .font(.system(size: 11, weight: .semibold))
                Text("Enable in System Settings → Privacy & Security → Automation.")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(8)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var nowPlayingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 11) {
                Group {
                    if let img = state.artworkImage {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            Color.secondary.opacity(0.18)
                            Image(systemName: "music.note")
                                .font(.system(size: 20))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 9))

                VStack(alignment: .leading, spacing: 3) {
                    Text(state.currentTrack?.title ?? "Nothing Playing")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)

                    Text(state.currentTrack?.artist ?? "Play Spotify or Apple Music")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        if let source = state.currentTrack?.source {
                            badge(source.rawValue, color: source == .spotify ? .green : .pink)
                        }
                        if state.currentTrack != nil {
                            badge(
                                state.lyrics.syncMode.rawValue,
                                color: state.lyrics.syncMode == .wordSynced ? .blue : .secondary
                            )
                        }
                        if state.hasAnimatedArtwork {
                            badge("Motion", color: .purple)
                        }
                    }
                    .padding(.top, 2)
                }

                Spacer(minLength: 0)
            }

            if state.currentTrack != nil {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    let dur = max(1, state.currentTrack?.duration ?? 1)
                    let pos = min(dur, state.currentProgress())
                    VStack(spacing: 4) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.secondary.opacity(0.22))
                                    .frame(height: 4)
                                Capsule()
                                    .fill(Color.primary.opacity(0.78))
                                    .frame(width: max(0, geo.size.width * CGFloat(pos / dur)), height: 4)
                            }
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onEnded { value in
                                        let frac = max(0, min(1, value.location.x / max(1, geo.size.width)))
                                        state.seek(to: Double(frac) * dur)
                                    }
                            )
                        }
                        .frame(height: 6)

                        HStack {
                            Text(formatTime(pos))
                            Spacer()
                            Text(formatTime(dur))
                        }
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(.secondary)
                    }
                }

                HStack(spacing: 22) {
                    Spacer()
                    Button(action: { state.previousTrack() }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)

                    Button(action: { state.togglePlayPause() }) {
                        Image(systemName: state.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 28))
                    }
                    .buttonStyle(.plain)

                    Button(action: { state.nextTrack() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            }
        }
        .padding(11)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundColor(color == .secondary ? .secondary : color)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }

    private var quickActionsRow: some View {
        HStack(spacing: 8) {
            Button(action: onTogglePreview) {
                Label(state.isPreviewOpen ? "Close Preview" : "Preview Window", systemImage: "macwindow")
                    .font(.system(size: 11, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.small)

            Button(action: { state.refreshCurrentTrack() }) {
                Label("Re-fetch", systemImage: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
            }
            .controlSize(.small)
        }
    }

    private var displayAndPlaybackSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Display")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: Binding(
                    get: { settings.displaySelection },
                    set: { val in
                        settings.displaySelection = val
                        onSyncWindows()
                    }
                )) {
                    Text("Main Display").tag(DisplaySelection.main)
                    Text("All Displays").tag(DisplaySelection.all)
                }
                .labelsHidden()
                .frame(width: 135)
                .controlSize(.small)
            }

            HStack {
                Text("When Paused")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: Binding(
                    get: { settings.idleBehavior },
                    set: { val in
                        settings.idleBehavior = val
                        onSyncWindows()
                    }
                )) {
                    ForEach(IdleBehavior.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 135)
                .controlSize(.small)
            }

            Toggle("Animated Apple Music Artwork", isOn: $settings.preferAnimatedArtwork)
                .font(.system(size: 12))
                .controlSize(.small)
        }
    }

    private var tuningSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sliderRow(
                label: "Lyrics Offset",
                valueText: String(format: "%+.2fs", settings.lyricsOffset),
                value: $settings.lyricsOffset,
                range: -2.0...2.0
            )
            sliderRow(
                label: "Font Scale",
                valueText: String(format: "%.0f%%", settings.fontScale * 100),
                value: $settings.fontScale,
                range: 0.75...1.35
            )
            sliderRow(
                label: "Artwork Width",
                valueText: String(format: "%.0f%%", settings.artworkWidthFraction * 100),
                value: $settings.artworkWidthFraction,
                range: 0.44...0.66
            )
            sliderRow(
                label: "Blur Depth",
                valueText: String(format: "%.0f%%", settings.blurIntensity * 100),
                value: $settings.blurIntensity,
                range: 0.0...1.6
            )

            Toggle("Smooth Sweep (Line-Synced)", isOn: $settings.useWordSyncInterpolation)
                .font(.system(size: 11))
                .controlSize(.small)

            Toggle("Prefer Tall Motion Artwork (3:4)", isOn: $settings.preferTallAnimatedArtwork)
                .font(.system(size: 11))
                .controlSize(.small)

            Toggle("Show Track Badge on Wallpaper", isOn: $settings.showSubtleMetadata)
                .font(.system(size: 11))
                .controlSize(.small)

            if settings.showSubtleMetadata {
                HStack {
                    Text("Badge Position")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    Picker("", selection: $settings.badgePosition) {
                        ForEach(BadgePosition.allCases) { pos in
                            Text(pos.label).tag(pos)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 126)
                    .controlSize(.mini)
                }
                .padding(.leading, 14)
            }

            Toggle("Subtle Background Drift", isOn: $settings.backgroundDrift)
                .font(.system(size: 11))
                .controlSize(.small)

            HStack {
                Spacer()
                Button("Reset Defaults") {
                    settings.resetVisualDefaults()
                }
                .font(.system(size: 10))
                .buttonStyle(.link)
            }
        }
    }

    private func sliderRow(label: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(label)
                    .font(.system(size: 11))
                Spacer()
                Text(valueText)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            Slider(value: value, in: range)
                .controlSize(.mini)
        }
    }

    private var footerRow: some View {
        HStack {
            Toggle("Launch at Login", isOn: Binding(
                get: { settings.launchAtLogin },
                set: { settings.setLaunchAtLogin($0) }
            ))
            .font(.system(size: 11))
            .controlSize(.small)

            Spacer()

            Button("Quit") {
                onQuit()
            }
            .font(.system(size: 11))
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}
