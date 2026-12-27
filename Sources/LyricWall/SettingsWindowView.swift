import AppKit
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case styles = "Styles"
    case liveOS = "Live OS Widgets"
    case kineticEdit = "Kinetic Edit"
    case terminal = "Terminal & Preview"
    case effects = "Visual Effects"
    case display = "Display & Timing"
    case general = "General"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .styles: return "paintbrush.fill"
        case .liveOS: return "square.grid.2x2.fill"
        case .kineticEdit: return "film.stack.fill"
        case .terminal: return "apple.terminal.fill"
        case .effects: return "sparkles"
        case .display: return "display"
        case .general: return "gearshape.fill"
        }
    }

    var iconColor: Color {
        switch self {
        case .styles: return Color(hex: 0x5E5CE6)
        case .liveOS: return Color(hex: 0x30D158)
        case .kineticEdit: return Color(hex: 0x007AFF)
        case .terminal: return Color(hex: 0x2C2C2E)
        case .effects: return Color(hex: 0xFF375F)
        case .display: return Color(hex: 0x0A84FF)
        case .general: return Color(hex: 0x8E8E93)
        }
    }
}

struct SettingsWindowView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    @ObservedObject var updateService: UpdateService
    let onSyncWindows: () -> Void
    let onTogglePreview: () -> Void

    @State private var selectedTab: SettingsTab = .styles
    @State private var widgetSearchText: String = ""
    @State private var expandedGroups: Set<String> = [LiveOSWidgetGroup.communication.rawValue]

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $selectedTab) { tab in
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(tab.iconColor.gradient)
                            .frame(width: 24, height: 24)
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    Text(tab.rawValue)
                        .font(.system(size: 13, weight: .medium))
                }
                .padding(.vertical, 2)
                .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 195, ideal: 210, max: 240)
        } detail: {
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(selectedTab.rawValue)
                .toolbar {
                    ToolbarItem(placement: .automatic) {
                        Button(action: onTogglePreview) {
                            Label(state.isPreviewOpen ? "Close Preview" : "Preview Window", systemImage: "macwindow")
                        }
                    }
                }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selectedTab {
        case .styles:
            stylesPane
        case .liveOS:
            liveOSPane
        case .kineticEdit:
            kineticEditPane
        case .terminal:
            terminalPane
        case .effects:
            effectsPane
        case .display:
            displayPane
        case .general:
            generalPane
        }
    }

    // MARK: - 1. Styles Gallery Pane (Apple Wallpaper-Style Preview Cards)

    private var stylesPane: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Choose how LyricWall displays live lyrics and artwork on your desktop.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                        ForEach(WallpaperTheme.allCases) { theme in
                            StylePreviewCard(
                                theme: theme,
                                isSelected: settings.wallpaperTheme == theme,
                                palette: state.palette,
                                artwork: state.artworkImage
                            ) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    settings.wallpaperTheme = theme
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
            } header: {
                Text("Wallpaper Styles")
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Active Style")
                            .font(.system(size: 13, weight: .medium))
                        Text(activeStyleDescription)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(activeStyleCustomizeLabel) {
                        switch settings.wallpaperTheme {
                        case .liveOS: selectedTab = .liveOS
                        case .kineticEdit: selectedTab = .kineticEdit
                        case .terminal: selectedTab = .terminal
                        case .classic: selectedTab = .effects
                        }
                    }
                    .controlSize(.small)
                }

                Toggle("Enable Live Wallpaper", isOn: Binding(
                    get: { settings.isWallpaperEnabled },
                    set: { val in
                        settings.isWallpaperEnabled = val
                        onSyncWindows()
                    }
                ))
            } header: {
                Text("Status")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 2. Live OS Widgets Pane (114 Widgets + Search + Groups)

    private var liveOSPane: some View {
        Form {
            Section {
                Toggle("Dynamic Island Pill", isOn: $settings.liveOSShowDynamicIsland)
                Toggle("Floating iOS Notifications", isOn: $settings.liveOSShowNotifications)
                Toggle("Top Siri Pop-up Banner", isOn: $settings.liveOSShowSiriPopup)
                Toggle("Inline Popping Word Emojis", isOn: $settings.liveOSShowEmojis)
                Toggle("Contextual Live Widgets", isOn: $settings.liveOSShowWidgets)
            } header: {
                Text("Live OS Elements")
            } footer: {
                Text("Disabling a widget type below also mutes its matching notifications and Dynamic Island alerts.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            if settings.liveOSShowWidgets {
                Section {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                                .font(.system(size: 12))
                            TextField("Search \(LiveOSWidgetCategory.allCases.count) widgets & notifications…", text: $widgetSearchText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                            if !widgetSearchText.isEmpty {
                                Button(action: { widgetSearchText = "" }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 7))

                        Button("Enable All") {
                            settings.liveOSDisabledWidgets.removeAll()
                        }
                        .controlSize(.small)

                        Button("Disable All") {
                            settings.liveOSDisabledWidgets = Set(LiveOSWidgetCategory.allCases.map(\.rawValue))
                        }
                        .controlSize(.small)
                    }

                    let query = widgetSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !query.isEmpty {
                        let matches = LiveOSWidgetCategory.allCases.filter {
                            $0.label.lowercased().contains(query) || $0.group.rawValue.lowercased().contains(query)
                        }
                        if matches.isEmpty {
                            Text("No widgets match \"\(widgetSearchText)\"")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .padding(.vertical, 6)
                        } else {
                            settingsWidgetGrid(for: matches)
                        }
                    } else {
                        ForEach(LiveOSWidgetGroup.allCases) { group in
                            let cats = group.categories
                            let enabledInGroup = settings.enabledCount(in: group)
                            let isExpanded = expandedGroups.contains(group.rawValue)

                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Toggle("", isOn: Binding(
                                        get: { enabledInGroup > 0 },
                                        set: { settings.setWidgetGroup(group, enabled: $0) }
                                    ))
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()

                                    Button(action: {
                                        withAnimation(.easeInOut(duration: 0.16)) {
                                            if isExpanded {
                                                expandedGroups.remove(group.rawValue)
                                            } else {
                                                expandedGroups.insert(group.rawValue)
                                            }
                                        }
                                    }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(.secondary)
                                                .frame(width: 12)
                                            Image(systemName: group.symbolName)
                                                .font(.system(size: 12))
                                                .foregroundColor(.accentColor)
                                                .frame(width: 16)
                                            Text(group.rawValue)
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .foregroundColor(.primary)
                                            Spacer()
                                            Text("\(enabledInGroup) / \(cats.count)")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundColor(.secondary)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }

                                if isExpanded {
                                    settingsWidgetGrid(for: cats)
                                        .padding(.leading, 26)
                                        .padding(.top, 2)
                                        .padding(.bottom, 4)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    let enabledCount = LiveOSWidgetCategory.allCases.count - settings.liveOSDisabledWidgets.count
                    Text("Widget & Notification Types (\(enabledCount) / \(LiveOSWidgetCategory.allCases.count) Enabled)")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func settingsWidgetGrid(for categories: [LiveOSWidgetCategory]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
            ForEach(categories) { cat in
                Toggle(isOn: Binding(
                    get: { !settings.liveOSDisabledWidgets.contains(cat.rawValue) },
                    set: { settings.setWidget(cat, enabled: $0) }
                )) {
                    HStack(spacing: 5) {
                        Image(systemName: cat.symbolName)
                            .font(.system(size: 10.5))
                            .frame(width: 14)
                            .foregroundColor(.secondary)
                        Text(cat.label)
                            .font(.system(size: 11.5))
                            .lineLimit(1)
                    }
                }
                .toggleStyle(.checkbox)
            }
        }
    }

    private var activeStyleDescription: String {
        switch settings.wallpaperTheme {
        case .liveOS:
            return "Frosted glass, Dynamic Island, 114 contextual widgets & real-time audio pulse"
        case .kineticEdit:
            return "Apple-commercial kinetic typography edits with studio cuts, iPhone calls, Messages & beat-synced visuals"
        case .terminal:
            return "Your regular wallpaper with draggable macOS Preview & album-colored Terminal windows"
        case .classic:
            return "Full-bleed split album artwork with smooth lyrics and customizable particle effects"
        }
    }

    private var activeStyleCustomizeLabel: String {
        switch settings.wallpaperTheme {
        case .liveOS: return "Customize Widgets…"
        case .kineticEdit: return "Customize Edit…"
        case .terminal: return "Customize Windows…"
        case .classic: return "Customize Effects…"
        }
    }

    // MARK: - 2A. Kinetic Edit Pane

    private var kineticEditPane: some View {
        Form {
            Section {
                Picker("Studio Canvas", selection: $settings.kineticColorMode) {
                    ForEach(KineticEditColorMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }

                Picker("Word Accent Palette", selection: $settings.kineticAccentMode) {
                    ForEach(KineticEditAccentMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
            } header: {
                Text("Editorial Look")
            } footer: {
                Text("Auto Light & Dark Cuts switches cleanly between pure studio white and dark charcoal Apple Music cuts on the beat.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Section {
                Toggle("Contextual Hero Scenes (Calls, Messages, Calendar, Props)", isOn: $settings.kineticShowContextualScenes)
                Toggle("Live Bass-Reactive Beat Pulse", isOn: $settings.kineticBeatPulse)
            } header: {
                Text("Motion & Choreography")
            } footer: {
                Text("Uses the semantic lyrics engine to trigger studio iPhone call pills, full-screen iMessage chats, 3D flipping calendar tiles, cracking hearts, and contextual hero props.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 2B. Terminal & Preview Pane

    private var terminalPane: some View {
        Form {
            Section {
                Toggle("Draggable & Resizable Windows on Desktop", isOn: $settings.terminalWindowsDraggable)
                Toggle("Show Lyric Timestamps ([01:24])", isOn: $settings.terminalShowTimestamps)

                settingsSlider(
                    label: "Terminal Font Size",
                    valueText: "\(Int(settings.terminalFontSize.rounded())) pt",
                    value: $settings.terminalFontSize,
                    range: 11.0...20.0
                )

                settingsSlider(
                    label: "Window Opacity",
                    valueText: "\(Int((settings.terminalWindowOpacity * 100).rounded()))%",
                    value: $settings.terminalWindowOpacity,
                    range: 0.72...1.0
                )
            } header: {
                Text("Terminal & Preview Appearance")
            } footer: {
                Text("Drag either window directly on your desktop to reposition it, or drag its bottom-right corner to resize. Click a window to bring it in front of the other.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Window Positions & Sizes")
                            .font(.system(size: 13, weight: .medium))
                        Text("Restore the default overlapping Preview + Terminal layout.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Reset Layout") {
                        settings.resetTerminalWindowLayout()
                    }
                }
            } header: {
                Text("Layout")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 3. Classic Split Visual Effects Pane

    private var effectsPane: some View {
        Form {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(LyricVisualEffect.allCases) { effect in
                        let selected = settings.visualEffect == effect
                        Button(action: { settings.visualEffect = effect }) {
                            VStack(spacing: 6) {
                                Image(systemName: effect.symbolName)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(selected ? .white : .accentColor)
                                Text(effect.label)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(selected ? .white : .primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? Color.accentColor : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Classic Split Lyric Effect")
            }

            if settings.visualEffect != .none {
                Section {
                    Picker("Effect Color", selection: $settings.visualEffectColorMode) {
                        ForEach(VisualEffectColorMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Effect Intensity")
                            Spacer()
                            Text(String(format: "%.0f%%", settings.visualEffectIntensity * 100))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $settings.visualEffectIntensity, in: 0.35...1.65)
                    }
                } header: {
                    Text("Effect Tuning")
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 4. Display & Timing Pane

    private var displayPane: some View {
        Form {
            Section {
                Picker("Display", selection: Binding(
                    get: { settings.displaySelection },
                    set: { val in
                        settings.displaySelection = val
                        onSyncWindows()
                    }
                )) {
                    Text("Main Display").tag(DisplaySelection.main)
                    Text("All Displays").tag(DisplaySelection.all)
                }

                Picker("When Paused", selection: Binding(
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

                Toggle("Animated Apple Music Artwork", isOn: $settings.preferAnimatedArtwork)
                Toggle("Prefer Tall Motion Artwork (3:4)", isOn: $settings.preferTallAnimatedArtwork)
                Toggle("Subtle Background Drift", isOn: $settings.backgroundDrift)
            } header: {
                Text("Wallpaper & Playback")
            }

            Section {
                settingsSlider(
                    label: "Lyrics Offset",
                    valueText: String(format: "%+.2fs", settings.lyricsOffset),
                    value: $settings.lyricsOffset,
                    range: -2.0...2.0
                )
                settingsSlider(
                    label: "Font Scale",
                    valueText: String(format: "%.0f%%", settings.fontScale * 100),
                    value: $settings.fontScale,
                    range: 0.75...1.35
                )
                settingsSlider(
                    label: "Artwork Width (Classic Split)",
                    valueText: String(format: "%.0f%%", settings.artworkWidthFraction * 100),
                    value: $settings.artworkWidthFraction,
                    range: 0.44...0.66
                )
                settingsSlider(
                    label: "Inactive Lyrics Blur",
                    valueText: String(format: "%.0f%%", settings.blurIntensity * 100),
                    value: $settings.blurIntensity,
                    range: 0.0...1.6
                )
                Toggle("Smooth Sweep (Line-Synced Lyrics)", isOn: $settings.useWordSyncInterpolation)
            } header: {
                Text("Typography & Timing")
            }

            Section {
                Toggle("Show Track Badge (Classic Split)", isOn: $settings.showSubtleMetadata)
                if settings.showSubtleMetadata {
                    Picker("Badge Position", selection: $settings.badgePosition) {
                        ForEach(BadgePosition.allCases) { pos in
                            Text(pos.label).tag(pos)
                        }
                    }
                }
                HStack {
                    Spacer()
                    Button("Reset Appearance Defaults") {
                        settings.resetVisualDefaults()
                    }
                }
            } header: {
                Text("Overlays")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 5. General & Updates Pane

    private var generalPane: some View {
        Form {
            Section {
                Toggle("Launch LyricWall at Login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }
                ))
                Toggle("Automatically Check GitHub for Updates", isOn: $settings.autoCheckForUpdates)
            } header: {
                Text("Startup & Updates")
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("LyricWall v\(updateService.currentVersion)")
                            .font(.system(size: 13, weight: .semibold))
                        Text(updateStatusDescription)
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()

                    if case .updateAvailable(let release) = updateService.status {
                        Button(release.canAutoInstall ? "Update & Restart" : "Open Release") {
                            updateService.installAvailableUpdate()
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("Check Now") {
                            updateService.checkForUpdates(manual: true)
                        }
                    }
                }

                if case .downloading(let version, let progress) = updateService.status {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Downloading v\(version)… \(Int((progress * 100).rounded()))%")
                            .font(.system(size: 11.5))
                        ProgressView(value: progress)
                    }
                }
            } header: {
                Text("About")
            }
        }
        .formStyle(.grouped)
    }

    private var updateStatusDescription: String {
        switch updateService.status {
        case .checking: return "Checking GitHub Releases…"
        case .upToDate: return "You're running the latest version."
        case .updateAvailable(let r): return "Version \(r.version) is available to install."
        case .downloading(let v, _): return "Downloading v\(v)…"
        case .installing(let v): return "Installing v\(v) and restarting…"
        case .noReleasesPublished: return "No GitHub releases published yet."
        case .error(let msg): return msg
        default: return "Connected to GitHub auto-updater."
        }
    }

    private func settingsSlider(label: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(valueText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            Slider(value: value, in: range)
        }
    }
}

// MARK: - Visual Style Preview Card (macOS System Settings Wallpaper Style)

private struct StylePreviewCard: View {
    let theme: WallpaperTheme
    let isSelected: Bool
    let palette: ArtworkPalette
    let artwork: NSImage?
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                // Miniature 16:10 desktop wallpaper preview
                ZStack {
                    switch theme {
                    case .liveOS:
                        liveOSMiniPreview
                    case .kineticEdit:
                        kineticEditMiniPreview
                    case .terminal:
                        terminalMiniPreview
                    case .classic:
                        classicSplitMiniPreview
                    }

                    // Selected checkmark badge top-right
                    if isSelected {
                        VStack {
                            HStack {
                                Spacer()
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white, Color.accentColor)
                                    .shadow(color: .black.opacity(0.35), radius: 4)
                            }
                            Spacer()
                        }
                        .padding(8)
                    }
                }
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.14), lineWidth: isSelected ? 2.5 : 1)
                )
                .shadow(color: Color.black.opacity(isSelected ? 0.22 : 0.10), radius: isSelected ? 10 : 5, y: 3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(theme.label)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(previewSubtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 2)
            }
        }
        .buttonStyle(.plain)
    }

    private var previewSubtitle: String {
        switch theme {
        case .liveOS: return "Dynamic Island, 114 live widgets & audio pulse"
        case .kineticEdit: return "Apple-ad typography cuts, call pills & Messages"
        case .terminal: return "Regular wallpaper + draggable Preview & Terminal"
        case .classic: return "Full-bleed split artwork & lyric visual effects"
        }
    }

    private var kineticEditMiniPreview: some View {
        ZStack {
            // Crisp Apple Studio White canvas with subtle studio falloff
            LinearGradient(
                colors: [Color.white, Color(hex: 0xF1F1F5)],
                startPoint: .top,
                endPoint: .bottom
            )

            // Subtle dark beat-cut strip on right edge hinting at Auto Light & Dark Cuts
            HStack {
                Spacer()
                Color(hex: 0x111113)
                    .frame(width: 44)
                    .overlay(
                        VStack(spacing: 4) {
                            Group {
                                if let img = artwork {
                                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                                } else {
                                    LinearGradient(colors: [Color(hex: 0x0A84FF), Color(hex: 0x5E5CE6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                }
                            }
                            .frame(width: 24, height: 24)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            Capsule().fill(Color.white.opacity(0.65)).frame(width: 24, height: 2)
                            HStack(spacing: 4) {
                                Image(systemName: "backward.fill")
                                Image(systemName: "pause.fill")
                                Image(systemName: "forward.fill")
                            }
                            .font(.system(size: 5))
                            .foregroundColor(.white.opacity(0.85))
                        }
                    )
            }

            // Left/Main Studio-White Kinetic Typography + Floating Call Pill
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 3) {
                    Text("call me")
                        .font(.system(size: 15, weight: .heavy))
                        .tracking(-0.5)
                        .foregroundColor(Color(hex: 0x0B0B0D))
                    Text("up?")
                        .font(.system(size: 15, weight: .heavy))
                        .tracking(-0.5)
                        .foregroundColor(Color(hex: 0x109B54))
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(hex: 0x007AFF))
                        .frame(width: 2.2, height: 15)
                }

                // Mini floating studio-white iPhone Call Pill
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color(hex: 0x1C1C1E))
                        .frame(width: 9, height: 14)
                    VStack(alignment: .leading, spacing: 1.5) {
                        Capsule().fill(Color.black.opacity(0.25)).frame(width: 22, height: 2)
                        Capsule().fill(Color.black.opacity(0.82)).frame(width: 42, height: 3)
                    }
                    Spacer(minLength: 4)
                    Circle().fill(Color(hex: 0xFF3B30)).frame(width: 10, height: 10)
                    Circle().fill(Color(hex: 0x34C759)).frame(width: 10, height: 10)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .frame(width: 112)
                .background(Capsule().fill(Color.white))
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 0.5))
                .shadow(color: Color.black.opacity(0.14), radius: 5, y: 2)

                // Mini floating Apple blue chat bubble
                HStack(spacing: 4) {
                    Capsule()
                        .fill(Color(hex: 0x007AFF))
                        .frame(width: 52, height: 12)
                        .overlay(
                            Text("for you")
                                .font(.system(size: 6.5, weight: .bold))
                                .foregroundColor(.white)
                        )
                    Text("❤️")
                        .font(.system(size: 9))
                }
            }
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var terminalMiniPreview: some View {
        let termTheme = TerminalAlbumPalette.from(palette: palette, opacity: 0.96)
        return ZStack(alignment: .topLeading) {
            // Subtle stylized desktop wallpaper backdrop (shows regular wallpaper stays visible!)
            LinearGradient(
                colors: [Color(hex: 0x206E3A), Color(hex: 0x164E29)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Back overlapping fake macOS Preview window
            VStack(spacing: 0) {
                HStack(spacing: 2.5) {
                    Circle().fill(Color.white.opacity(0.22)).frame(width: 4, height: 4)
                    Circle().fill(Color.white.opacity(0.22)).frame(width: 4, height: 4)
                    Circle().fill(Color.white.opacity(0.22)).frame(width: 4, height: 4)
                    Spacer()
                    Capsule().fill(Color.white.opacity(0.14)).frame(width: 24, height: 4)
                }
                .padding(.horizontal, 5)
                .frame(height: 11)
                .background(Color(hex: 0x242426))

                Group {
                    if let img = artwork {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: [Color(hex: 0x164B7A), Color(hex: 0x0A2440)], startPoint: .top, endPoint: .bottom)
                    }
                }
                .frame(width: 82, height: 68)
                .clipped()
            }
            .frame(width: 82, height: 79)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
            .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
            .offset(x: 10, y: 10)

            // Front overlapping fake macOS Terminal window tinted to album palette!
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2.5) {
                    Circle().fill(Color(hex: 0xFF5F56)).frame(width: 4, height: 4)
                    Circle().fill(Color(hex: 0xFFBD2E)).frame(width: 4, height: 4)
                    Circle().fill(Color(hex: 0x27C93F)).frame(width: 4, height: 4)
                    Spacer()
                    Text("— -zsh")
                        .font(.system(size: 5.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.65))
                    Spacer()
                }
                .padding(.horizontal, 5)
                .frame(height: 10)
                .background(termTheme.titlebar)

                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(termTheme.dimText).frame(width: 68, height: 2.2)
                    HStack(spacing: 2) {
                        Capsule().fill(termTheme.promptAccent).frame(width: 20, height: 2.5)
                        Capsule().fill(termTheme.primaryText.opacity(0.55)).frame(width: 44, height: 2.5)
                    }
                    HStack(spacing: 2) {
                        Capsule().fill(termTheme.promptAccent).frame(width: 10, height: 3)
                        Capsule().fill(termTheme.primaryText).frame(width: 52, height: 3)
                        Rectangle().fill(termTheme.cursorColor).frame(width: 3.5, height: 5.5)
                    }
                    Spacer()
                }
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(termTheme.background)
            }
            .frame(width: 112, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(termTheme.borderStroke, lineWidth: 0.7))
            .shadow(color: .black.opacity(0.45), radius: 7, y: 4)
            .offset(x: 68, y: 38)
        }
    }

    private var classicSplitMiniPreview: some View {
        ZStack {
            LinearGradient(
                colors: [
                    palette.deep.darkened(by: 0.65).swiftUIColor,
                    palette.accent.darkened(by: 0.55).swiftUIColor
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: 12) {
                // Left square artwork
                Group {
                    if let img = artwork {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: [Color(hex: 0xBF5AF2), Color(hex: 0x0A84FF)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: .black.opacity(0.4), radius: 6, y: 3)

                // Right split scrolling lyrics + sparkle dots
                VStack(alignment: .leading, spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.24)).frame(width: 78, height: 5)
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2.5).fill(Color.white).frame(width: 64, height: 7)
                        Image(systemName: "sparkle").font(.system(size: 7)).foregroundColor(Color(hex: 0xFFD60A))
                    }
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.45)).frame(width: 84, height: 5)
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.20)).frame(width: 60, height: 5)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    private var liveOSMiniPreview: some View {
        ZStack {
            LinearGradient(
                colors: [
                    palette.deep.darkened(by: 0.72).swiftUIColor,
                    palette.mid.darkened(by: 0.75).swiftUIColor,
                    palette.accent.darkened(by: 0.62).swiftUIColor
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 7) {
                // Mini Dynamic Island + floating notification
                ZStack {
                    Capsule().fill(Color.black).frame(width: 44, height: 8)
                    HStack {
                        Spacer()
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.18))
                            .frame(width: 42, height: 11)
                            .overlay(
                                HStack(spacing: 2) {
                                    Circle().fill(Color(hex: 0x30D158)).frame(width: 4, height: 4)
                                    Capsule().fill(Color.white.opacity(0.75)).frame(width: 24, height: 2.5)
                                }
                            )
                    }
                }

                HStack(spacing: 10) {
                    // Left column: mini artwork + scrubber + contextual widget
                    VStack(spacing: 4) {
                        Group {
                            if let img = artwork {
                                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                            } else {
                                LinearGradient(colors: [Color(hex: 0x0A84FF), Color(hex: 0x30D158)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            }
                        }
                        .frame(width: 68, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.13))
                            .frame(width: 68, height: 15)
                            .overlay(
                                Capsule().fill(Color.white.opacity(0.7)).frame(width: 48, height: 2).padding(.top, 5)
                            )

                        // Mini contextual widget card (iMessage bubbles!)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.14))
                            .frame(width: 68, height: 26)
                            .overlay(
                                VStack(spacing: 3) {
                                    HStack {
                                        Spacer()
                                        Capsule().fill(Color(hex: 0x0A84FF)).frame(width: 34, height: 6)
                                    }
                                    HStack {
                                        Capsule().fill(Color.white.opacity(0.32)).frame(width: 38, height: 6)
                                        Spacer()
                                    }
                                }
                                .padding(5)
                            )
                    }

                    // Right column: colorful highlighted lyrics + emoji
                    VStack(alignment: .leading, spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.22)).frame(width: 72, height: 4.5)
                        HStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 2.5).fill(Color.white).frame(width: 32, height: 6.5)
                            RoundedRectangle(cornerRadius: 2.5).fill(Color(hex: 0x0A84FF)).frame(width: 28, height: 6.5)
                            Text("💬").font(.system(size: 7))
                        }
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.32)).frame(width: 66, height: 4.5)
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.16)).frame(width: 52, height: 4.5)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(10)
        }
    }
}
