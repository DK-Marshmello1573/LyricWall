import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings.shared
    private let playbackMonitor = PlaybackMonitor()
    private let updateService = UpdateService.shared
    private lazy var state = AppState(playbackMonitor: playbackMonitor)
    private lazy var windowController = WallpaperWindowController(state: state, settings: settings)

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupMenuBar()
        setupPlaybackCallbacks()
        observeStateForWindows()

        playbackMonitor.start()
        windowController.syncDesktopWindows()
        updateService.startAutomaticChecks()
    }

    func applicationWillTerminate(_ notification: Notification) {
        updateService.stopAutomaticChecks()
        playbackMonitor.stop()
        windowController.hideDesktopWindows()
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "quote.bubble.fill", accessibilityDescription: "LyricWall")
            button.image?.isTemplate = true
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        self.statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(
                state: state,
                settings: settings,
                updateService: updateService,
                onTogglePreview: { [weak self] in
                    self?.windowController.togglePreviewWindow()
                    self?.popover?.performClose(nil)
                },
                onOpenSettings: { [weak self] in
                    guard let self else { return }
                    self.popover?.performClose(nil)
                    self.windowController.openSettingsWindow(updateService: self.updateService)
                },
                onSyncWindows: { [weak self] in
                    self?.windowController.syncDesktopWindows()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )
        self.popover = popover
    }

    private func setupPlaybackCallbacks() {
        playbackMonitor.onTrackChanged = { [weak self] track, artworkData in
            Task { @MainActor in
                self?.state.handleTrackChange(track, appleMusicArtworkData: artworkData)
            }
        }

        playbackMonitor.onPlaybackStateChanged = { [weak self] isPlaying, position, capturedAt in
            Task { @MainActor in
                self?.state.handlePlaybackState(isPlaying: isPlaying, position: position, capturedAt: capturedAt)
            }
        }

        playbackMonitor.onPermissionError = { [weak self] source in
            Task { @MainActor in
                self?.state.permissionWarningSource = source
            }
        }
    }

    private func observeStateForWindows() {
        state.$isPlaying
            .combineLatest(state.$currentTrack)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.windowController.syncDesktopWindows()
            }
            .store(in: &cancellables)

        settings.$wallpaperTheme
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.windowController.syncDesktopWindows()
            }
            .store(in: &cancellables)

        settings.$terminalWindowsDraggable
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.windowController.updateTerminalInteractivity()
            }
            .store(in: &cancellables)

        settings.$terminalLayoutResetToken
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.windowController.applySavedTerminalWindowFrames()
            }
            .store(in: &cancellables)

        updateService.$availableRelease
            .receive(on: RunLoop.main)
            .sink { [weak self] release in
                self?.updateStatusItemAppearance(updateRelease: release)
            }
            .store(in: &cancellables)
    }

    private func updateStatusItemAppearance(updateRelease: GitHubReleaseInfo?) {
        guard let button = statusItem?.button else { return }
        if let release = updateRelease {
            let symbolName = "quote.bubble.fill"
            let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: "LyricWall — Update Available")
            button.image = base.map { Self.makeBadgedTemplateIcon(from: $0) }
            button.toolTip = "LyricWall — Update available (v\(release.version))"
        } else {
            let img = NSImage(systemSymbolName: "quote.bubble.fill", accessibilityDescription: "LyricWall")
            img?.isTemplate = true
            button.image = img
            button.toolTip = "LyricWall"
        }
    }

    private static func makeBadgedTemplateIcon(from base: NSImage) -> NSImage {
        let size = NSSize(width: 22, height: 18)
        let badged = NSImage(size: size, flipped: false) { rect in
            let iconSize = NSSize(width: 17, height: 16)
            let iconRect = NSRect(x: 1, y: (rect.height - iconSize.height) / 2, width: iconSize.width, height: iconSize.height)
            base.draw(in: iconRect)

            let dotDiameter: CGFloat = 6.0
            let dotRect = NSRect(x: rect.maxX - dotDiameter - 1, y: rect.maxY - dotDiameter - 1, width: dotDiameter, height: dotDiameter)
            NSColor.systemBlue.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        badged.isTemplate = false
        return badged
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}

let app = NSApplication.shared
MainActor.assumeIsolated {
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) {
        app.run()
    }
}
