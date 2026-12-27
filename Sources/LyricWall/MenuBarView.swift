import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    @ObservedObject var updateService: UpdateService
    let onTogglePreview: () -> Void
    let onOpenSettings: () -> Void
    let onSyncWindows: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            if let warnSource = state.permissionWarningSource {
                permissionBanner(source: warnSource)
            }

            updateBannerSection

            nowPlayingCard

            quickActionsRow

            Divider()
                .opacity(0.4)

            quickSettingsSection

            Divider()
                .opacity(0.4)

            footerRow
        }
        .padding(14)
        .frame(width: 306)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack {
            HStack(spacing: 7) {
                Image(systemName: "music.note.tv.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.accentColor)
                Text("LyricWall")
                    .font(.system(size: 14, weight: .bold))
                Text("v\(updateService.currentVersion)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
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

    // MARK: - Permission & Update Banners

    private func permissionBanner(source: MusicSource) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.system(size: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text("Allow access to \(source.rawValue)")
                    .font(.system(size: 11, weight: .semibold))
                Text("System Settings → Privacy & Security → Automation.")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(8)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private var updateBannerSection: some View {
        switch updateService.status {
        case .updateAvailable(let release):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundColor(.accentColor)
                        .font(.system(size: 13))
                    Text("Update available: v\(release.version)")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Button(action: { updateService.skipCurrentUpdate() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Button(action: { updateService.installAvailableUpdate() }) {
                    Text(release.canAutoInstall ? "Update & Restart" : "Open Release Page")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(8)
            .background(Color.accentColor.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 9))

        case .downloading(let version, let progress):
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Downloading v\(version)…")
                        .font(.system(size: 11, weight: .semibold))
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                ProgressView(value: progress)
                    .controlSize(.small)
            }
            .padding(8)
            .background(Color.accentColor.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 9))

        case .installing(let version):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Installing v\(version)…")
                    .font(.system(size: 11, weight: .medium))
                Spacer()
            }
            .padding(8)
            .background(Color.accentColor.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 9))

        default:
            EmptyView()
        }
    }

    // MARK: - Now Playing Mini Card

    private var nowPlayingCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Group {
                    if let img = state.artworkImage {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            Color.secondary.opacity(0.18)
                            Image(systemName: "music.note")
                                .font(.system(size: 18))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(state.currentTrack?.title ?? "Nothing Playing")
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)

                    Text(state.currentTrack?.artist ?? "Play Spotify or Apple Music")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 4) {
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
                    .padding(.top, 1)
                }

                Spacer(minLength: 0)
            }

            if state.currentTrack != nil {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    let dur = max(1, state.currentTrack?.duration ?? 1)
                    let pos = min(dur, state.currentProgress())
                    VStack(spacing: 3) {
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
                        Image(systemName: "backward.fill").font(.system(size: 12.5))
                    }
                    .buttonStyle(.plain)

                    Button(action: { state.togglePlayPause() }) {
                        Image(systemName: state.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 26))
                    }
                    .buttonStyle(.plain)

                    Button(action: { state.nextTrack() }) {
                        Image(systemName: "forward.fill").font(.system(size: 12.5))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 8.5, weight: .semibold))
            .foregroundColor(color == .secondary ? .secondary : color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }

    // MARK: - Quick Actions

    private var quickActionsRow: some View {
        HStack(spacing: 6) {
            Button(action: onOpenSettings) {
                Label("Settings…", systemImage: "gearshape.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button(action: onTogglePreview) {
                Label(state.isPreviewOpen ? "Close" : "Preview", systemImage: "macwindow")
                    .font(.system(size: 11, weight: .medium))
            }
            .controlSize(.small)

            Button(action: { state.refreshCurrentTrack() }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
            }
            .controlSize(.small)
            .help("Re-fetch lyrics & artwork")
        }
    }

    // MARK: - Compact Quick Settings

    private var quickSettingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: settings.wallpaperTheme.symbolName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.accentColor)
                        .frame(width: 14)
                    Text("Style")
                        .font(.system(size: 12))
                }
                Spacer()
                Picker("", selection: $settings.wallpaperTheme) {
                    ForEach(WallpaperTheme.allCases) { theme in
                        Text(theme.label).tag(theme)
                    }
                }
                .labelsHidden()
                .frame(width: 145)
                .controlSize(.small)
            }

            if settings.wallpaperTheme == .liveOS {
                Toggle("Contextual Widgets", isOn: $settings.liveOSShowWidgets)
                    .font(.system(size: 12))
                    .controlSize(.small)
                Toggle("Floating Notifications", isOn: $settings.liveOSShowNotifications)
                    .font(.system(size: 12))
                    .controlSize(.small)
            } else if settings.wallpaperTheme == .kineticEdit {
                HStack {
                    Text("Canvas")
                        .font(.system(size: 12))
                    Spacer()
                    Picker("", selection: $settings.kineticColorMode) {
                        ForEach(KineticEditColorMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 155)
                    .controlSize(.small)
                }
                Toggle("Contextual Hero Scenes", isOn: $settings.kineticShowContextualScenes)
                    .font(.system(size: 12))
                    .controlSize(.small)
            } else if settings.wallpaperTheme == .terminal {
                Toggle("Draggable Windows", isOn: $settings.terminalWindowsDraggable)
                    .font(.system(size: 12))
                    .controlSize(.small)
                HStack {
                    Text("Window Positions")
                        .font(.system(size: 12))
                    Spacer()
                    Button("Reset Layout") {
                        settings.resetTerminalWindowLayout()
                    }
                    .controlSize(.small)
                }
            } else {
                HStack {
                    Text("Visual Effect")
                        .font(.system(size: 12))
                    Spacer()
                    Picker("", selection: $settings.visualEffect) {
                        ForEach(LyricVisualEffect.allCases) { effect in
                            Text(effect.label).tag(effect)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 145)
                    .controlSize(.small)
                }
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
                .frame(width: 145)
                .controlSize(.small)
            }
        }
    }

    // MARK: - Footer

    private var footerRow: some View {
        HStack {
            Button(action: onOpenSettings) {
                Text("All Settings…")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundColor(.accentColor)

            Spacer()

            Button(action: { updateService.checkForUpdates(manual: true) }) {
                Text(updateFooterButtonLabel)
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundColor(updateFooterButtonColor)
            .disabled(isBusyUpdating)

            Text("·")
                .font(.system(size: 11))
                .foregroundColor(.secondary.opacity(0.6))

            Button("Quit") {
                onQuit()
            }
            .font(.system(size: 11))
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
        }
    }

    private var updateFooterButtonLabel: String {
        switch updateService.status {
        case .checking: return "Checking…"
        case .downloading: return "Downloading…"
        case .installing: return "Installing…"
        case .upToDate: return "Up to Date"
        case .noReleasesPublished: return "No Releases"
        default: return "Check Updates"
        }
    }

    private var updateFooterButtonColor: Color {
        switch updateService.status {
        case .upToDate: return .green
        case .checking, .downloading, .installing, .noReleasesPublished: return .secondary
        default: return .accentColor
        }
    }

    private var isBusyUpdating: Bool {
        switch updateService.status {
        case .checking, .downloading, .installing: return true
        default: return false
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
