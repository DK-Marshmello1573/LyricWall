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

@MainActor
final class WallpaperWindowController {
    private let state: AppState
    private let settings: AppSettings
    private var desktopWindows: [DesktopWallpaperWindow] = []
    private var lastVisibleFrames: [CGRect] = []
    private var previewWindow: NSWindow?
    private var screenObserver: NSObjectProtocol?
    private var previewCloseObserver: NSObjectProtocol?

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

        let targetVisibleFrames = targetScreens.map(\.visibleFrame)
        let needsRebuild = desktopWindows.count != targetScreens.count ||
            zip(desktopWindows, targetScreens).contains { $0.frame != $1.frame } ||
            lastVisibleFrames != targetVisibleFrames

        if needsRebuild {
            hideDesktopWindows()
            lastVisibleFrames = targetVisibleFrames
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
            for win in desktopWindows {
                win.orderBack(nil)
            }
        }
    }

    private func safeInsets(for screen: NSScreen) -> EdgeInsets {
        let frame = screen.frame
        let visible = screen.visibleFrame
        let top = max(24, frame.maxY - visible.maxY + 18)
        let bottom = max(24, visible.minY - frame.minY + 18)
        let leading = max(28, visible.minX - frame.minX + 20)
        let trailing = max(28, frame.maxX - visible.maxX + 20)
        return EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
    }

    func hideDesktopWindows() {
        for win in desktopWindows {
            win.orderOut(nil)
            win.contentView = nil
            win.close()
        }
        desktopWindows.removeAll()
        lastVisibleFrames.removeAll()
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
