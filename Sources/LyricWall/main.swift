import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings.shared
    private let playbackMonitor = PlaybackMonitor()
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
    }

    func applicationWillTerminate(_ notification: Notification) {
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
                onTogglePreview: { [weak self] in
                    self?.windowController.togglePreviewWindow()
                    self?.popover?.performClose(nil)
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
