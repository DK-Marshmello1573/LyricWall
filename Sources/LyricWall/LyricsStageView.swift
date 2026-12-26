import AppKit
import CoreGraphics
import CoreImage
import CoreText
import QuartzCore

// MARK: - Visual Line Layout

private struct VisualLineSegment {
    let ctLine: CTLine
    let stringRange: CFRange // UTF-16 range in the full line text
    let width: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    let leading: CGFloat
    let yOffsetFromTop: CGFloat // baseline offset from top of line block
    let lineHeight: CGFloat
}

private struct RenderedWordSpan {
    let utf16Start: Int
    let utf16Length: Int
    let startTime: TimeInterval
    let endTime: TimeInterval
}

private final class LyricLineNode {
    let line: LyricLine
    let containerLayer: CALayer
    let baseTextLayer: CALayer       // dimmed translucent white (all visual lines)
    let activeContainerLayer: CALayer // holds bright white visual-line wipe layers
    var brightSublayers: [(textLayer: CALayer, maskLayer: CAGradientLayer, segment: VisualLineSegment)] = []

    var visualSegments: [VisualLineSegment] = []
    var totalHeight: CGFloat = 0
    var wordSpans: [RenderedWordSpan] = []
    var fallbackWordRanges: [NSRange] = []

    var currentY: CGFloat = 0
    var currentOpacity: CGFloat = 0
    var currentBlur: CGFloat = -1
    var currentScale: CGFloat = 1.0
    var lastWipeState: CGFloat = -1 // -1 uninitialized, >=0 continuous progress
    var isActiveMode: Bool = false

    init(line: LyricLine) {
        self.line = line
        self.containerLayer = CALayer()
        self.containerLayer.anchorPoint = CGPoint(x: 0.0, y: 0.5)
        self.containerLayer.masksToBounds = false

        self.baseTextLayer = CALayer()
        self.baseTextLayer.masksToBounds = false

        self.activeContainerLayer = CALayer()
        self.activeContainerLayer.masksToBounds = false
        self.activeContainerLayer.opacity = 0

        self.containerLayer.addSublayer(self.baseTextLayer)
        self.containerLayer.addSublayer(self.activeContainerLayer)
    }

    func buildLayout(width: CGFloat, font: NSFont, scale: CGFloat, lineHeightMultiplier: CGFloat) {
        brightSublayers.forEach { $0.textLayer.removeFromSuperlayer() }
        brightSublayers.removeAll()

        let attrString = NSAttributedString(
            string: line.text,
            attributes: [
                .font: font,
                .foregroundColor: NSColor.white
            ]
        )

        let typesetter = CTTypesetterCreateWithAttributedString(attrString)
        let totalLength = attrString.length
        var startIndex = 0
        var segments: [VisualLineSegment] = []
        var yCursor: CGFloat = 0
        let maxLineWidth = max(120, width)

        while startIndex < totalLength {
            var count = CTTypesetterSuggestLineBreak(typesetter, startIndex, Double(maxLineWidth))
            if count <= 0 { count = totalLength - startIndex }

            // Avoid trailing whitespace inflating line width
            let ctLine = CTTypesetterCreateLine(typesetter, CFRange(location: startIndex, length: count))
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let lineWidth = CGFloat(CTLineGetTypographicBounds(ctLine, &ascent, &descent, &leading))
            let rowHeight = max((ascent + descent) * lineHeightMultiplier, font.pointSize * 1.12)

            let segment = VisualLineSegment(
                ctLine: ctLine,
                stringRange: CFRange(location: startIndex, length: count),
                width: lineWidth,
                ascent: ascent,
                descent: descent,
                leading: leading,
                yOffsetFromTop: yCursor + ascent + (rowHeight - (ascent + descent)) * 0.45,
                lineHeight: rowHeight
            )
            segments.append(segment)
            yCursor += rowHeight
            startIndex += count
        }

        self.visualSegments = segments
        self.totalHeight = max(yCursor, font.pointSize * 1.2)
        self.wordSpans = LyricLineNode.computeWordSpans(for: line)
        self.fallbackWordRanges = LyricLineNode.computeFallbackWordRanges(for: line.text)

        let padX: CGFloat = 10
        let padY: CGFloat = 8
        let boundsRect = CGRect(x: -padX, y: -padY, width: maxLineWidth + padX * 2, height: totalHeight + padY * 2)

        containerLayer.bounds = CGRect(x: 0, y: 0, width: maxLineWidth, height: totalHeight)
        baseTextLayer.frame = boundsRect
        activeContainerLayer.frame = CGRect(x: 0, y: 0, width: maxLineWidth, height: totalHeight)

        // Render dimmed base text image ( crisp Retina resolution )
        let baseImg = LyricLineNode.renderSegments(
            segments: segments,
            canvasWidth: maxLineWidth + padX * 2,
            canvasHeight: totalHeight + padY * 2,
            padX: padX,
            padY: padY,
            scale: scale,
            alpha: 1.0,
            subtleShadow: true
        )
        baseTextLayer.contents = baseImg
        baseTextLayer.contentsScale = scale

        // Render per-visual-line bright wipe layers with feathered horizontal gradient mask.
        // Note: CoreAnimation does NOT inherit `isGeometryFlipped` into sublayers, so
        // `activeContainerLayer` uses standard bottom-left origin coordinates.
        for seg in segments {
            let segPadX: CGFloat = 16
            let segPadY: CGFloat = 6
            let segHeight = seg.lineHeight + segPadY * 2
            let segTop = seg.yOffsetFromTop - seg.ascent - (seg.lineHeight - (seg.ascent + seg.descent)) * 0.45
            let bottomY = totalHeight - (segTop + seg.lineHeight)

            let segImg = LyricLineNode.renderSingleSegment(
                segment: seg,
                canvasWidth: seg.width + segPadX * 2,
                canvasHeight: segHeight,
                padX: segPadX,
                padY: segPadY,
                scale: scale
            )

            let textLayer = CALayer()
            textLayer.contents = segImg
            textLayer.contentsScale = scale
            textLayer.frame = CGRect(
                x: -segPadX,
                y: bottomY - segPadY,
                width: seg.width + segPadX * 2,
                height: segHeight
            )

            let maskLayer = CAGradientLayer()
            maskLayer.frame = textLayer.bounds
            maskLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
            maskLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
            maskLayer.colors = [
                NSColor.white.cgColor,
                NSColor.white.cgColor,
                NSColor.clear.cgColor,
                NSColor.clear.cgColor
            ]
            maskLayer.locations = [0.0, 0.0, 0.0, 1.0]
            textLayer.mask = maskLayer

            activeContainerLayer.addSublayer(textLayer)
            brightSublayers.append((textLayer, maskLayer, seg))
        }

        lastWipeState = -1
    }

    func applyBlur(radius: CGFloat) {
        let clamped = max(0, radius)
        let quantized = (clamped * 4.0).rounded() / 4.0
        if abs(quantized - currentBlur) < 0.05 { return }
        currentBlur = quantized

        if quantized <= 0.08 {
            containerLayer.filters = nil
        } else if let filter = CIFilter(name: "CIGaussianBlur") {
            filter.setDefaults()
            filter.setValue(quantized, forKey: kCIInputRadiusKey)
            containerLayer.filters = [filter]
        }
    }

    func updateKaraokeWipe(at time: TimeInterval, useWordSyncInterpolation: Bool) {
        guard !visualSegments.isEmpty else { return }

        // Compute target UTF-16 character index (fractional!) based on word timing or interpolated line duration
        let fractionalCharIndex = computeFractionalCharIndex(
            at: time,
            useWordSyncInterpolation: useWordSyncInterpolation
        )

        if abs(fractionalCharIndex - lastWipeState) < 0.015 {
            return
        }
        lastWipeState = fractionalCharIndex

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for entry in brightSublayers {
            let seg = entry.segment
            let segStart = Double(seg.stringRange.location)
            let segEnd = Double(seg.stringRange.location + seg.stringRange.length)
            let width = max(1, entry.maskLayer.bounds.width)
            let padX: CGFloat = 16

            let xPos: CGFloat
            let featherPx: CGFloat = 34.0

            if fractionalCharIndex <= segStart {
                xPos = -featherPx
            } else if fractionalCharIndex >= segEnd {
                xPos = width + featherPx
            } else {
                let lowIdx = Int(floor(fractionalCharIndex))
                let highIdx = min(seg.stringRange.location + seg.stringRange.length, lowIdx + 1)
                let frac = CGFloat(fractionalCharIndex - Double(lowIdx))

                let xLow = CGFloat(CTLineGetOffsetForStringIndex(seg.ctLine, lowIdx, nil))
                let xHigh = CGFloat(CTLineGetOffsetForStringIndex(seg.ctLine, highIdx, nil))
                let interpolatedX = xLow + (xHigh - xLow) * frac
                xPos = padX + interpolatedX
            }

            let leadStart = max(0, min(1, Double((xPos - featherPx * 0.55) / width)))
            let leadEnd = max(leadStart, min(1, Double((xPos + featherPx * 0.45) / width)))

            if fractionalCharIndex <= segStart {
                entry.maskLayer.locations = [0.0, 0.0, 0.0, 1.0]
                entry.maskLayer.colors = [
                    NSColor.clear.cgColor,
                    NSColor.clear.cgColor,
                    NSColor.clear.cgColor,
                    NSColor.clear.cgColor
                ]
            } else if fractionalCharIndex >= segEnd {
                entry.maskLayer.locations = [0.0, 1.0, 1.0, 1.0]
                entry.maskLayer.colors = [
                    NSColor.white.cgColor,
                    NSColor.white.cgColor,
                    NSColor.white.cgColor,
                    NSColor.white.cgColor
                ]
            } else {
                entry.maskLayer.colors = [
                    NSColor.white.cgColor,
                    NSColor.white.cgColor,
                    NSColor.clear.cgColor,
                    NSColor.clear.cgColor
                ]
                entry.maskLayer.locations = [
                    0.0,
                    NSNumber(value: leadStart),
                    NSNumber(value: leadEnd),
                    1.0
                ]
            }
        }

        CATransaction.commit()
    }

    private func computeFractionalCharIndex(at time: TimeInterval, useWordSyncInterpolation: Bool) -> Double {
        let totalUTF16 = Double((line.text as NSString).length)
        if time <= line.startTime { return 0 }

        if line.hasExactWordTiming && !wordSpans.isEmpty {
            // Exact LRCLIB word-synced timestamps!
            if let last = wordSpans.last, time >= last.endTime {
                return totalUTF16
            }
            for span in wordSpans {
                if time < span.startTime {
                    return Double(span.utf16Start)
                }
                if time >= span.startTime && time <= span.endTime {
                    let dur = max(0.03, span.endTime - span.startTime)
                    let progress = max(0, min(1, (time - span.startTime) / dur))
                    // Slight ease for natural singing feel
                    let eased = progress * progress * (3.0 - 2.0 * progress) * 0.25 + progress * 0.75
                    return Double(span.utf16Start) + Double(span.utf16Length) * eased
                }
            }
            return totalUTF16
        }

        // Line-synced LRC fallback: smooth singing sweep across the active line
        guard useWordSyncInterpolation else {
            return totalUTF16
        }

        let lineDuration = max(0.8, line.endTime - line.startTime)
        // Sing window usually finishes slightly before the next line begins on long holds
        let activeSingDuration = min(lineDuration * 0.90, max(1.1, Double(line.text.count) * 0.145))
        let elapsed = time - line.startTime
        let t = max(0, min(1, elapsed / max(0.5, activeSingDuration)))
        return totalUTF16 * t
    }

    func activeWordAnchor(
        at time: TimeInterval,
        in targetLayer: CALayer,
        useWordSyncInterpolation: Bool,
        isLineSettled: Bool
    ) -> ActiveWordAnchor? {
        guard !brightSublayers.isEmpty else { return nil }
        let totalUTF16 = (line.text as NSString).length
        guard totalUTF16 > 0 else { return nil }
        guard time >= line.startTime - 0.04 else { return nil }

        // Always compute a continuous character cursor for effects even if wipe sweep is disabled
        let fractionalCharIndex = computeFractionalCharIndex(
            at: time,
            useWordSyncInterpolation: true
        )

        var wordIndex = 0
        var wordRange = NSRange(location: 0, length: totalUTF16)
        var wordProgress: CGFloat = 0
        var isActivelySinging = true

        if line.hasExactWordTiming && !wordSpans.isEmpty {
            if let last = wordSpans.last, time > last.endTime + 0.16 {
                isActivelySinging = false
            }
            var matched = false
            for (idx, span) in wordSpans.enumerated() {
                if time < span.startTime {
                    if idx > 0 {
                        let prev = wordSpans[idx - 1]
                        wordIndex = idx - 1
                        wordRange = NSRange(location: prev.utf16Start, length: prev.utf16Length)
                        wordProgress = 1.0
                        if time - prev.endTime > 0.22 {
                            isActivelySinging = false
                        }
                    } else {
                        wordIndex = 0
                        wordRange = NSRange(location: span.utf16Start, length: span.utf16Length)
                        wordProgress = 0.0
                        if span.startTime - time > 0.15 {
                            isActivelySinging = false
                        }
                    }
                    matched = true
                    break
                }
                if time >= span.startTime && time <= span.endTime {
                    wordIndex = idx
                    wordRange = NSRange(location: span.utf16Start, length: span.utf16Length)
                    let dur = max(0.03, span.endTime - span.startTime)
                    wordProgress = CGFloat(max(0, min(1, (time - span.startTime) / dur)))
                    matched = true
                    break
                }
            }
            if !matched, let last = wordSpans.last {
                wordIndex = wordSpans.count - 1
                wordRange = NSRange(location: last.utf16Start, length: last.utf16Length)
                wordProgress = 1.0
            }
        } else {
            let lineDuration = max(0.8, line.endTime - line.startTime)
            let activeSingDuration = min(lineDuration * 0.90, max(1.1, Double(line.text.count) * 0.145))
            let elapsed = time - line.startTime
            if elapsed > activeSingDuration + 0.18 {
                isActivelySinging = false
            }

            if !fallbackWordRanges.isEmpty {
                let charPos = max(0, min(totalUTF16 - 1, Int(floor(fractionalCharIndex))))
                var chosenIdx = fallbackWordRanges.count - 1
                for (idx, range) in fallbackWordRanges.enumerated() {
                    if charPos < range.location + range.length {
                        chosenIdx = idx
                        break
                    }
                }
                wordIndex = chosenIdx
                wordRange = fallbackWordRanges[chosenIdx]
                let len = Double(max(1, wordRange.length))
                wordProgress = CGFloat(max(0, min(1, (fractionalCharIndex - Double(wordRange.location)) / len)))
            } else {
                wordProgress = CGFloat(max(0, min(1, fractionalCharIndex / Double(max(1, totalUTF16)))))
            }
        }

        // Locate the rendered brightSublayer entry containing the active singing cursor / word
        let cursorChar = max(0.0, min(Double(totalUTF16), fractionalCharIndex))
        var activeEntry = brightSublayers[0]
        for entry in brightSublayers {
            let sStart = Double(entry.segment.stringRange.location)
            let sEnd = Double(entry.segment.stringRange.location + entry.segment.stringRange.length)
            if cursorChar >= sStart && cursorChar <= sEnd {
                activeEntry = entry
                break
            }
            if cursorChar > sEnd {
                activeEntry = entry
            }
        }

        let activeSeg = activeEntry.segment
        let textLayer = activeEntry.textLayer
        let segPadX: CGFloat = 16
        let segPadY: CGFloat = 6
        let segHeight = textLayer.bounds.height

        let segStart = activeSeg.stringRange.location
        let segEnd = activeSeg.stringRange.location + activeSeg.stringRange.length
        let clampedWordStart = max(segStart, min(segEnd, wordRange.location))
        let clampedWordEnd = max(clampedWordStart, min(segEnd, wordRange.location + wordRange.length))

        let xWordStart = segPadX + CGFloat(CTLineGetOffsetForStringIndex(activeSeg.ctLine, clampedWordStart, nil))
        let xWordEnd = segPadX + CGFloat(CTLineGetOffsetForStringIndex(activeSeg.ctLine, clampedWordEnd, nil))

        let clampedCursor = max(Double(segStart), min(Double(segEnd), cursorChar))
        let lowIdx = Int(floor(clampedCursor))
        let highIdx = min(segEnd, lowIdx + 1)
        let frac = CGFloat(clampedCursor - Double(lowIdx))
        let xLow = CGFloat(CTLineGetOffsetForStringIndex(activeSeg.ctLine, lowIdx, nil))
        let xHigh = CGFloat(CTLineGetOffsetForStringIndex(activeSeg.ctLine, highIdx, nil))
        let cursorXLocal = segPadX + (xLow + (xHigh - xLow) * frac)

        // Exact glyph geometry inside textLayer (bottom-left CoreText coords, matching renderSingleSegment)
        let baselineY = segHeight - segPadY - activeSeg.ascent - (activeSeg.lineHeight - (activeSeg.ascent + activeSeg.descent)) * 0.45
        let glyphBottomLocal = baselineY - activeSeg.descent
        let glyphHeightLocal = activeSeg.ascent + activeSeg.descent
        let glyphCenterLocal = baselineY + activeSeg.ascent * 0.36

        let wordRectLocal = CGRect(
            x: xWordStart,
            y: glyphBottomLocal,
            width: max(14, xWordEnd - xWordStart),
            height: max(18, glyphHeightLocal)
        )
        let cursorLocal = CGPoint(x: cursorXLocal, y: glyphCenterLocal)

        // Convert directly through CoreAnimation's live layer hierarchy to guarantee subpixel lock
        let wordRect = targetLayer.convert(wordRectLocal, from: textLayer).standardized
        let cursorPoint = targetLayer.convert(cursorLocal, from: textLayer)

        return ActiveWordAnchor(
            lineID: line.id,
            wordIndex: wordIndex,
            wordRect: wordRect,
            cursorPoint: cursorPoint,
            wordProgress: wordProgress,
            lineHeight: activeSeg.lineHeight * currentScale,
            isActivelySinging: isActivelySinging,
            isLineSettled: isLineSettled
        )
    }

    private static func computeFallbackWordRanges(for text: String) -> [NSRange] {
        let nsText = text as NSString
        let len = nsText.length
        guard len > 0 else { return [] }
        let whitespace = CharacterSet.whitespacesAndNewlines
        var ranges: [NSRange] = []
        var i = 0
        while i < len {
            while i < len, let scalar = UnicodeScalar(nsText.character(at: i)), whitespace.contains(scalar) {
                i += 1
            }
            let start = i
            while i < len, let scalar = UnicodeScalar(nsText.character(at: i)), !whitespace.contains(scalar) {
                i += 1
            }
            if i > start {
                ranges.append(NSRange(location: start, length: i - start))
            }
        }
        return ranges
    }

    private static func computeWordSpans(for line: LyricLine) -> [RenderedWordSpan] {
        guard !line.words.isEmpty else { return [] }
        let nsText = line.text as NSString
        let fullLen = nsText.length
        var spans: [RenderedWordSpan] = []
        var cursor = 0

        for word in line.words {
            let trimmed = word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let searchRange = NSRange(location: cursor, length: max(0, fullLen - cursor))
            let found = nsText.range(of: trimmed, options: [.caseInsensitive], range: searchRange)
            if found.location != NSNotFound {
                let start = found.location
                let end = min(fullLen, found.location + found.length)
                spans.append(RenderedWordSpan(
                    utf16Start: start,
                    utf16Length: max(1, end - start),
                    startTime: word.startTime,
                    endTime: max(word.startTime + 0.04, word.endTime)
                ))
                cursor = end
            } else {
                // Approximate fallback position if text slightly diverges
                let wordLen = max(1, (word.text as NSString).length)
                let start = min(cursor, fullLen)
                let end = min(fullLen, start + wordLen)
                spans.append(RenderedWordSpan(
                    utf16Start: start,
                    utf16Length: max(1, end - start),
                    startTime: word.startTime,
                    endTime: max(word.startTime + 0.04, word.endTime)
                ))
                cursor = end
            }
        }
        return spans
    }

    private static func renderSegments(
        segments: [VisualLineSegment],
        canvasWidth: CGFloat,
        canvasHeight: CGFloat,
        padX: CGFloat,
        padY: CGFloat,
        scale: CGFloat,
        alpha: CGFloat,
        subtleShadow: Bool
    ) -> CGImage? {
        let pxW = max(1, Int(ceil(canvasWidth * scale)))
        let pxH = max(1, Int(ceil(canvasHeight * scale)))
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setShouldSmoothFonts(true)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setAlpha(alpha)

        if subtleShadow {
            ctx.setShadow(
                offset: CGSize(width: 0, height: -1),
                blur: 6,
                color: NSColor.black.withAlphaComponent(0.22).cgColor
            )
        }

        // CoreText draws in bottom-left coordinates
        for seg in segments {
            let baselineY = canvasHeight - padY - seg.yOffsetFromTop
            ctx.textPosition = CGPoint(x: padX, y: baselineY)
            CTLineDraw(seg.ctLine, ctx)
        }

        return ctx.makeImage()
    }

    private static func renderSingleSegment(
        segment: VisualLineSegment,
        canvasWidth: CGFloat,
        canvasHeight: CGFloat,
        padX: CGFloat,
        padY: CGFloat,
        scale: CGFloat
    ) -> CGImage? {
        let pxW = max(1, Int(ceil(canvasWidth * scale)))
        let pxH = max(1, Int(ceil(canvasHeight * scale)))
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setShouldSmoothFonts(true)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        // Very subtle glow around active sung letters (matches concept crispness + luminance)
        ctx.setShadow(
            offset: .zero,
            blur: 10,
            color: NSColor.white.withAlphaComponent(0.28).cgColor
        )

        let baselineY = canvasHeight - padY - segment.ascent - (segment.lineHeight - (segment.ascent + segment.descent)) * 0.45
        ctx.textPosition = CGPoint(x: padX, y: baselineY)
        CTLineDraw(segment.ctLine, ctx)

        return ctx.makeImage()
    }
}

// MARK: - Lyrics Stage NSView

final class LyricsStageNSView: NSView {
    override var isFlipped: Bool { true }

    private let stageLayer = CALayer()
    private let edgeFadeMask = CAGradientLayer()
    private let effectsEngine = LyricEffectsEngine()
    private let statusLabel = NSTextField(labelWithString: "")

    private var nodes: [LyricLineNode] = []
    private var currentDocKey: String = ""
    private var currentSyncMode: LyricsSyncMode = .notFound
    private var currentFontScale: Double = 1.0
    private var currentBlurIntensity: Double = 1.0
    private var currentOffset: Double = 0.0
    private var useWordSyncInterpolation: Bool = true
    private var currentLines: [LyricLine] = []
    private var lastSongTime: TimeInterval = -1

    // Playback clock reference
    private var isPlaying: Bool = false
    private var anchorPosition: TimeInterval = 0
    private var anchorTime: CFTimeInterval = CACurrentMediaTime()
    private var trackDuration: TimeInterval = 0

    // Scroll smoothing
    private var scrollCenterY: CGFloat = 0
    private var targetScrollCenterY: CGFloat = 0
    private var currentActiveIndex: Int = 0
    private var lastFrameTime: CFTimeInterval = CACurrentMediaTime()
    private var lastLayoutSize: CGSize = .zero

    private var displayLink: CADisplayLink?
    private var fallbackTimer: Timer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        clipsToBounds = false
        layer?.masksToBounds = false
        layer?.backgroundColor = NSColor.clear.cgColor

        layer?.addSublayer(effectsEngine.backgroundLayer)

        stageLayer.masksToBounds = false
        stageLayer.isGeometryFlipped = true
        layer?.addSublayer(stageLayer)

        layer?.addSublayer(effectsEngine.foregroundLayer)

        // Smooth top/bottom fade mask so lines vanish naturally
        edgeFadeMask.startPoint = CGPoint(x: 0.5, y: 0.0)
        edgeFadeMask.endPoint = CGPoint(x: 0.5, y: 1.0)
        edgeFadeMask.colors = [
            NSColor.clear.cgColor,
            NSColor.white.withAlphaComponent(0.30).cgColor,
            NSColor.white.cgColor,
            NSColor.white.cgColor,
            NSColor.white.withAlphaComponent(0.28).cgColor,
            NSColor.clear.cgColor
        ]
        edgeFadeMask.locations = [0.0, 0.09, 0.22, 0.78, 0.91, 1.0]
        stageLayer.mask = edgeFadeMask

        statusLabel.font = NSFont.systemFont(ofSize: 32, weight: .semibold)
        statusLabel.textColor = NSColor.white.withAlphaComponent(0.45)
        statusLabel.alignment = .left
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 2
        statusLabel.isHidden = true
        addSubview(statusLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopDisplayLink()
    }

    func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            rebuildLayoutIfNeeded(force: true)
            startDisplayLink()
        } else {
            stopDisplayLink()
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stageLayer.frame = bounds
        edgeFadeMask.frame = bounds
        CATransaction.commit()
        effectsEngine.updateBounds(bounds)

        let insetX: CGFloat = 0
        statusLabel.frame = CGRect(
            x: insetX,
            y: bounds.height * 0.44,
            width: max(200, bounds.width * 0.85),
            height: 90
        )

        if abs(bounds.width - lastLayoutSize.width) > 4 || abs(bounds.height - lastLayoutSize.height) > 4 {
            lastLayoutSize = bounds.size
            rebuildLayoutIfNeeded(force: true)
        }
    }

    // MARK: - Public Updates

    func update(
        document: LyricsDocument,
        isPlaying: Bool,
        anchorPosition: TimeInterval,
        anchorTime: CFTimeInterval,
        trackDuration: TimeInterval,
        fontScale: Double,
        blurIntensity: Double,
        lyricsOffset: Double,
        useWordSyncInterpolation: Bool,
        palette: ArtworkPalette,
        visualEffect: LyricVisualEffect,
        visualEffectColorMode: VisualEffectColorMode,
        visualEffectIntensity: Double
    ) {
        self.isPlaying = isPlaying
        self.anchorPosition = anchorPosition
        self.anchorTime = anchorTime
        self.trackDuration = trackDuration
        self.currentOffset = lyricsOffset
        self.useWordSyncInterpolation = useWordSyncInterpolation

        effectsEngine.configure(
            effect: visualEffect,
            colorMode: visualEffectColorMode,
            intensity: visualEffectIntensity,
            palette: palette
        )

        let blurChanged = abs(self.currentBlurIntensity - blurIntensity) > 0.02
        self.currentBlurIntensity = blurIntensity

        let fontChanged = abs(self.currentFontScale - fontScale) > 0.01
        self.currentFontScale = fontScale

        let docChanged = document.trackKey != currentDocKey ||
                         document.syncMode != currentSyncMode ||
                         document.lines.count != currentLines.count

        if docChanged {
            currentDocKey = document.trackKey
            currentSyncMode = document.syncMode
            currentLines = document.lines
            lastSongTime = -1
            effectsEngine.handleTrackOrSeekReset()
            rebuildNodes()
        } else if fontChanged {
            rebuildLayoutIfNeeded(force: true)
        }

        if blurChanged {
            for node in nodes {
                node.currentBlur = -1
            }
        }

        updateStatusLabel()
        stepFrame(forceSnap: docChanged)
    }

    private func updateStatusLabel() {
        switch currentSyncMode {
        case .instrumental:
            statusLabel.stringValue = "Instrumental"
            statusLabel.isHidden = false
        case .loading:
            statusLabel.stringValue = "Loading lyrics…"
            statusLabel.isHidden = false
        case .notFound:
            statusLabel.stringValue = currentLines.isEmpty ? "No synced lyrics found" : ""
            statusLabel.isHidden = !currentLines.isEmpty
        default:
            statusLabel.isHidden = true
        }
        statusLabel.font = NSFont.systemFont(ofSize: max(22, computeFontSize() * 0.78), weight: .semibold)
    }

    private func computeFontSize() -> CGFloat {
        // Match the bold, prominent scale in the concept image across any screen size
        let baseFromWidth = bounds.width * 0.056
        let baseFromHeight = bounds.height * 0.044
        let raw = min(max(min(baseFromWidth, baseFromHeight), 26), 62)
        return raw * CGFloat(currentFontScale)
    }

    private func computeLineGap(fontSize: CGFloat) -> CGFloat {
        return fontSize * 0.86
    }

    private func rebuildNodes() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for node in nodes {
            node.containerLayer.removeFromSuperlayer()
        }
        nodes.removeAll()

        for line in currentLines {
            let node = LyricLineNode(line: line)
            node.containerLayer.opacity = 0
            stageLayer.addSublayer(node.containerLayer)
            nodes.append(node)
        }
        CATransaction.commit()

        rebuildLayoutIfNeeded(force: true)
    }

    private func rebuildLayoutIfNeeded(force: Bool) {
        guard bounds.width > 40, bounds.height > 40 else { return }
        guard !nodes.isEmpty else { return }

        let backingScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let fontSize = computeFontSize()
        let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        let textWidth = bounds.width * 0.88

        for node in nodes {
            if force || node.visualSegments.isEmpty {
                node.buildLayout(
                    width: textWidth,
                    font: font,
                    scale: backingScale,
                    lineHeightMultiplier: 1.16
                )
                node.currentBlur = -1
            }
        }

        stepFrame(forceSnap: true)
    }

    // MARK: - Animation Loop

    private func startDisplayLink() {
        if displayLink != nil || fallbackTimer != nil { return }

        if #available(macOS 14.0, *) {
            let link = self.displayLink(target: self, selector: #selector(handleDisplayLink))
            link.add(to: .main, forMode: .common)
            self.displayLink = link
        } else {
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                self?.stepFrame(forceSnap: false)
            }
            RunLoop.main.add(timer, forMode: .common)
            self.fallbackTimer = timer
        }
    }

    @objc private func handleDisplayLink() {
        stepFrame(forceSnap: false)
    }

    private func currentPlaybackTime() -> TimeInterval {
        let elapsed = isPlaying ? max(0, CACurrentMediaTime() - anchorTime) : 0
        var t = anchorPosition + elapsed + currentOffset
        if trackDuration > 0 {
            t = min(t, trackDuration + 1.0)
        }
        return max(0, t)
    }

    private func findActiveIndex(for time: TimeInterval) -> Int {
        guard !nodes.isEmpty else { return 0 }
        // Advance slightly ahead (~0.06s) so scrolling feels tightly locked to the downbeat
        let queryTime = time + 0.06
        var idx = 0
        for i in 0..<nodes.count {
            if nodes[i].line.startTime <= queryTime {
                idx = i
            } else {
                break
            }
        }
        return idx
    }

    private func stepFrame(forceSnap: Bool) {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0.001, now - lastFrameTime))
        lastFrameTime = now

        guard !nodes.isEmpty, bounds.height > 20 else {
            effectsEngine.step(dt: CGFloat(dt), anchor: nil, isPlaying: false)
            return
        }

        let songTime = currentPlaybackTime()
        if lastSongTime >= 0 && abs(songTime - lastSongTime) > 1.2 {
            effectsEngine.handleTrackOrSeekReset()
        }
        lastSongTime = songTime
        let newActiveIndex = findActiveIndex(for: songTime)
        currentActiveIndex = newActiveIndex

        let fontSize = computeFontSize()
        let lineGap = computeLineGap(fontSize: fontSize)

        // Stack vertical positions
        var yCenters: [CGFloat] = Array(repeating: 0, count: nodes.count)
        var yCursor: CGFloat = 0
        for i in 0..<nodes.count {
            let h = nodes[i].totalHeight
            yCenters[i] = yCursor + h * 0.5
            yCursor += h + lineGap
        }

        targetScrollCenterY = yCenters[currentActiveIndex]
        let anchorScreenY = bounds.height * 0.465
        let previousScrollCenterY = scrollCenterY

        if forceSnap {
            scrollCenterY = targetScrollCenterY
        } else {
            // Smooth exponential settle (calm, Apple Music-like scroll)
            let smoothFactor = 1.0 - exp(-dt * 8.2)
            scrollCenterY += (targetScrollCenterY - scrollCenterY) * CGFloat(smoothFactor)
        }
        // stageLayer is flipped relative to LyricsStageNSView's backing layer, so increasing
        // scrollCenterY visually scrolls lines DOWN in backgroundLayer's top-down space (+Y).
        let scrollDeltaY: CGFloat = forceSnap ? 0 : (scrollCenterY - previousScrollCenterY)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let visibleRadius = 7
        var activeAnchor: ActiveWordAnchor? = nil
        for i in 0..<nodes.count {
            let node = nodes[i]
            let dist = i - currentActiveIndex
            let absDist = abs(dist)

            let screenY = anchorScreenY + (yCenters[i] - scrollCenterY)
            let onScreen = absDist <= visibleRadius && screenY > -240 && screenY < bounds.height + 240

            guard onScreen else {
                if node.containerLayer.opacity > 0.005 {
                    node.containerLayer.opacity = 0
                }
                continue
            }

            let isActive = (dist == 0)
            let targetOpacity: CGFloat
            let targetBlur: CGFloat
            let targetScale: CGFloat

            switch absDist {
            case 0:
                // Active line: dimmed base stays ~0.42 while bright karaoke wipe layer shines at 1.0!
                targetOpacity = 1.0
                targetBlur = 0.0
                targetScale = 1.0
            case 1:
                targetOpacity = 0.43
                targetBlur = 1.25 * CGFloat(currentBlurIntensity)
                targetScale = 0.992
            case 2:
                targetOpacity = 0.34
                targetBlur = 2.6 * CGFloat(currentBlurIntensity)
                targetScale = 0.985
            case 3:
                targetOpacity = 0.25
                targetBlur = 4.2 * CGFloat(currentBlurIntensity)
                targetScale = 0.978
            case 4:
                targetOpacity = 0.16
                targetBlur = 5.6 * CGFloat(currentBlurIntensity)
                targetScale = 0.970
            default:
                targetOpacity = max(0.0, 0.12 - CGFloat(absDist - 5) * 0.04)
                targetBlur = 6.8 * CGFloat(currentBlurIntensity)
                targetScale = 0.964
            }

            let baseTargetAlpha: Float = isActive ? 0.42 : 1.0
            let brightTargetAlpha: Float = isActive ? 1.0 : 0.0

            if forceSnap {
                node.currentOpacity = targetOpacity
                node.currentScale = targetScale
                node.baseTextLayer.opacity = baseTargetAlpha
                node.activeContainerLayer.opacity = brightTargetAlpha
            } else {
                let lerp = CGFloat(1.0 - exp(-dt * 9.5))
                node.currentOpacity += (targetOpacity - node.currentOpacity) * lerp
                node.currentScale += (targetScale - node.currentScale) * lerp
                node.baseTextLayer.opacity += (baseTargetAlpha - node.baseTextLayer.opacity) * Float(lerp)
                node.activeContainerLayer.opacity += (brightTargetAlpha - node.activeContainerLayer.opacity) * Float(lerp)
            }

            node.containerLayer.position = CGPoint(x: 0, y: screenY)
            node.containerLayer.opacity = Float(node.currentOpacity)
            node.containerLayer.transform = CATransform3DMakeScale(node.currentScale, node.currentScale, 1.0)
            node.applyBlur(radius: targetBlur)

            if isActive {
                node.updateKaraokeWipe(at: songTime, useWordSyncInterpolation: useWordSyncInterpolation)
                let lineSettled = abs(targetScrollCenterY - scrollCenterY) < 8.0
                activeAnchor = node.activeWordAnchor(
                    at: songTime,
                    in: effectsEngine.foregroundLayer,
                    useWordSyncInterpolation: useWordSyncInterpolation,
                    isLineSettled: lineSettled
                )
            } else if dist < 0 && node.lastWipeState != -2 {
                // Past lines stay cleanly dimmed without glowing active overlay
                node.lastWipeState = -2
            }
        }

        CATransaction.commit()

        effectsEngine.step(dt: CGFloat(dt), anchor: activeAnchor, isPlaying: isPlaying, scrollDeltaY: scrollDeltaY)
    }
}
