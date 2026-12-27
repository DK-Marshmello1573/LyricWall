import AppKit
import SwiftUI

final class DesktopWallpaperWindow: NSWindow {
    init(screen: NSScreen, contentView: NSView) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        self.contentView = contentView
        self.isOpaque = true
        self.backgroundColor = .black
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.isReleasedWhenClosed = false
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle
        ]
        self.setFrame(screen.frame, display: true)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Transparent desktop-layer fake macOS app window (Preview or Terminal) that leaves the
/// user's real desktop wallpaper untouched around it, stays strictly below all regular app windows,
/// and supports first-click native dragging + bottom-right corner resizing!
final class DraggableDesktopAppWindow: NSWindow {
    let screenFrame: CGRect

    init(frame: CGRect, screenFrame: CGRect, contentView: NSView, draggable: Bool) {
        self.screenFrame = screenFrame
        super.init(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        self.contentView = contentView
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.ignoresMouseEvents = !draggable
        self.isReleasedWhenClosed = false
        // Sits just above desktop icons so Finder doesn't eat drags, yet strictly below ALL normal apps!
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle
        ]
        self.setFrame(frame, display: true)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class DraggableDesktopContainerView: NSView {
    private enum DragMode {
        case none
        case move
        case resize
    }

    private let hostedView: NSView
    private let screenFrame: CGRect
    private let minWindowSize: NSSize
    private let onCommitFrame: (CGRect) -> Void
    private var dragMode: DragMode = .none
    private var dragStartMouse: NSPoint = .zero
    private var dragStartFrame: CGRect = .zero

    init(hostedView: NSView, screenFrame: CGRect, minSize: NSSize, onCommitFrame: @escaping (CGRect) -> Void) {
        self.hostedView = hostedView
        self.screenFrame = screenFrame
        self.minWindowSize = minSize
        self.onCommitFrame = onCommitFrame
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        hostedView.autoresizingMask = [.width, .height]
        addSubview(hostedView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        hostedView.frame = bounds
    }

    // Allows dragging/resizing on the VERY FIRST click without activating LyricWall or stealing focus!
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let win = window else { return }
        // Clicking Preview raises Preview above Terminal, and vice versa (strictly within desktop level!)
        win.orderFront(nil)

        let local = convert(event.locationInWindow, from: nil)
        let inResizeCorner = (bounds.maxX - local.x) <= 24 && local.y <= 24
        dragMode = inResizeCorner ? .resize : .move
        dragStartMouse = NSEvent.mouseLocation
        dragStartFrame = win.frame
    }

    override func mouseDragged(with event: NSEvent) {
        guard let win = window, dragMode != .none else { return }
        let current = NSEvent.mouseLocation
        let dx = current.x - dragStartMouse.x
        let dy = current.y - dragStartMouse.y

        switch dragMode {
        case .move:
            let minX = screenFrame.minX - dragStartFrame.width * 0.25
            let maxX = screenFrame.maxX - dragStartFrame.width * 0.75
            let minY = screenFrame.minY + 12
            let maxY = screenFrame.maxY - dragStartFrame.height - 24
            let clampedX = max(minX, min(maxX, dragStartFrame.origin.x + dx))
            let clampedY = max(minY, min(maxY, dragStartFrame.origin.y + dy))
            win.setFrameOrigin(NSPoint(x: clampedX, y: clampedY))

        case .resize:
            // Anchor top-left corner while dragging bottom-right handle!
            let maxW = screenFrame.width * 0.88
            let maxH = screenFrame.height * 0.86
            let newW = max(minWindowSize.width, min(maxW, dragStartFrame.width + dx))
            let newH = max(minWindowSize.height, min(maxH, dragStartFrame.height - dy))
            let topY = dragStartFrame.maxY
            let newFrame = CGRect(x: dragStartFrame.minX, y: topY - newH, width: newW, height: newH)
            win.setFrame(newFrame, display: true)

        case .none:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let win = window, dragMode != .none else { return }
        dragMode = .none
        onCommitFrame(win.frame)
    }
}

private struct TerminalWindowPair {
    let screenFrame: CGRect
    let previewWin: DraggableDesktopAppWindow
    let terminalWin: DraggableDesktopAppWindow
}

@MainActor
final class WallpaperWindowController {
    private let state: AppState
    private let settings: AppSettings
    private var desktopWindows: [DesktopWallpaperWindow] = []
    private var terminalWindowPairs: [TerminalWindowPair] = []
    private var previewWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var screenObserver: NSObjectProtocol?
    private var previewCloseObserver: NSObjectProtocol?
    private var settingsCloseObserver: NSObjectProtocol?

    init(state: AppState, settings: AppSettings) {
        self.state = state
        self.settings = settings

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncDesktopWindows()
            }
        }
    }

    deinit {
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = previewCloseObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = settingsCloseObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func syncDesktopWindows() {
        let shouldShow = settings.isWallpaperEnabled &&
            !(settings.idleBehavior == .hide && !state.isPlaying && state.currentTrack != nil) &&
            !(settings.idleBehavior == .hide && state.currentTrack == nil)

        if !shouldShow {
            hideDesktopWindows()
            return
        }

        let targetScreens: [NSScreen]
        switch settings.displaySelection {
        case .main:
            targetScreens = NSScreen.main.map { [$0] } ?? Array(NSScreen.screens.prefix(1))
        case .all:
            targetScreens = NSScreen.screens
        }

        // Terminal & Preview style leaves the user's REAL desktop wallpaper untouched behind two
        // individually draggable, resizable macOS-style floating desktop windows!
        if settings.wallpaperTheme == .terminal {
            hideOpaqueDesktopWindows()
            syncTerminalDesktopWindows(for: targetScreens)
            return
        }

        // Classic Split / Live OS Widgets use the full-screen desktop wallpaper window
        hideTerminalDesktopWindows()

        // Only rebuild desktop windows when display count or full screen geometry actually changes —
        // NEVER tear down & recreate on Dock resize / app minimize (`visibleFrame` change)!
        let needsRebuild = desktopWindows.count != targetScreens.count ||
            zip(desktopWindows, targetScreens).contains { $0.frame != $1.frame }

        if needsRebuild {
            hideOpaqueDesktopWindows()
            for screen in targetScreens {
                let insets = safeInsets(for: screen)
                let hosting = NSHostingView(rootView: WallpaperView(state: state, settings: settings, safeInsets: insets))
                hosting.frame = CGRect(origin: .zero, size: screen.frame.size)
                hosting.autoresizingMask = [.width, .height]
                let win = DesktopWallpaperWindow(screen: screen, contentView: hosting)
                win.orderBack(nil)
                desktopWindows.append(win)
            }
        } else {
            for win in desktopWindows where !win.isVisible {
                win.orderBack(nil)
            }
        }
    }

    private func syncTerminalDesktopWindows(for targetScreens: [NSScreen]) {
        let needsRebuild = terminalWindowPairs.count != targetScreens.count ||
            zip(terminalWindowPairs, targetScreens).contains { $0.screenFrame != $1.frame }

        if needsRebuild {
            hideTerminalDesktopWindows()
            for screen in targetScreens {
                let sf = screen.frame
                let previewFrame = computedPreviewFrame(in: sf)
                let terminalFrame = computedTerminalFrame(in: sf)

                let previewHost = NSHostingView(
                    rootView: FakePreviewWindowView(state: state, settings: settings, isFocusedWindow: false, includeShadow: false)
                )
                let previewContainer = DraggableDesktopContainerView(
                    hostedView: previewHost,
                    screenFrame: sf,
                    minSize: NSSize(width: 260, height: 260),
                    onCommitFrame: { [weak self] frame in
                        Task { @MainActor in
                            self?.persistPreviewFrame(frame, in: sf)
                        }
                    }
                )
                let previewWin = DraggableDesktopAppWindow(
                    frame: previewFrame,
                    screenFrame: sf,
                    contentView: previewContainer,
                    draggable: settings.terminalWindowsDraggable
                )

                let terminalHost = NSHostingView(
                    rootView: FakeTerminalWindowView(state: state, settings: settings, includeShadow: false)
                )
                let terminalContainer = DraggableDesktopContainerView(
                    hostedView: terminalHost,
                    screenFrame: sf,
                    minSize: NSSize(width: 340, height: 220),
                    onCommitFrame: { [weak self] frame in
                        Task { @MainActor in
                            self?.persistTerminalFrame(frame, in: sf)
                        }
                    }
                )
                let terminalWin = DraggableDesktopAppWindow(
                    frame: terminalFrame,
                    screenFrame: sf,
                    contentView: terminalContainer,
                    draggable: settings.terminalWindowsDraggable
                )

                // Order Preview behind Terminal so Terminal overlaps cleanly just like the macOS desktop setup
                previewWin.orderBack(nil)
                terminalWin.order(.above, relativeTo: previewWin.windowNumber)

                terminalWindowPairs.append(
                    TerminalWindowPair(screenFrame: sf, previewWin: previewWin, terminalWin: terminalWin)
                )
            }
        } else {
            for pair in terminalWindowPairs {
                pair.previewWin.ignoresMouseEvents = !settings.terminalWindowsDraggable
                pair.terminalWin.ignoresMouseEvents = !settings.terminalWindowsDraggable
                if !pair.previewWin.isVisible {
                    pair.previewWin.orderBack(nil)
                }
                if !pair.terminalWin.isVisible {
                    pair.terminalWin.order(.above, relativeTo: pair.previewWin.windowNumber)
                }
            }
        }
    }

    func updateTerminalInteractivity() {
        for pair in terminalWindowPairs {
            pair.previewWin.ignoresMouseEvents = !settings.terminalWindowsDraggable
            pair.terminalWin.ignoresMouseEvents = !settings.terminalWindowsDraggable
        }
    }

    func applySavedTerminalWindowFrames() {
        for pair in terminalWindowPairs {
            let sf = pair.screenFrame
            pair.previewWin.setFrame(computedPreviewFrame(in: sf), display: true, animate: true)
            pair.terminalWin.setFrame(computedTerminalFrame(in: sf), display: true, animate: true)
            pair.terminalWin.order(.above, relativeTo: pair.previewWin.windowNumber)
        }
    }

    private func computedPreviewFrame(in sf: CGRect) -> CGRect {
        let w = max(260, min(sf.width * 0.85, sf.width * CGFloat(settings.terminalPreviewW)))
        let h = max(260, min(sf.height * 0.85, sf.height * CGFloat(settings.terminalPreviewH)))
        let x = sf.minX + sf.width * CGFloat(settings.terminalPreviewX)
        let y = sf.minY + sf.height * CGFloat(settings.terminalPreviewY)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func computedTerminalFrame(in sf: CGRect) -> CGRect {
        let w = max(340, min(sf.width * 0.88, sf.width * CGFloat(settings.terminalWindowW)))
        let h = max(220, min(sf.height * 0.85, sf.height * CGFloat(settings.terminalWindowH)))
        let x = sf.minX + sf.width * CGFloat(settings.terminalWindowX)
        let y = sf.minY + sf.height * CGFloat(settings.terminalWindowY)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func persistPreviewFrame(_ frame: CGRect, in sf: CGRect) {
        guard sf.width > 0, sf.height > 0 else { return }
        settings.terminalPreviewX = Double((frame.minX - sf.minX) / sf.width)
        settings.terminalPreviewY = Double((frame.minY - sf.minY) / sf.height)
        settings.terminalPreviewW = Double(frame.width / sf.width)
        settings.terminalPreviewH = Double(frame.height / sf.height)
    }

    private func persistTerminalFrame(_ frame: CGRect, in sf: CGRect) {
        guard sf.width > 0, sf.height > 0 else { return }
        settings.terminalWindowX = Double((frame.minX - sf.minX) / sf.width)
        settings.terminalWindowY = Double((frame.minY - sf.minY) / sf.height)
        settings.terminalWindowW = Double(frame.width / sf.width)
        settings.terminalWindowH = Double(frame.height / sf.height)
    }

    private func safeInsets(for screen: NSScreen) -> EdgeInsets {
        let frame = screen.frame
        let visible = screen.visibleFrame
        let top = max(32, frame.maxY - visible.maxY + 18)
        let bottom = max(32, visible.minY - frame.minY + 18)
        let leading = max(28, visible.minX - frame.minX + 20)
        let trailing = max(28, frame.maxX - visible.maxX + 20)
        return EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
    }

    private func hideOpaqueDesktopWindows() {
        for win in desktopWindows {
            win.orderOut(nil)
            win.contentView = nil
            win.close()
        }
        desktopWindows.removeAll()
    }

    private func hideTerminalDesktopWindows() {
        for pair in terminalWindowPairs {
            pair.previewWin.orderOut(nil)
            pair.previewWin.contentView = nil
            pair.previewWin.close()
            pair.terminalWin.orderOut(nil)
            pair.terminalWin.contentView = nil
            pair.terminalWin.close()
        }
        terminalWindowPairs.removeAll()
    }

    func hideDesktopWindows() {
        hideOpaqueDesktopWindows()
        hideTerminalDesktopWindows()
    }

    func openSettingsWindow(updateService: UpdateService) {
        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingView(
            rootView: SettingsWindowView(
                state: state,
                settings: settings,
                updateService: updateService,
                onSyncWindows: { [weak self] in
                    self?.syncDesktopWindows()
                },
                onTogglePreview: { [weak self] in
                    self?.togglePreviewWindow()
                }
            )
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 680, height: 480)
        window.isReleasedWhenClosed = false
        window.title = "LyricWall Settings"
        window.titlebarAppearsTransparent = false
        window.toolbarStyle = .unified
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        settingsCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                if let obs = self?.settingsCloseObserver {
                    NotificationCenter.default.removeObserver(obs)
                    self?.settingsCloseObserver = nil
                }
                self?.settingsWindow?.contentView = nil
                self?.settingsWindow = nil
            }
        }

        self.settingsWindow = window
    }

    func togglePreviewWindow() {
        if let existing = previewWindow {
            if existing.isVisible {
                closePreviewWindow()
                return
            } else {
                cleanupPreviewWindow()
            }
        }

        let screen = NSScreen.main ?? NSScreen.screens.first
        let size = screen.map { NSSize(width: min(1280, $0.visibleFrame.width * 0.85), height: min(720, $0.visibleFrame.height * 0.85)) }
            ?? NSSize(width: 1120, height: 630)

        let previewInsets = EdgeInsets(top: 38, leading: 24, bottom: 24, trailing: 24)
        let hosting = NSHostingView(rootView: WallpaperView(state: state, settings: settings, safeInsets: previewInsets))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        // Crucial: ARC owns `previewWindow`; prevent AppKit from double-releasing on close!
        window.isReleasedWhenClosed = false
        window.title = "LyricWall Preview"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .black
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        previewCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.cleanupPreviewWindow()
            }
        }

        self.previewWindow = window
        state.isPreviewOpen = true
    }

    private func closePreviewWindow() {
        let win = previewWindow
        cleanupPreviewWindow()
        win?.orderOut(nil)
        win?.close()
    }

    private func cleanupPreviewWindow() {
        if let obs = previewCloseObserver {
            NotificationCenter.default.removeObserver(obs)
            previewCloseObserver = nil
        }
        if let win = previewWindow {
            win.contentView = nil
        }
        previewWindow = nil
        state.isPreviewOpen = false
    }
}
