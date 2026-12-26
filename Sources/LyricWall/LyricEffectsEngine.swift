import AppKit
import CoreGraphics
import CoreText
import QuartzCore

// MARK: - Active Word Anchor

struct ActiveWordAnchor {
    let lineID: Int
    let wordIndex: Int
    let wordRect: CGRect       // Bounding rect of current word in LyricsStageNSView (top-down) coords
    let cursorPoint: CGPoint   // Exact (x, y) of the singing wipe tip in LyricsStageNSView coords
    let wordProgress: CGFloat  // 0...1 through the current word
    let lineHeight: CGFloat    // Active line typographic height for proportional effect sizing
    let isActivelySinging: Bool
    let isLineSettled: Bool    // True once the active line has finished scrolling into its resting position
}

// MARK: - Sprite Kinds

private enum EffectSpriteKind: Hashable {
    case fourPointStar
    case fivePointStar
    case diamondGlint
    case bokehOrb
    case petal
    case noteSingle
    case noteDouble
    case noteBeamed
    case rippleRing
    case auraGlow
}

private struct SpriteCacheKey: Hashable {
    let kind: EffectSpriteKind
    let colorIndex: Int
}

// MARK: - Pooled Particle Model

private struct EffectParticle {
    let layer: CALayer
    let isBackground: Bool
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var gravity: CGFloat
    var drag: CGFloat
    var age: CGFloat
    var lifetime: CGFloat
    var baseSize: CGFloat
    var startScale: CGFloat
    var peakScale: CGFloat
    var endScale: CGFloat
    var easeOutExpansion: Bool
    var rotation: CGFloat
    var angularVelocity: CGFloat
    var swayAmplitude: CGFloat
    var swayFrequency: CGFloat
    var swayPhase: CGFloat
    var tumbleFrequency: CGFloat
    var tumblePhase: CGFloat
    var twinkleFrequency: CGFloat
    var twinklePhase: CGFloat
    var peakOpacity: CGFloat
    var fadeInFraction: CGFloat
}

private struct RibbonSample {
    let x: CGFloat
    let y: CGFloat
    let timestamp: CFTimeInterval
}

// MARK: - Lyric Effects Engine

final class LyricEffectsEngine {
    let backgroundLayer: CALayer
    let foregroundLayer: CALayer

    private var currentEffect: LyricVisualEffect = .none
    private var currentColorMode: VisualEffectColorMode = .album
    private var currentIntensity: CGFloat = 1.0
    private var currentPalette: ArtworkPalette = .default
    private var resolvedColors: [RGBColor] = []

    private var spriteCache: [SpriteCacheKey: CGImage] = [:]
    private var activeParticles: [EffectParticle] = []
    private var fgPool: [CALayer] = []
    private var bgPool: [CALayer] = []
    private let maxParticles = 110

    // Word-change tracking
    private var lastLineID: Int = -1
    private var lastWordIndex: Int = -1
    private var lastWordOnsetTime: CFTimeInterval = 0
    private var continuousSpawnAccumulator: CGFloat = 0

    // Word Aura state
    private let auraLayer = CALayer()
    private var auraPos: CGPoint = .zero
    private var auraSize: CGSize = .zero
    private var auraOpacity: CGFloat = 0
    private var auraPulse: CGFloat = 0
    private var auraInitialized: Bool = false

    // Aurora Ribbon state (multi-sheath tapered liquid-light waves)
    private let ribbonHaloLayer = CAShapeLayer()
    private let ribbonOuterLayer = CAShapeLayer()
    private let ribbonMidLayer = CAShapeLayer()
    private let ribbonCoreLayer = CAShapeLayer()
    private let ribbonAccentOuterLayer = CAShapeLayer()
    private let ribbonAccentCoreLayer = CAShapeLayer()
    private var fadingRibbonLayers: [(layer: CALayer, alpha: CGFloat, decayRate: CGFloat)] = []
    private var ribbonSamples: [RibbonSample] = []
    private var ribbonLineID: Int = -1
    private var ribbonFadeAlpha: CGFloat = 0
    private var ribbonLastLineHeight: CGFloat = 48
    private var ribbonHeadX: CGFloat = 0
    private var ribbonTailX: CGFloat = 0
    private var ribbonSpineY: CGFloat = 0
    private var ribbonHasBounds: Bool = false
    private var lastRibbonPoint: CGPoint?

    init() {
        // LyricsStageNSView has isFlipped = true, so its backing layer is already
        // top-down (isGeometryFlipped = true). Keep backgroundLayer and foregroundLayer
        // unflipped so they inherit top-down coordinates cleanly without double-flipping.
        backgroundLayer = CALayer()
        backgroundLayer.masksToBounds = false

        foregroundLayer = CALayer()
        foregroundLayer.masksToBounds = false

        // Aura layer (sits behind lyric text)
        auraLayer.opacity = 0
        auraLayer.masksToBounds = false
        backgroundLayer.addSublayer(auraLayer)

        // Aurora Ribbon layers (sit behind lyric text for silky glowing waves,
        // inheriting backgroundLayer's top-down coordinate space directly).
        for shape in [
            ribbonHaloLayer,
            ribbonOuterLayer,
            ribbonAccentOuterLayer,
            ribbonMidLayer,
            ribbonAccentCoreLayer,
            ribbonCoreLayer
        ] {
            shape.strokeColor = nil
            shape.opacity = 0
            shape.masksToBounds = false
            backgroundLayer.addSublayer(shape)
        }

        rebuildColorsAndSprites()
    }

    func updateBounds(_ bounds: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.frame = bounds
        foregroundLayer.frame = bounds
        for shape in [
            ribbonHaloLayer,
            ribbonOuterLayer,
            ribbonAccentOuterLayer,
            ribbonMidLayer,
            ribbonAccentCoreLayer,
            ribbonCoreLayer
        ] {
            shape.frame = bounds
        }
        for entry in fadingRibbonLayers {
            entry.layer.frame = bounds
        }
        CATransaction.commit()
    }

    func configure(
        effect: LyricVisualEffect,
        colorMode: VisualEffectColorMode,
        intensity: Double,
        palette: ArtworkPalette
    ) {
        let clampedIntensity = CGFloat(max(0.25, min(1.8, intensity)))
        let effectChanged = (effect != currentEffect)
        let colorChanged = (colorMode != currentColorMode) || (palette != currentPalette)

        currentEffect = effect
        currentColorMode = colorMode
        currentIntensity = clampedIntensity
        currentPalette = palette

        if colorChanged {
            rebuildColorsAndSprites()
        }

        if effectChanged {
            resetTransientState(clearParticles: effect == .none)
            if effect == .wordAura {
                refreshAuraAppearance()
            } else if effect == .auroraRibbon {
                refreshRibbonColors()
            }
        } else if colorChanged {
            refreshAuraAppearance()
            refreshRibbonColors()
        }
    }

    func handleTrackOrSeekReset() {
        lastLineID = -1
        lastWordIndex = -1
        ribbonSamples.removeAll()
        ribbonLineID = -1
        ribbonFadeAlpha = 0
        ribbonHasBounds = false
        lastRibbonPoint = nil
        auraInitialized = false
        clearRibbonPaths()
    }

    private func resetTransientState(clearParticles: Bool) {
        continuousSpawnAccumulator = 0
        lastLineID = -1
        lastWordIndex = -1
        ribbonSamples.removeAll()
        ribbonLineID = -1
        ribbonFadeAlpha = 0
        ribbonHasBounds = false
        lastRibbonPoint = nil
        auraInitialized = false

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        auraLayer.opacity = 0
        auraOpacity = 0
        clearRibbonPaths()
        if clearParticles {
            for p in activeParticles {
                recycleLayer(p.layer, isBackground: p.isBackground)
            }
            activeParticles.removeAll()
        }
        CATransaction.commit()
    }

    private func clearRibbonPaths() {
        for shape in [
            ribbonHaloLayer,
            ribbonOuterLayer,
            ribbonAccentOuterLayer,
            ribbonMidLayer,
            ribbonAccentCoreLayer,
            ribbonCoreLayer
        ] {
            shape.path = nil
            shape.opacity = 0
        }
    }

    /// Detaches a lightweight visual copy of the current ribbon so it can fade out smoothly in place
    /// when switching lines or wrapping to a new visual row.
    private func spawnFadingRibbonSnapshot(decayRate: CGFloat = 4.2) {
        guard ribbonFadeAlpha > 0.03, ribbonCoreLayer.path != nil else { return }

        let container = CALayer()
        container.frame = backgroundLayer.bounds
        container.masksToBounds = false
        container.opacity = 1.0

        for src in [
            ribbonHaloLayer,
            ribbonOuterLayer,
            ribbonAccentOuterLayer,
            ribbonMidLayer,
            ribbonAccentCoreLayer,
            ribbonCoreLayer
        ] {
            guard let path = src.path, src.opacity > 0.005 else { continue }
            let clone = CAShapeLayer()
            clone.frame = container.bounds
            clone.path = path
            clone.fillColor = src.fillColor
            clone.strokeColor = nil
            clone.opacity = src.opacity
            container.addSublayer(clone)
        }

        guard let sublayers = container.sublayers, !sublayers.isEmpty else { return }
        backgroundLayer.insertSublayer(container, below: ribbonHaloLayer)
        fadingRibbonLayers.append((layer: container, alpha: 1.0, decayRate: decayRate))

        // Keep at most 4 simultaneous fading ghosts
        while fadingRibbonLayers.count > 4 {
            let oldest = fadingRibbonLayers.removeFirst()
            oldest.layer.removeFromSuperlayer()
        }
    }

    private func stepFadingRibbons(dt: CGFloat, scrollDeltaY: CGFloat) {
        guard !fadingRibbonLayers.isEmpty else { return }
        var i = fadingRibbonLayers.count - 1
        while i >= 0 {
            var entry = fadingRibbonLayers[i]
            entry.alpha *= exp(-dt * entry.decayRate)
            if entry.alpha <= 0.01 {
                entry.layer.removeFromSuperlayer()
                fadingRibbonLayers.remove(at: i)
            } else {
                if scrollDeltaY != 0 {
                    entry.layer.position.y += scrollDeltaY
                }
                entry.layer.opacity = Float(entry.alpha)
                fadingRibbonLayers[i] = entry
            }
            i -= 1
        }
    }

    private func applyRibbonOpacity() {
        let intensityAlpha = min(1.15, 0.72 + 0.32 * currentIntensity) * ribbonFadeAlpha
        ribbonHaloLayer.opacity = Float(min(1.0, 0.11 * intensityAlpha))
        ribbonOuterLayer.opacity = Float(min(1.0, 0.22 * intensityAlpha))
        ribbonMidLayer.opacity = Float(min(1.0, 0.42 * intensityAlpha))
        ribbonCoreLayer.opacity = Float(min(1.0, 0.82 * intensityAlpha))
        ribbonAccentOuterLayer.opacity = Float(min(1.0, 0.20 * intensityAlpha))
        ribbonAccentCoreLayer.opacity = Float(min(1.0, 0.56 * intensityAlpha))
    }

    // MARK: - Frame Update

    func step(dt: CGFloat, anchor: ActiveWordAnchor?, isPlaying: Bool, scrollDeltaY: CGFloat = 0) {
        if currentEffect == .none && activeParticles.isEmpty && fadingRibbonLayers.isEmpty {
            return
        }

        let now = CACurrentMediaTime()

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if let anchor, isPlaying, anchor.isActivelySinging, currentEffect != .none {
            let isNewWord = (anchor.lineID != lastLineID || anchor.wordIndex != lastWordIndex)
            let isLineSwitch = (anchor.lineID != lastLineID)

            if isNewWord {
                lastLineID = anchor.lineID
                lastWordIndex = anchor.wordIndex
                handleWordOnset(anchor: anchor, isLineSwitch: isLineSwitch, now: now)
            }

            handleContinuousEmission(dt: dt, anchor: anchor, now: now)
        } else {
            // Smoothly fade aura & ribbon when paused or idle
            updateAura(dt: dt, anchor: nil, isPlaying: false)
            updateRibbon(dt: dt, anchor: nil, isPlaying: false, now: now)
        }

        stepFadingRibbons(dt: dt, scrollDeltaY: scrollDeltaY)
        stepParticles(dt: dt)

        CATransaction.commit()
    }

    // MARK: - Word Onset Triggers

    private func handleWordOnset(anchor: ActiveWordAnchor, isLineSwitch: Bool, now: CFTimeInterval) {
        let onsetGap = now - lastWordOnsetTime
        lastWordOnsetTime = now

        switch currentEffect {
        case .none:
            break

        case .starburst:
            // Burst crisp 4-point & 5-point stars radiating out of the newly sung word!
            let baseCount = onsetGap < 0.16 ? 3 : 5
            let count = max(2, Int(round(CGFloat(baseCount) * currentIntensity)))
            for i in 0..<count {
                let frac = count > 1 ? CGFloat(i) / CGFloat(count - 1) : 0.5
                let jitterX = CGFloat.random(in: -0.08...0.08) * max(18, anchor.wordRect.width)
                let spawnX = anchor.wordRect.minX + anchor.wordRect.width * frac + jitterX
                let spawnY = anchor.wordRect.midY + CGFloat.random(in: -0.30...0.28) * anchor.wordRect.height

                // Fan outward, biased upward so stars burst cleanly out of the word
                let baseAngle = -CGFloat.pi * 0.88 + frac * (CGFloat.pi * 0.76)
                let angle = baseAngle + CGFloat.random(in: -0.45...0.45)
                let speed = CGFloat.random(in: 52...135) * (0.85 + 0.25 * currentIntensity)

                let kind: EffectSpriteKind
                let roll = CGFloat.random(in: 0...1)
                if roll < 0.62 {
                    kind = .fourPointStar
                } else if roll < 0.86 {
                    kind = .fivePointStar
                } else {
                    kind = .diamondGlint
                }

                let scaleFactor = max(0.75, min(1.35, anchor.lineHeight / 52.0))
                let size = CGFloat.random(in: 12...24) * scaleFactor * (0.85 + 0.20 * currentIntensity)

                spawnParticle(
                    kind: kind,
                    isBackground: false,
                    x: spawnX,
                    y: spawnY,
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed - CGFloat.random(in: 10...28),
                    gravity: -20,
                    drag: CGFloat.random(in: 2.1...3.1),
                    lifetime: CGFloat.random(in: 0.85...1.45),
                    baseSize: size,
                    startScale: 0.18,
                    peakScale: 1.08,
                    endScale: 0.15,
                    easeOutExpansion: false,
                    rotation: CGFloat.random(in: 0...(CGFloat.pi * 2)),
                    angularVelocity: CGFloat.random(in: -2.6...2.6),
                    swayAmplitude: CGFloat.random(in: 2...7),
                    swayFrequency: CGFloat.random(in: 2.0...4.0),
                    tumbleFrequency: 0,
                    twinkleFrequency: CGFloat.random(in: 6.5...12.0),
                    peakOpacity: min(1.0, CGFloat.random(in: 0.82...1.0)),
                    fadeInFraction: 0.08
                )
            }

        case .sparkleTrail:
            // Tiny glint pop at the start of each new word
            let popCount = max(1, Int(round(2.0 * currentIntensity)))
            for _ in 0..<popCount {
                let angle = CGFloat.random(in: -CGFloat.pi...0)
                let speed = CGFloat.random(in: 24...62)
                spawnParticle(
                    kind: .fourPointStar,
                    isBackground: false,
                    x: anchor.cursorPoint.x + CGFloat.random(in: -4...6),
                    y: anchor.cursorPoint.y + CGFloat.random(in: -10...10),
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed,
                    gravity: -14,
                    drag: 2.6,
                    lifetime: CGFloat.random(in: 0.65...1.05),
                    baseSize: CGFloat.random(in: 11...18) * (0.85 + 0.2 * currentIntensity),
                    startScale: 0.2,
                    peakScale: 1.0,
                    endScale: 0.1,
                    easeOutExpansion: false,
                    rotation: CGFloat.random(in: 0...(.pi)),
                    angularVelocity: CGFloat.random(in: -2.0...2.0),
                    swayAmplitude: 3,
                    swayFrequency: 3.0,
                    tumbleFrequency: 0,
                    twinkleFrequency: CGFloat.random(in: 8.0...14.0),
                    peakOpacity: 0.95,
                    fadeInFraction: 0.08
                )
            }

        case .embers:
            // Warm lift puff of bokeh embers from the word
            let count = max(1, Int(round(2.5 * currentIntensity)))
            for _ in 0..<count {
                spawnEmber(in: anchor.wordRect, lineHeight: anchor.lineHeight, burstBoost: true)
            }

        case .petals:
            let count = max(1, Int(round(2.0 * currentIntensity)))
            for _ in 0..<count {
                spawnPetal(in: anchor.wordRect, lineHeight: anchor.lineHeight)
            }

        case .musicNotes:
            // Respect a slight minimum gap so rapid rap/fast lyrics stay crisp & readable
            guard onsetGap > 0.15 || isLineSwitch else { return }
            let count = (currentIntensity > 1.25 && onsetGap > 0.30) ? 2 : 1
            let noteKinds: [EffectSpriteKind] = [.noteSingle, .noteDouble, .noteBeamed]
            let scaleFactor = max(0.75, min(1.35, anchor.lineHeight / 52.0))
            for _ in 0..<count {
                let kind = noteKinds.randomElement() ?? .noteSingle
                let spawnX = anchor.wordRect.minX + CGFloat.random(in: 0.15...0.85) * anchor.wordRect.width
                let spawnY = anchor.wordRect.midY - anchor.wordRect.height * CGFloat.random(in: 0.05...0.35)
                spawnParticle(
                    kind: kind,
                    isBackground: false,
                    x: spawnX,
                    y: spawnY,
                    vx: CGFloat.random(in: -26...38),
                    vy: CGFloat.random(in: -95...(-56)) * (0.88 + 0.16 * currentIntensity),
                    gravity: -10,
                    drag: 1.55,
                    lifetime: CGFloat.random(in: 1.15...1.75),
                    baseSize: CGFloat.random(in: 22...32) * scaleFactor * (0.85 + 0.18 * currentIntensity),
                    startScale: 0.22,
                    peakScale: 1.05,
                    endScale: 0.72,
                    easeOutExpansion: false,
                    rotation: CGFloat.random(in: -0.24...0.24),
                    angularVelocity: CGFloat.random(in: -0.35...0.35),
                    swayAmplitude: CGFloat.random(in: 10...22),
                    swayFrequency: CGFloat.random(in: 2.2...3.4),
                    tumbleFrequency: 0,
                    twinkleFrequency: 0,
                    peakOpacity: min(0.95, 0.78 + 0.14 * currentIntensity),
                    fadeInFraction: 0.10
                )
            }

        case .ripples:
            guard onsetGap > 0.11 || isLineSwitch else { return }
            let baseDiameter = max(anchor.lineHeight * 1.15, min(anchor.wordRect.width * 1.1, anchor.lineHeight * 2.2))
            spawnParticle(
                kind: .rippleRing,
                isBackground: true,
                x: anchor.wordRect.midX,
                y: anchor.wordRect.midY,
                vx: 0,
                vy: 0,
                gravity: 0,
                drag: 0,
                lifetime: CGFloat.random(in: 0.85...1.25),
                baseSize: baseDiameter * (0.85 + 0.22 * currentIntensity),
                startScale: 0.22,
                peakScale: 1.0,
                endScale: 2.35,
                easeOutExpansion: true,
                rotation: 0,
                angularVelocity: 0,
                swayAmplitude: 0,
                swayFrequency: 0,
                tumbleFrequency: 0,
                twinkleFrequency: 0,
                peakOpacity: min(0.88, 0.58 * currentIntensity),
                fadeInFraction: 0.09
            )
            // Subtle crisp micro-sparks at ripple center
            let sparkCount = max(1, Int(round(2.0 * currentIntensity)))
            for _ in 0..<sparkCount {
                let angle = CGFloat.random(in: 0...(CGFloat.pi * 2))
                let speed = CGFloat.random(in: 28...64)
                spawnParticle(
                    kind: .diamondGlint,
                    isBackground: false,
                    x: anchor.wordRect.midX + CGFloat.random(in: -8...8),
                    y: anchor.wordRect.midY + CGFloat.random(in: -6...6),
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed,
                    gravity: 0,
                    drag: 2.4,
                    lifetime: CGFloat.random(in: 0.55...0.9),
                    baseSize: CGFloat.random(in: 8...13),
                    startScale: 0.2,
                    peakScale: 1.0,
                    endScale: 0.1,
                    easeOutExpansion: false,
                    rotation: angle,
                    angularVelocity: 0,
                    swayAmplitude: 0,
                    swayFrequency: 0,
                    tumbleFrequency: 0,
                    twinkleFrequency: 8.0,
                    peakOpacity: 0.85,
                    fadeInFraction: 0.08
                )
            }

        case .wordAura:
            auraPulse = 1.0
            // One ultra-subtle mote near the aura
            if CGFloat.random(in: 0...1) < 0.65 * currentIntensity {
                spawnParticle(
                    kind: .bokehOrb,
                    isBackground: false,
                    x: anchor.wordRect.midX + CGFloat.random(in: -anchor.wordRect.width * 0.4...anchor.wordRect.width * 0.4),
                    y: anchor.wordRect.midY + CGFloat.random(in: -anchor.wordRect.height * 0.35...anchor.wordRect.height * 0.35),
                    vx: CGFloat.random(in: -14...14),
                    vy: CGFloat.random(in: -26...(-8)),
                    gravity: -6,
                    drag: 1.2,
                    lifetime: CGFloat.random(in: 1.0...1.6),
                    baseSize: CGFloat.random(in: 8...15),
                    startScale: 0.2,
                    peakScale: 1.0,
                    endScale: 0.2,
                    easeOutExpansion: false,
                    rotation: 0,
                    angularVelocity: 0,
                    swayAmplitude: 8,
                    swayFrequency: 1.8,
                    tumbleFrequency: 0,
                    twinkleFrequency: 4.0,
                    peakOpacity: 0.55,
                    fadeInFraction: 0.20
                )
            }

        case .auroraRibbon:
            if isLineSwitch {
                // Fade out the previous line's ribbon gracefully instead of popping it away
                spawnFadingRibbonSnapshot(decayRate: 4.0)
                ribbonLineID = anchor.lineID
                ribbonSamples.removeAll()
                lastRibbonPoint = nil
                ribbonFadeAlpha = 0
                ribbonHasBounds = false
                clearRibbonPaths()
            }
        }
    }

    // MARK: - Continuous Frame Emission

    private func handleContinuousEmission(dt: CGFloat, anchor: ActiveWordAnchor, now: CFTimeInterval) {
        // Update stateful layer effects
        updateAura(dt: dt, anchor: anchor, isPlaying: true)
        updateRibbon(dt: dt, anchor: anchor, isPlaying: true, now: now)

        switch currentEffect {
        case .none, .ripples, .wordAura:
            break

        case .starburst:
            // Steady delicate stardust trailing off the singing tip while inside a word
            let rate: CGFloat = 11.0 * currentIntensity
            continuousSpawnAccumulator += dt * rate
            while continuousSpawnAccumulator >= 1.0 {
                continuousSpawnAccumulator -= 1.0
                let kind: EffectSpriteKind = CGFloat.random(in: 0...1) < 0.55 ? .fourPointStar : .diamondGlint
                let spawnX = anchor.cursorPoint.x + CGFloat.random(in: -14...6)
                let spawnY = anchor.cursorPoint.y + CGFloat.random(in: -anchor.lineHeight * 0.34...anchor.lineHeight * 0.28)
                let angle = CGFloat.random(in: -CGFloat.pi * 0.95...(-CGFloat.pi * 0.05))
                let speed = CGFloat.random(in: 16...55)
                spawnParticle(
                    kind: kind,
                    isBackground: false,
                    x: spawnX,
                    y: spawnY,
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed - 8,
                    gravity: -16,
                    drag: 2.0,
                    lifetime: CGFloat.random(in: 0.65...1.15),
                    baseSize: CGFloat.random(in: 7...14) * (0.85 + 0.2 * currentIntensity),
                    startScale: 0.2,
                    peakScale: 1.0,
                    endScale: 0.1,
                    easeOutExpansion: false,
                    rotation: CGFloat.random(in: 0...(.pi * 2)),
                    angularVelocity: CGFloat.random(in: -2.2...2.2),
                    swayAmplitude: 4,
                    swayFrequency: 3.2,
                    tumbleFrequency: 0,
                    twinkleFrequency: CGFloat.random(in: 8.0...15.0),
                    peakOpacity: CGFloat.random(in: 0.68...0.94),
                    fadeInFraction: 0.10
                )
            }

        case .sparkleTrail:
            // Dense, silky stream of micro-glints & stars streaming right off the singing edge
            let rate: CGFloat = 34.0 * currentIntensity
            continuousSpawnAccumulator += dt * rate
            while continuousSpawnAccumulator >= 1.0 {
                continuousSpawnAccumulator -= 1.0
                let roll = CGFloat.random(in: 0...1)
                let kind: EffectSpriteKind = roll < 0.55 ? .diamondGlint : (roll < 0.85 ? .fourPointStar : .bokehOrb)
                let spreadY = anchor.lineHeight * 0.34
                spawnParticle(
                    kind: kind,
                    isBackground: false,
                    x: anchor.cursorPoint.x + CGFloat.random(in: -8...4),
                    y: anchor.cursorPoint.y + CGFloat.random(in: -spreadY...spreadY),
                    vx: CGFloat.random(in: -34...(-4)),
                    vy: CGFloat.random(in: -38...14),
                    gravity: -14,
                    drag: 2.2,
                    lifetime: CGFloat.random(in: 0.55...1.10),
                    baseSize: CGFloat.random(in: 6...14) * (0.85 + 0.18 * currentIntensity),
                    startScale: 0.25,
                    peakScale: 1.0,
                    endScale: 0.08,
                    easeOutExpansion: false,
                    rotation: CGFloat.random(in: 0...(.pi * 2)),
                    angularVelocity: CGFloat.random(in: -2.5...2.5),
                    swayAmplitude: CGFloat.random(in: 3...9),
                    swayFrequency: CGFloat.random(in: 2.5...4.8),
                    tumbleFrequency: 0,
                    twinkleFrequency: CGFloat.random(in: 9.0...16.0),
                    peakOpacity: CGFloat.random(in: 0.62...0.96),
                    fadeInFraction: 0.08
                )
            }

        case .embers:
            let rate: CGFloat = 14.0 * currentIntensity
            continuousSpawnAccumulator += dt * rate
            while continuousSpawnAccumulator >= 1.0 {
                continuousSpawnAccumulator -= 1.0
                spawnEmber(in: anchor.wordRect, lineHeight: anchor.lineHeight, burstBoost: false)
            }

        case .petals:
            let rate: CGFloat = 8.5 * currentIntensity
            continuousSpawnAccumulator += dt * rate
            while continuousSpawnAccumulator >= 1.0 {
                continuousSpawnAccumulator -= 1.0
                spawnPetal(in: anchor.wordRect, lineHeight: anchor.lineHeight)
            }

        case .musicNotes:
            // Occasional extra note on long held words
            let rate: CGFloat = 1.6 * currentIntensity
            continuousSpawnAccumulator += dt * rate
            while continuousSpawnAccumulator >= 1.0 {
                continuousSpawnAccumulator -= 1.0
                let noteKinds: [EffectSpriteKind] = [.noteSingle, .noteDouble]
                let scaleFactor = max(0.75, min(1.3, anchor.lineHeight / 52.0))
                spawnParticle(
                    kind: noteKinds.randomElement() ?? .noteSingle,
                    isBackground: false,
                    x: anchor.cursorPoint.x + CGFloat.random(in: -10...10),
                    y: anchor.cursorPoint.y - anchor.lineHeight * 0.15,
                    vx: CGFloat.random(in: -18...26),
                    vy: CGFloat.random(in: -74...(-44)),
                    gravity: -8,
                    drag: 1.4,
                    lifetime: CGFloat.random(in: 1.1...1.6),
                    baseSize: CGFloat.random(in: 18...26) * scaleFactor,
                    startScale: 0.25,
                    peakScale: 1.0,
                    endScale: 0.7,
                    easeOutExpansion: false,
                    rotation: CGFloat.random(in: -0.2...0.2),
                    angularVelocity: CGFloat.random(in: -0.3...0.3),
                    swayAmplitude: 14,
                    swayFrequency: 2.4,
                    tumbleFrequency: 0,
                    twinkleFrequency: 0,
                    peakOpacity: 0.78,
                    fadeInFraction: 0.12
                )
            }

        case .auroraRibbon:
            // Only emit trailing aurora stardust once the line has settled into place
            guard anchor.isLineSettled else { break }
            let rate: CGFloat = 13.0 * currentIntensity
            continuousSpawnAccumulator += dt * rate
            while continuousSpawnAccumulator >= 1.0 {
                continuousSpawnAccumulator -= 1.0
                let waveOffset = sin(anchor.cursorPoint.x * 0.032 - CGFloat(now) * 4.2) * (anchor.lineHeight * 0.16)
                spawnParticle(
                    kind: CGFloat.random(in: 0...1) < 0.6 ? .diamondGlint : .fourPointStar,
                    isBackground: false,
                    x: anchor.cursorPoint.x + CGFloat.random(in: -10...4),
                    y: anchor.cursorPoint.y + waveOffset + CGFloat.random(in: -10...10),
                    vx: CGFloat.random(in: -22...6),
                    vy: CGFloat.random(in: -28...12),
                    gravity: -10,
                    drag: 2.0,
                    lifetime: CGFloat.random(in: 0.55...1.0),
                    baseSize: CGFloat.random(in: 7...13),
                    startScale: 0.2,
                    peakScale: 1.0,
                    endScale: 0.1,
                    easeOutExpansion: false,
                    rotation: CGFloat.random(in: 0...(.pi)),
                    angularVelocity: CGFloat.random(in: -2...2),
                    swayAmplitude: 5,
                    swayFrequency: 3.0,
                    tumbleFrequency: 0,
                    twinkleFrequency: 10.0,
                    peakOpacity: 0.82,
                    fadeInFraction: 0.10
                )
            }
        }
    }

    private func spawnEmber(in wordRect: CGRect, lineHeight: CGFloat, burstBoost: Bool) {
        let spawnX = wordRect.minX + CGFloat.random(in: 0...1) * max(12, wordRect.width)
        let spawnY = wordRect.midY + CGFloat.random(in: -0.30...0.35) * wordRect.height
        let scaleFactor = max(0.75, min(1.35, lineHeight / 52.0))
        let isLargeBokeh = CGFloat.random(in: 0...1) < 0.45
        let size = (isLargeBokeh ? CGFloat.random(in: 14...28) : CGFloat.random(in: 6...13)) * scaleFactor * (0.85 + 0.2 * currentIntensity)

        spawnParticle(
            kind: .bokehOrb,
            isBackground: isLargeBokeh && CGFloat.random(in: 0...1) < 0.4,
            x: spawnX,
            y: spawnY,
            vx: CGFloat.random(in: -18...18),
            vy: CGFloat.random(in: (burstBoost ? -76 : -54)...(-24)),
            gravity: -18,
            drag: 0.75,
            lifetime: CGFloat.random(in: 1.25...2.25),
            baseSize: size,
            startScale: 0.25,
            peakScale: 1.05,
            endScale: 0.35,
            easeOutExpansion: false,
            rotation: 0,
            angularVelocity: 0,
            swayAmplitude: CGFloat.random(in: 14...34),
            swayFrequency: CGFloat.random(in: 1.6...3.2),
            tumbleFrequency: 0,
            twinkleFrequency: CGFloat.random(in: 3.0...6.5),
            peakOpacity: isLargeBokeh ? CGFloat.random(in: 0.48...0.78) : CGFloat.random(in: 0.72...0.96),
            fadeInFraction: 0.16
        )
    }

    private func spawnPetal(in wordRect: CGRect, lineHeight: CGFloat) {
        let spawnX = wordRect.minX + CGFloat.random(in: 0...1) * max(12, wordRect.width)
        let spawnY = wordRect.midY + CGFloat.random(in: -0.35...0.25) * wordRect.height
        let scaleFactor = max(0.75, min(1.35, lineHeight / 52.0))

        spawnParticle(
            kind: .petal,
            isBackground: false,
            x: spawnX,
            y: spawnY,
            vx: CGFloat.random(in: 16...58),
            vy: CGFloat.random(in: -52...(-12)),
            gravity: 16, // Gentle breeze arc: lifts slightly then drifts softly
            drag: 0.85,
            lifetime: CGFloat.random(in: 1.45...2.40),
            baseSize: CGFloat.random(in: 14...24) * scaleFactor * (0.85 + 0.18 * currentIntensity),
            startScale: 0.25,
            peakScale: 1.0,
            endScale: 0.65,
            easeOutExpansion: false,
            rotation: CGFloat.random(in: 0...(.pi * 2)),
            angularVelocity: CGFloat.random(in: -2.2...2.2),
            swayAmplitude: CGFloat.random(in: 14...28),
            swayFrequency: CGFloat.random(in: 1.5...2.8),
            tumbleFrequency: CGFloat.random(in: 3.0...6.0),
            twinkleFrequency: 0,
            peakOpacity: CGFloat.random(in: 0.64...0.92),
            fadeInFraction: 0.12
        )
    }

    // MARK: - Word Aura

    private func updateAura(dt: CGFloat, anchor: ActiveWordAnchor?, isPlaying: Bool) {
        guard currentEffect == .wordAura else {
            if auraLayer.opacity > 0.005 {
                auraOpacity = max(0, auraOpacity - dt * 4.0)
                auraLayer.opacity = Float(auraOpacity)
            }
            return
        }

        auraPulse = max(0, auraPulse - dt * 2.8)

        guard let anchor, isPlaying else {
            auraOpacity = max(0, auraOpacity - dt * 2.4)
            auraLayer.opacity = Float(auraOpacity)
            return
        }

        let targetPos = CGPoint(x: anchor.wordRect.midX, y: anchor.wordRect.midY)
        let padW = max(92, anchor.lineHeight * 1.9)
        let padH = max(78, anchor.lineHeight * 1.85)
        let pulseBoost = 1.0 + auraPulse * 0.18
        let targetSize = CGSize(
            width: (anchor.wordRect.width + padW) * pulseBoost,
            height: (anchor.wordRect.height + padH) * pulseBoost
        )

        if !auraInitialized {
            auraPos = targetPos
            auraSize = targetSize
            auraInitialized = true
        } else {
            let follow = min(1.0, 1.0 - exp(-dt * 14.0))
            auraPos.x += (targetPos.x - auraPos.x) * follow
            auraPos.y += (targetPos.y - auraPos.y) * follow
            auraSize.width += (targetSize.width - auraSize.width) * follow
            auraSize.height += (targetSize.height - auraSize.height) * follow
        }

        let targetAlpha = min(0.95, (0.58 + auraPulse * 0.24) * currentIntensity)
        let alphaFollow = min(1.0, 1.0 - exp(-dt * 10.0))
        auraOpacity += (targetAlpha - auraOpacity) * alphaFollow

        auraLayer.bounds = CGRect(origin: .zero, size: auraSize)
        auraLayer.position = auraPos
        auraLayer.opacity = Float(auraOpacity)
    }

    private func refreshAuraAppearance() {
        auraLayer.contents = sprite(for: .auraGlow, colorIndex: 0)
        auraLayer.contentsScale = 2.0
    }

    // MARK: - Aurora Ribbon

    private func updateRibbon(dt: CGFloat, anchor: ActiveWordAnchor?, isPlaying: Bool, now: CFTimeInterval) {
        guard currentEffect == .auroraRibbon else {
            if ribbonFadeAlpha > 0.01 {
                ribbonFadeAlpha *= exp(-dt * 5.0)
                applyRibbonOpacity()
            } else if !ribbonSamples.isEmpty || ribbonCoreLayer.path != nil {
                ribbonSamples.removeAll()
                ribbonFadeAlpha = 0
                ribbonHasBounds = false
                clearRibbonPaths()
            }
            return
        }

        let maxAge: CFTimeInterval = Double(1.05 + 0.35 * currentIntensity)

        if let anchor, isPlaying {
            ribbonLastLineHeight = anchor.lineHeight

            // Never show or record the aurora ribbon while the active line is still sliding into place!
            if anchor.lineID != ribbonLineID {
                spawnFadingRibbonSnapshot(decayRate: 4.0)
                ribbonLineID = anchor.lineID
                ribbonSamples.removeAll()
                lastRibbonPoint = nil
                ribbonFadeAlpha = 0
                ribbonHasBounds = false
                clearRibbonPaths()
            }

            if anchor.isLineSettled {
                let pt = anchor.cursorPoint
                if let prev = lastRibbonPoint {
                    let dx = pt.x - prev.x
                    let dy = pt.y - prev.y
                    // Fade out previous visual row's ribbon and start fresh when wrapping to a new row
                    if abs(dy) > anchor.lineHeight * 0.55 || dx < -40 || hypot(dx, dy) > 180 {
                        spawnFadingRibbonSnapshot(decayRate: 3.6)
                        ribbonSamples.removeAll()
                        ribbonFadeAlpha = 0
                        ribbonHasBounds = false
                        clearRibbonPaths()
                        ribbonSamples.append(RibbonSample(x: pt.x, y: pt.y, timestamp: now))
                        lastRibbonPoint = pt
                    } else if hypot(dx, dy) > 2.0 {
                        let smoothedY = prev.y + (pt.y - prev.y) * 0.35
                        ribbonSamples.append(RibbonSample(x: pt.x, y: smoothedY, timestamp: now))
                        lastRibbonPoint = CGPoint(x: pt.x, y: smoothedY)
                    } else if let last = ribbonSamples.last, now - last.timestamp > 0.04 {
                        ribbonSamples.append(RibbonSample(x: pt.x, y: prev.y, timestamp: now))
                    }
                } else {
                    ribbonSamples.append(RibbonSample(x: pt.x, y: pt.y, timestamp: now))
                    lastRibbonPoint = pt
                }
            }
        }

        ribbonSamples.removeAll { now - $0.timestamp > maxAge }

        guard let anchor, isPlaying,
              ribbonSamples.count >= 2,
              let firstSample = ribbonSamples.first,
              let lastSample = ribbonSamples.last else {
            // Smoothly fade out the existing ribbon path instead of disappearing abruptly
            if ribbonFadeAlpha > 0.008 && ribbonCoreLayer.path != nil {
                ribbonFadeAlpha *= exp(-dt * 4.2)
                applyRibbonOpacity()
            } else {
                ribbonFadeAlpha = 0
                ribbonHasBounds = false
                clearRibbonPaths()
            }
            return
        }

        _ = anchor

        // Smoothly glide head, tail, and vertical spine so expiring samples never cause visual pops
        let targetSpineY = ribbonSamples.reduce(CGFloat(0)) { $0 + $1.y } / CGFloat(ribbonSamples.count)
        if !ribbonHasBounds {
            ribbonTailX = firstSample.x
            ribbonHeadX = lastSample.x
            ribbonSpineY = targetSpineY
            ribbonHasBounds = true
        } else {
            let headLerp = min(1.0, 1.0 - exp(-dt * 24.0))
            let tailLerp = min(1.0, 1.0 - exp(-dt * 9.0))
            ribbonHeadX += (lastSample.x - ribbonHeadX) * headLerp
            ribbonTailX += (firstSample.x - ribbonTailX) * tailLerp
            ribbonSpineY += (targetSpineY - ribbonSpineY) * tailLerp
        }

        // Compute horizontal trail length; fade gracefully both in and out
        let spanX = max(0, ribbonHeadX - ribbonTailX)
        if spanX < 8 {
            if ribbonFadeAlpha > 0.008 && ribbonCoreLayer.path != nil {
                ribbonFadeAlpha *= exp(-dt * 5.0)
                applyRibbonOpacity()
            } else {
                ribbonFadeAlpha = 0
                clearRibbonPaths()
            }
            return
        }

        let lengthFade = min(1.0, max(0.0, (spanX - 8.0) / 56.0))
        let newestAge = now - lastSample.timestamp
        let ageFade = CGFloat(max(0.0, min(1.0, 1.0 - newestAge / maxAge)))
        let targetFade = lengthFade * ageFade
        let fadeLerp = min(1.0, 1.0 - exp(-dt * (targetFade < ribbonFadeAlpha ? 5.0 : 10.0)))
        ribbonFadeAlpha += (targetFade - ribbonFadeAlpha) * fadeLerp

        guard ribbonFadeAlpha > 0.008 else {
            clearRibbonPaths()
            return
        }

        // Resample the trail into smooth evenly spaced steps along X so the sine squiggle is ultra-silky
        let sampleCount = max(24, min(64, Int(spanX / 6.0)))
        let t = CGFloat(now)
        let waveAmp = ribbonLastLineHeight * 0.34 * (0.78 + 0.26 * currentIntensity)
        let baseHalfWidth = max(6.0, ribbonLastLineHeight * 0.14) * (0.78 + 0.28 * currentIntensity)

        var mainCenterline: [CGPoint] = []
        var accentCenterline: [CGPoint] = []
        mainCenterline.reserveCapacity(sampleCount + 1)
        accentCenterline.reserveCapacity(sampleCount + 1)

        for i in 0...sampleCount {
            let u = CGFloat(i) / CGFloat(sampleCount) // 0 = fading tail, 1 = live singing tip
            let x = ribbonTailX + spanX * u

            // Smooth wave envelope: tapers cleanly to 0 at both ends so the tip stays locked to the word
            let waveEnv = pow(sin(u * .pi), 0.65)

            // Primary liquid-aurora squiggle (dual-harmonic traveling wave)
            let primaryWave =
                sin(x * 0.036 - t * 4.4) * waveAmp +
                sin(x * 0.017 + t * 2.2 + 1.1) * (waveAmp * 0.45)

            // Secondary interwoven gossamer filament (counter-phased harmonic)
            let secondaryWave =
                sin(x * 0.042 - t * 3.5 + 2.3) * (waveAmp * 0.92) +
                cos(x * 0.021 - t * 1.8) * (waveAmp * 0.38)

            mainCenterline.append(CGPoint(x: x, y: ribbonSpineY + primaryWave * waveEnv))
            accentCenterline.append(CGPoint(x: x, y: ribbonSpineY + secondaryWave * waveEnv))
        }

        ribbonHaloLayer.path = buildTaperedRibbonPath(centerline: mainCenterline, maxHalfWidth: baseHalfWidth * 2.75)
        ribbonOuterLayer.path = buildTaperedRibbonPath(centerline: mainCenterline, maxHalfWidth: baseHalfWidth * 1.55)
        ribbonMidLayer.path = buildTaperedRibbonPath(centerline: mainCenterline, maxHalfWidth: baseHalfWidth * 0.82)
        ribbonCoreLayer.path = buildTaperedRibbonPath(centerline: mainCenterline, maxHalfWidth: baseHalfWidth * 0.28)

        ribbonAccentOuterLayer.path = buildTaperedRibbonPath(centerline: accentCenterline, maxHalfWidth: baseHalfWidth * 1.05)
        ribbonAccentCoreLayer.path = buildTaperedRibbonPath(centerline: accentCenterline, maxHalfWidth: baseHalfWidth * 0.24)

        applyRibbonOpacity()
    }

    /// Builds a smooth, closed, variable-width ribbon polygon that feathers to sharp silky tips at both ends.
    private func buildTaperedRibbonPath(centerline: [CGPoint], maxHalfWidth: CGFloat) -> CGPath {
        let count = centerline.count
        let path = CGMutablePath()
        guard count >= 2 else { return path }

        var upper: [CGPoint] = []
        var lower: [CGPoint] = []
        upper.reserveCapacity(count)
        lower.reserveCapacity(count)

        for i in 0..<count {
            let u = CGFloat(i) / CGFloat(count - 1)
            let prev = centerline[max(0, i - 1)]
            let next = centerline[min(count - 1, i + 1)]
            let tx = next.x - prev.x
            let ty = next.y - prev.y
            let len = max(0.001, hypot(tx, ty))
            let nx = -ty / len
            let ny = tx / len

            // Smooth asymmetrical aurora taper: gossamer tail -> plush glowing waist -> sleek pointed tip
            let taper = pow(u, 0.90) * pow(max(0.0, 1.0 - u), 0.38) * 1.72
            let hw = maxHalfWidth * min(1.0, taper)

            let p = centerline[i]
            upper.append(CGPoint(x: p.x + nx * hw, y: p.y + ny * hw))
            lower.append(CGPoint(x: p.x - nx * hw, y: p.y - ny * hw))
        }

        path.move(to: upper[0])
        for i in 1..<(count - 1) {
            let mid = CGPoint(
                x: (upper[i].x + upper[i + 1].x) * 0.5,
                y: (upper[i].y + upper[i + 1].y) * 0.5
            )
            path.addQuadCurve(to: mid, control: upper[i])
        }
        path.addLine(to: upper[count - 1])

        // Trace lower edge smoothly back to the tail
        path.addLine(to: lower[count - 1])
        for i in stride(from: count - 2, through: 1, by: -1) {
            let mid = CGPoint(
                x: (lower[i].x + lower[i - 1].x) * 0.5,
                y: (lower[i].y + lower[i - 1].y) * 0.5
            )
            path.addQuadCurve(to: mid, control: lower[i])
        }
        path.addLine(to: lower[0])
        path.closeSubpath()
        return path
    }

    private func refreshRibbonColors() {
        let c0 = resolvedColors.first ?? RGBColor(r: 0.72, g: 0.88, b: 1.0)
        let c1 = resolvedColors.count > 1 ? resolvedColors[1] : c0
        let c2 = resolvedColors.count > 2 ? resolvedColors[2] : c1
        ribbonHaloLayer.fillColor = c0.cgColor
        ribbonOuterLayer.fillColor = c0.cgColor
        ribbonMidLayer.fillColor = c1.cgColor
        ribbonCoreLayer.fillColor = NSColor.white.cgColor
        ribbonAccentOuterLayer.fillColor = c2.cgColor
        ribbonAccentCoreLayer.fillColor = c2.nsColor.blended(withFraction: 0.65, of: .white)?.cgColor ?? NSColor.white.cgColor
    }

    // MARK: - Particle Spawning & Simulation

    private func spawnParticle(
        kind: EffectSpriteKind,
        isBackground: Bool,
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        vy: CGFloat,
        gravity: CGFloat,
        drag: CGFloat,
        lifetime: CGFloat,
        baseSize: CGFloat,
        startScale: CGFloat,
        peakScale: CGFloat,
        endScale: CGFloat,
        easeOutExpansion: Bool,
        rotation: CGFloat,
        angularVelocity: CGFloat,
        swayAmplitude: CGFloat,
        swayFrequency: CGFloat,
        tumbleFrequency: CGFloat,
        twinkleFrequency: CGFloat,
        peakOpacity: CGFloat,
        fadeInFraction: CGFloat
    ) {
        // Recycle oldest particle if at pool cap
        if activeParticles.count >= maxParticles {
            let oldest = activeParticles.removeFirst()
            recycleLayer(oldest.layer, isBackground: oldest.isBackground)
        }

        let colorIdx = Int.random(in: 0..<max(1, resolvedColors.count))
        guard let img = sprite(for: kind, colorIndex: colorIdx) else { return }

        let layer = borrowLayer(isBackground: isBackground)
        layer.contents = img
        layer.contentsScale = 2.0
        layer.bounds = CGRect(x: 0, y: 0, width: baseSize, height: baseSize)
        layer.position = CGPoint(x: x, y: y)
        layer.opacity = 0
        layer.transform = CATransform3DMakeScale(startScale, startScale, 1.0)

        let p = EffectParticle(
            layer: layer,
            isBackground: isBackground,
            x: x,
            y: y,
            vx: vx,
            vy: vy,
            gravity: gravity,
            drag: drag,
            age: 0,
            lifetime: max(0.2, lifetime),
            baseSize: baseSize,
            startScale: startScale,
            peakScale: peakScale,
            endScale: endScale,
            easeOutExpansion: easeOutExpansion,
            rotation: rotation,
            angularVelocity: angularVelocity,
            swayAmplitude: swayAmplitude,
            swayFrequency: swayFrequency,
            swayPhase: CGFloat.random(in: 0...(CGFloat.pi * 2)),
            tumbleFrequency: tumbleFrequency,
            tumblePhase: CGFloat.random(in: 0...(CGFloat.pi * 2)),
            twinkleFrequency: twinkleFrequency,
            twinklePhase: CGFloat.random(in: 0...(CGFloat.pi * 2)),
            peakOpacity: peakOpacity,
            fadeInFraction: fadeInFraction
        )
        activeParticles.append(p)
    }

    private func stepParticles(dt: CGFloat) {
        guard !activeParticles.isEmpty else { return }

        var idx = activeParticles.count - 1
        while idx >= 0 {
            var p = activeParticles[idx]
            p.age += dt

            if p.age >= p.lifetime {
                recycleLayer(p.layer, isBackground: p.isBackground)
                activeParticles.remove(at: idx)
                idx -= 1
                continue
            }

            let t = p.age / p.lifetime // 0...1

            // Damped velocity + gentle buoyancy/gravity
            if p.drag > 0 {
                let damp = exp(-p.drag * dt)
                p.vx *= damp
                p.vy *= damp
            }
            p.vy += p.gravity * dt
            p.x += p.vx * dt
            p.y += p.vy * dt
            p.rotation += p.angularVelocity * dt

            // Lateral organic sway
            let swayOffsetX = p.swayAmplitude > 0
                ? sin(p.age * p.swayFrequency + p.swayPhase) * p.swayAmplitude * min(1.0, t * 2.2)
                : 0

            // Scale curve
            let scale: CGFloat
            if p.easeOutExpansion {
                // Smooth cubic ease-out for sound ripples
                let eased = 1.0 - pow(1.0 - t, 3.0)
                scale = p.startScale + (p.endScale - p.startScale) * eased
            } else if t < p.fadeInFraction {
                let k = t / max(0.01, p.fadeInFraction)
                let eased = 1.0 - pow(1.0 - k, 2.0)
                scale = p.startScale + (p.peakScale - p.startScale) * eased
            } else {
                let k = (t - p.fadeInFraction) / max(0.01, 1.0 - p.fadeInFraction)
                scale = p.peakScale + (p.endScale - p.peakScale) * (k * k * 0.4 + k * 0.6)
            }

            // Opacity curve
            var alpha: CGFloat
            if t < p.fadeInFraction {
                alpha = p.peakOpacity * (t / max(0.01, p.fadeInFraction))
            } else {
                let k = (t - p.fadeInFraction) / max(0.01, 1.0 - p.fadeInFraction)
                alpha = p.peakOpacity * pow(max(0, 1.0 - k), 1.45)
            }

            // Twinkle modulation for stars & glints
            var finalScale = scale
            if p.twinkleFrequency > 0 {
                let wave = 0.5 + 0.5 * sin(p.age * p.twinkleFrequency + p.twinklePhase)
                alpha *= (0.68 + 0.32 * wave)
                finalScale *= (0.88 + 0.22 * wave)
            }

            // 3D-like tumble modulation for petals
            var scaleX = finalScale
            if p.tumbleFrequency > 0 {
                let tumble = cos(p.age * p.tumbleFrequency + p.tumblePhase)
                scaleX = finalScale * (0.35 + 0.65 * abs(tumble))
            }

            var transform = CATransform3DIdentity
            if p.rotation != 0 {
                transform = CATransform3DRotate(transform, p.rotation, 0, 0, 1)
            }
            transform = CATransform3DScale(transform, scaleX, finalScale, 1.0)

            p.layer.position = CGPoint(x: p.x + swayOffsetX, y: p.y)
            p.layer.opacity = Float(max(0, min(1, alpha)))
            p.layer.transform = transform

            activeParticles[idx] = p
            idx -= 1
        }
    }

    private func borrowLayer(isBackground: Bool) -> CALayer {
        if isBackground {
            if let reused = bgPool.popLast() {
                reused.isHidden = false
                return reused
            }
            let layer = CALayer()
            layer.masksToBounds = false
            backgroundLayer.addSublayer(layer)
            return layer
        } else {
            if let reused = fgPool.popLast() {
                reused.isHidden = false
                return reused
            }
            let layer = CALayer()
            layer.masksToBounds = false
            foregroundLayer.addSublayer(layer)
            return layer
        }
    }

    private func recycleLayer(_ layer: CALayer, isBackground: Bool) {
        layer.opacity = 0
        layer.isHidden = true
        if isBackground {
            bgPool.append(layer)
        } else {
            fgPool.append(layer)
        }
    }

    // MARK: - Color Harmonization & Procedural Retina Sprites

    private func rebuildColorsAndSprites() {
        resolvedColors = computeColors(for: currentPalette, mode: currentColorMode)
        spriteCache.removeAll()
        refreshAuraAppearance()
        refreshRibbonColors()
    }

    private func computeColors(for palette: ArtworkPalette, mode: VisualEffectColorMode) -> [RGBColor] {
        switch mode {
        case .album:
            // Lift dark album tones into luminous, jewel-like glowing highlights
            let c1 = liftToLuminous(palette.accent, boost: 0.72)
            let c2 = liftToLuminous(palette.mid, boost: 0.65)
            let c3 = liftToLuminous(palette.accent.mixed(with: palette.edge, amount: 0.4), boost: 0.82)
            let c4 = RGBColor(r: 0.98, g: 0.99, b: 1.0).mixed(with: c1, amount: 0.25)
            return [c1, c2, c3, c4]

        case .white:
            return [
                RGBColor(r: 1.00, g: 1.00, b: 1.00),
                RGBColor(r: 0.90, g: 0.95, b: 1.00),
                RGBColor(r: 0.98, g: 0.97, b: 0.94),
                RGBColor(r: 0.84, g: 0.90, b: 0.98)
            ]

        case .gold:
            return [
                RGBColor(r: 1.00, g: 0.91, b: 0.62),
                RGBColor(r: 1.00, g: 0.80, b: 0.40),
                RGBColor(r: 1.00, g: 0.96, b: 0.82),
                RGBColor(r: 1.00, g: 0.72, b: 0.34)
            ]

        case .prismatic:
            return [
                RGBColor(r: 0.62, g: 0.95, b: 1.00),
                RGBColor(r: 0.86, g: 0.70, b: 1.00),
                RGBColor(r: 1.00, g: 0.72, b: 0.88),
                RGBColor(r: 1.00, g: 0.92, b: 0.62)
            ]
        }
    }

    private func liftToLuminous(_ color: RGBColor, boost: CGFloat) -> RGBColor {
        let maxC = max(color.r, max(color.g, color.b))
        let normR = maxC > 0.01 ? color.r / maxC : 0.85
        let normG = maxC > 0.01 ? color.g / maxC : 0.90
        let normB = maxC > 0.01 ? color.b / maxC : 1.00
        // Blend vivid normalized hue with pure white so particles glow brightly over dark backdrops
        let whiteMix = max(0.18, min(0.58, 1.0 - boost + 0.25))
        return RGBColor(
            r: min(1.0, normR * (1.0 - whiteMix) + whiteMix),
            g: min(1.0, normG * (1.0 - whiteMix) + whiteMix),
            b: min(1.0, normB * (1.0 - whiteMix) + whiteMix)
        )
    }

    private func sprite(for kind: EffectSpriteKind, colorIndex: Int) -> CGImage? {
        let safeIdx = colorIndex % max(1, resolvedColors.count)
        let key = SpriteCacheKey(kind: kind, colorIndex: safeIdx)
        if let cached = spriteCache[key] {
            return cached
        }
        let color = resolvedColors.isEmpty ? RGBColor(r: 1, g: 1, b: 1) : resolvedColors[safeIdx]
        guard let img = renderSprite(kind: kind, color: color) else { return nil }
        spriteCache[key] = img
        return img
    }

    private func renderSprite(kind: EffectSpriteKind, color: RGBColor) -> CGImage? {
        let ptSize: CGFloat
        switch kind {
        case .auraGlow: ptSize = 140
        case .rippleRing: ptSize = 128
        default: ptSize = 64
        }

        let scale: CGFloat = 2.0
        let px = Int(ptSize * scale)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: px,
            height: px,
            bitsPerComponent: 8,
            bytesPerRow: px * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let center = CGPoint(x: ptSize * 0.5, y: ptSize * 0.5)
        let tintNS = color.nsColor

        switch kind {
        case .fourPointStar:
            // Soft radial glow behind the 4-point sparkle
            drawRadialGlow(in: ctx, center: center, radius: ptSize * 0.44, color: tintNS, peakAlpha: 0.46)

            // Concave 4-point sparkle star path
            let rOuter = ptSize * 0.40
            let path = CGMutablePath()
            path.move(to: CGPoint(x: center.x, y: center.y + rOuter))
            path.addQuadCurve(to: CGPoint(x: center.x + rOuter, y: center.y), control: center)
            path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - rOuter), control: center)
            path.addQuadCurve(to: CGPoint(x: center.x - rOuter, y: center.y), control: center)
            path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + rOuter), control: center)
            path.closeSubpath()

            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 6, color: tintNS.withAlphaComponent(0.85).cgColor)
            ctx.addPath(path)
            ctx.setFillColor(tintNS.blended(withFraction: 0.45, of: .white)?.cgColor ?? NSColor.white.cgColor)
            ctx.fillPath()
            ctx.restoreGState()

            // Crisp bright white star core
            let rInner = rOuter * 0.56
            let corePath = CGMutablePath()
            corePath.move(to: CGPoint(x: center.x, y: center.y + rInner))
            corePath.addQuadCurve(to: CGPoint(x: center.x + rInner, y: center.y), control: center)
            corePath.addQuadCurve(to: CGPoint(x: center.x, y: center.y - rInner), control: center)
            corePath.addQuadCurve(to: CGPoint(x: center.x - rInner, y: center.y), control: center)
            corePath.addQuadCurve(to: CGPoint(x: center.x, y: center.y + rInner), control: center)
            corePath.closeSubpath()
            ctx.addPath(corePath)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillPath()

        case .fivePointStar:
            drawRadialGlow(in: ctx, center: center, radius: ptSize * 0.42, color: tintNS, peakAlpha: 0.42)
            let rOuter = ptSize * 0.36
            let rInner = rOuter * 0.42
            let path = CGMutablePath()
            for i in 0..<10 {
                let angle = CGFloat(i) * (.pi / 5.0) + (.pi / 2.0)
                let radius = (i % 2 == 0) ? rOuter : rInner
                let pt = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()

            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 6, color: tintNS.withAlphaComponent(0.85).cgColor)
            ctx.addPath(path)
            ctx.setFillColor(tintNS.blended(withFraction: 0.52, of: .white)?.cgColor ?? NSColor.white.cgColor)
            ctx.fillPath()
            ctx.restoreGState()

            drawRadialGlow(in: ctx, center: center, radius: rInner * 0.95, color: .white, peakAlpha: 0.90)

        case .diamondGlint:
            drawRadialGlow(in: ctx, center: center, radius: ptSize * 0.36, color: tintNS, peakAlpha: 0.52)
            let rx = ptSize * 0.16
            let ry = ptSize * 0.34
            let path = CGMutablePath()
            path.move(to: CGPoint(x: center.x, y: center.y + ry))
            path.addLine(to: CGPoint(x: center.x + rx, y: center.y))
            path.addLine(to: CGPoint(x: center.x, y: center.y - ry))
            path.addLine(to: CGPoint(x: center.x - rx, y: center.y))
            path.closeSubpath()

            ctx.addPath(path)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillPath()

        case .bokehOrb:
            let colors = [
                NSColor.white.withAlphaComponent(0.92).cgColor,
                tintNS.withAlphaComponent(0.68).cgColor,
                tintNS.withAlphaComponent(0.24).cgColor,
                tintNS.withAlphaComponent(0.0).cgColor
            ] as CFArray
            let locations: [CGFloat] = [0.0, 0.28, 0.64, 1.0]
            if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
                ctx.drawRadialGradient(
                    grad,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: ptSize * 0.46,
                    options: [.drawsAfterEndLocation]
                )
            }

        case .petal:
            let path = CGMutablePath()
            let top = CGPoint(x: center.x, y: center.y + ptSize * 0.36)
            let bottom = CGPoint(x: center.x, y: center.y - ptSize * 0.36)
            path.move(to: bottom)
            path.addCurve(
                to: top,
                control1: CGPoint(x: center.x + ptSize * 0.28, y: center.y - ptSize * 0.12),
                control2: CGPoint(x: center.x + ptSize * 0.24, y: center.y + ptSize * 0.22)
            )
            path.addCurve(
                to: bottom,
                control1: CGPoint(x: center.x - ptSize * 0.24, y: center.y + ptSize * 0.22),
                control2: CGPoint(x: center.x - ptSize * 0.28, y: center.y - ptSize * 0.12)
            )
            path.closeSubpath()

            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 5, color: tintNS.withAlphaComponent(0.65).cgColor)
            ctx.addPath(path)
            ctx.clip()
            let gradColors = [
                NSColor.white.withAlphaComponent(0.92).cgColor,
                tintNS.withAlphaComponent(0.76).cgColor,
                tintNS.withAlphaComponent(0.32).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 0.55, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: top,
                    end: bottom,
                    options: []
                )
            }
            ctx.restoreGState()

        case .noteSingle, .noteDouble, .noteBeamed:
            let glyph: String
            switch kind {
            case .noteSingle: glyph = "♪"
            case .noteDouble: glyph = "♫"
            default: glyph = "♬"
            }
            drawRadialGlow(in: ctx, center: center, radius: ptSize * 0.40, color: tintNS, peakAlpha: 0.28)
            let font = NSFont.systemFont(ofSize: ptSize * 0.56, weight: .semibold)
            let textColor = tintNS.blended(withFraction: 0.62, of: .white) ?? .white
            let attr = NSAttributedString(
                string: glyph,
                attributes: [
                    .font: font,
                    .foregroundColor: textColor
                ]
            )
            let line = CTLineCreateWithAttributedString(attr)
            let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 7, color: tintNS.withAlphaComponent(0.85).cgColor)
            ctx.textPosition = CGPoint(
                x: center.x - bounds.midX,
                y: center.y - bounds.midY
            )
            CTLineDraw(line, ctx)
            ctx.restoreGState()

        case .rippleRing:
            let radius = ptSize * 0.40
            let circleRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

            // Soft outer halo stroke
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 10, color: tintNS.withAlphaComponent(0.82).cgColor)
            ctx.setStrokeColor(tintNS.withAlphaComponent(0.65).cgColor)
            ctx.setLineWidth(4.5)
            ctx.strokeEllipse(in: circleRect)
            ctx.restoreGState()

            // Crisp luminous rim
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.86).cgColor)
            ctx.setLineWidth(1.6)
            ctx.strokeEllipse(in: circleRect)

        case .auraGlow:
            let colors = [
                tintNS.blended(withFraction: 0.30, of: .white)?.withAlphaComponent(0.65).cgColor ?? tintNS.cgColor,
                tintNS.withAlphaComponent(0.42).cgColor,
                tintNS.withAlphaComponent(0.14).cgColor,
                tintNS.withAlphaComponent(0.0).cgColor
            ] as CFArray
            let locations: [CGFloat] = [0.0, 0.30, 0.64, 1.0]
            if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
                ctx.drawRadialGradient(
                    grad,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: ptSize * 0.49,
                    options: []
                )
            }
        }

        return ctx.makeImage()
    }

    private func drawRadialGlow(
        in ctx: CGContext,
        center: CGPoint,
        radius: CGFloat,
        color: NSColor,
        peakAlpha: CGFloat
    ) {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [
            color.withAlphaComponent(peakAlpha).cgColor,
            color.withAlphaComponent(peakAlpha * 0.32).cgColor,
            color.withAlphaComponent(0.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.45, 1.0]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: radius,
                options: []
            )
        }
    }
}
