import AppKit
import AVFoundation
import QuartzCore

final class LoopingVideoNSView: NSView {
    private var player: AVPlayer?
    private var playerLayer: AVPlayerLayer?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var keepUpObservation: NSKeyValueObservation?
    private var currentURL: URL?
    private var shouldPlay: Bool = true
    private var isReady: Bool = false
    private var didRetryWithoutHeaders: Bool = false
    private var onReadyChange: ((Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        tearDown()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer?.frame = bounds
        CATransaction.commit()
    }

    func configure(url: URL?, shouldPlay: Bool, onReadyChange: @escaping (Bool) -> Void) {
        self.shouldPlay = shouldPlay
        self.onReadyChange = onReadyChange

        if url == currentURL {
            if let player {
                if shouldPlay {
                    if player.rate == 0 || player.timeControlStatus != .playing {
                        player.play()
                    }
                } else if player.rate != 0 {
                    player.pause()
                }
            }
            return
        }

        // Only notify not-ready if we were previously ready or clearing URL
        let hadURL = (currentURL != nil)
        tearDown()
        currentURL = url
        didRetryWithoutHeaders = false
        isReady = false

        guard let url else {
            if hadURL {
                onReadyChange(false)
            }
            return
        }

        if hadURL {
            onReadyChange(false)
        }
        loadPlayer(url: url, includeCustomHeaders: true)
    }

    private func loadPlayer(url: URL, includeCustomHeaders: Bool) {
        let asset: AVURLAsset
        if includeCustomHeaders {
            asset = AVURLAsset(url: url, options: [
                "AVURLAssetHTTPHeaderFieldsKey": [
                    "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15",
                    "Origin": "https://music.apple.com",
                    "Referer": "https://music.apple.com/"
                ]
            ])
        } else {
            asset = AVURLAsset(url: url)
        }

        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 2.0

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.isMuted = true
        avPlayer.actionAtItemEnd = .none
        avPlayer.automaticallyWaitsToMinimizeStalling = false
        avPlayer.preventsDisplaySleepDuringVideoPlayback = false

        let avLayer = AVPlayerLayer(player: avPlayer)
        avLayer.videoGravity = .resizeAspectFill
        avLayer.frame = bounds
        avLayer.opacity = 0.0

        layer?.addSublayer(avLayer)

        self.player = avPlayer
        self.playerLayer = avLayer

        // Kick off playback immediately when requested so song switches never stall paused
        if self.shouldPlay {
            avPlayer.play()
        }

        statusObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] observedItem, _ in
            DispatchQueue.main.async {
                guard let self, self.player?.currentItem === observedItem else { return }
                switch observedItem.status {
                case .readyToPlay:
                    self.markReadyIfNeeded()
                    if self.shouldPlay {
                        self.player?.play()
                    }
                case .failed:
                    if includeCustomHeaders && !self.didRetryWithoutHeaders, let retryURL = self.currentURL {
                        self.didRetryWithoutHeaders = true
                        self.tearDownKeepingURL()
                        self.loadPlayer(url: retryURL, includeCustomHeaders: false)
                    } else {
                        self.isReady = false
                        self.onReadyChange?(false)
                    }
                default:
                    break
                }
            }
        }

        keepUpObservation = item.observe(\.isPlaybackLikelyToKeepUp, options: [.new]) { [weak self] observedItem, _ in
            DispatchQueue.main.async {
                guard let self, self.player?.currentItem === observedItem else { return }
                if observedItem.isPlaybackLikelyToKeepUp && self.shouldPlay && self.player?.rate == 0 {
                    self.player?.play()
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self, let player = self.player else { return }
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                guard finished, let self, self.shouldPlay else { return }
                self.player?.play()
            }
        }
    }

    private func markReadyIfNeeded() {
        guard !isReady else { return }
        isReady = true
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = playerLayer?.opacity ?? 0.0
        anim.toValue = 1.0
        anim.duration = 0.65
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        playerLayer?.add(anim, forKey: "fadeIn")
        playerLayer?.opacity = 1.0
        onReadyChange?(true)
    }

    private func tearDownKeepingURL() {
        statusObservation?.invalidate()
        statusObservation = nil
        keepUpObservation?.invalidate()
        keepUpObservation = nil
        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
            endObserver = nil
        }
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        playerLayer?.removeFromSuperlayer()
        playerLayer = nil
        isReady = false
    }

    func tearDown() {
        tearDownKeepingURL()
        currentURL = nil
    }
}
