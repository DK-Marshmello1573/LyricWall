import Accelerate
import CoreAudio
import Foundation

/// Captures live system audio playback via macOS 14.2+ CoreAudio Process Tap
/// and computes a smooth 18-band logarithmic FFT spectrum with Accelerate (vDSP).
/// Falls back cleanly to `hasLiveAudio == false` if audio capture is unavailable or silent.
final class AudioSpectrumMonitor: @unchecked Sendable {
    static let shared = AudioSpectrumMonitor()

    static let bandCount = 18
    private static let fftSize = 512
    private static let log2n = vDSP_Length(9) // 2^9 = 512

    private let lock = NSLock()
    private var isRunning = false
    private var lastNonSilentTime: CFAbsoluteTime = 0
    private var smoothedBands: [Float] = Array(repeating: 0, count: bandCount)
    private var runningPeak: Float = 0.08

    // Audio ring buffer & FFT scratch buffers (used exclusively inside CoreAudio IOProc)
    private var sampleRing: [Float] = Array(repeating: 0, count: fftSize)
    private var ringWriteIndex = 0
    private var window: [Float]
    private var windowedSamples: [Float]
    private var realPart: [Float]
    private var imagPart: [Float]
    private var magnitudes: [Float]
    private var fftSetup: FFTSetup?

    // CoreAudio handles
    private var tapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateDeviceID: AudioObjectID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?

    private init() {
        self.window = Array(repeating: 0, count: Self.fftSize)
        vDSP_hann_window(&self.window, vDSP_Length(Self.fftSize), Int32(vDSP_HANN_NORM))
        self.windowedSamples = Array(repeating: 0, count: Self.fftSize)
        self.realPart = Array(repeating: 0, count: Self.fftSize / 2)
        self.imagPart = Array(repeating: 0, count: Self.fftSize / 2)
        self.magnitudes = Array(repeating: 0, count: Self.fftSize / 2)
        self.fftSetup = vDSP_create_fftsetup(Self.log2n, FFTRadix(kFFTRadix2))
    }

    deinit {
        stop()
        if let setup = fftSetup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    func start() {
        guard #available(macOS 14.2, *) else { return }
        lock.lock()
        if isRunning {
            lock.unlock()
            return
        }
        isRunning = true
        lock.unlock()

        startProcessTap()
    }

    func stop() {
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        let devID = aggregateDeviceID
        let procID = ioProcID
        let tID = tapID
        aggregateDeviceID = kAudioObjectUnknown
        ioProcID = nil
        tapID = kAudioObjectUnknown
        smoothedBands = Array(repeating: 0, count: Self.bandCount)
        lock.unlock()

        guard wasRunning else { return }

        if devID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(devID, procID)
                AudioDeviceDestroyIOProcID(devID, procID)
            }
            AudioHardwareDestroyAggregateDevice(devID)
        }
        if tID != kAudioObjectUnknown {
            if #available(macOS 14.2, *) {
                AudioHardwareDestroyProcessTap(tID)
            }
        }
    }

    /// Thread-safe snapshot for the 24 fps SwiftUI TimelineView.
    func snapshot() -> (bands: [Float], hasLiveAudio: Bool) {
        lock.lock()
        let bands = smoothedBands
        let fresh = (CFAbsoluteTimeGetCurrent() - lastNonSilentTime) < 1.25
        lock.unlock()
        return (bands, fresh)
    }

    // MARK: - CoreAudio Process Tap Setup (macOS 14.2+)

    @available(macOS 14.2, *)
    private func startProcessTap() {
        let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        tapDesc.name = "LyricWall Live Pulse Tap"
        tapDesc.isPrivate = true
        tapDesc.muteBehavior = .unmuted

        var createdTapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &createdTapID)
        guard tapStatus == noErr, createdTapID != kAudioObjectUnknown else {
            markStopped()
            return
        }

        // Read the tap's UID so we can attach it to a private aggregate device
        var tapUIDRef: Unmanaged<CFString>?
        var uidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var uidAddress = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let uidStatus = withUnsafeMutablePointer(to: &tapUIDRef) { ptr in
            AudioObjectGetPropertyData(createdTapID, &uidAddress, 0, nil, &uidSize, ptr)
        }
        guard uidStatus == noErr, let tapUID = tapUIDRef?.takeRetainedValue() as String? else {
            AudioHardwareDestroyProcessTap(createdTapID)
            markStopped()
            return
        }

        let aggregateUID = "com.lyricwall.audio-tap.\(UUID().uuidString)"
        let tapEntry: [String: Any] = [
            kAudioSubTapUIDKey as String: tapUID,
            kAudioSubTapDriftCompensationKey as String: true
        ]
        let aggregateDesc: [String: Any] = [
            kAudioAggregateDeviceNameKey as String: "LyricWall Audio Tap",
            kAudioAggregateDeviceUIDKey as String: aggregateUID,
            kAudioAggregateDeviceIsPrivateKey as String: true,
            kAudioAggregateDeviceIsStackedKey as String: false,
            kAudioAggregateDeviceTapAutoStartKey as String: true,
            kAudioAggregateDeviceTapListKey as String: [tapEntry]
        ]

        var createdAggID: AudioObjectID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggregateDesc as CFDictionary, &createdAggID)
        guard aggStatus == noErr, createdAggID != kAudioObjectUnknown else {
            AudioHardwareDestroyProcessTap(createdTapID)
            markStopped()
            return
        }

        var createdProcID: AudioDeviceIOProcID?
        let ioStatus = AudioDeviceCreateIOProcIDWithBlock(&createdProcID, createdAggID, nil) { [weak self] _, inInputData, _, _, _ in
            self?.processAudioBufferList(inInputData)
        }
        guard ioStatus == noErr, let procID = createdProcID else {
            AudioHardwareDestroyAggregateDevice(createdAggID)
            AudioHardwareDestroyProcessTap(createdTapID)
            markStopped()
            return
        }

        let startStatus = AudioDeviceStart(createdAggID, procID)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(createdAggID, procID)
            AudioHardwareDestroyAggregateDevice(createdAggID)
            AudioHardwareDestroyProcessTap(createdTapID)
            markStopped()
            return
        }

        lock.lock()
        if !isRunning {
            // Stopped while starting up — tear down cleanly
            lock.unlock()
            AudioDeviceStop(createdAggID, procID)
            AudioDeviceDestroyIOProcID(createdAggID, procID)
            AudioHardwareDestroyAggregateDevice(createdAggID)
            AudioHardwareDestroyProcessTap(createdTapID)
            return
        }
        tapID = createdTapID
        aggregateDeviceID = createdAggID
        ioProcID = procID
        lock.unlock()
    }

    private func markStopped() {
        lock.lock()
        isRunning = false
        lock.unlock()
    }

    // MARK: - Real-Time FFT Processing (Audio Thread)

    private func processAudioBufferList(_ inputListPtr: UnsafePointer<AudioBufferList>) {
        let bufferList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inputListPtr))
        guard !bufferList.isEmpty else { return }

        var frameEnergy: Float = 0
        var ingestedFrames = 0

        for buf in bufferList {
            guard let mData = buf.mData, buf.mDataByteSize >= 4 else { continue }
            let channelCount = max(1, Int(buf.mNumberChannels))
            let totalFloats = Int(buf.mDataByteSize) / MemoryLayout<Float>.size
            let frames = totalFloats / channelCount
            let floatPtr = mData.assumingMemoryBound(to: Float.self)

            if channelCount == 1 {
                for i in 0..<frames {
                    let s = floatPtr[i]
                    sampleRing[ringWriteIndex] = s
                    ringWriteIndex = (ringWriteIndex + 1) & (Self.fftSize - 1)
                    frameEnergy += s * s
                }
            } else {
                // Mix stereo/multi-channel interleaved frames to mono
                let invCh = 1.0 / Float(channelCount)
                for i in 0..<frames {
                    var mono: Float = 0
                    let base = i * channelCount
                    for c in 0..<channelCount {
                        mono += floatPtr[base + c]
                    }
                    mono *= invCh
                    sampleRing[ringWriteIndex] = mono
                    ringWriteIndex = (ringWriteIndex + 1) & (Self.fftSize - 1)
                    frameEnergy += mono * mono
                }
            }
            ingestedFrames += frames
            break // First non-empty buffer carries the stereo tap stream
        }

        guard ingestedFrames > 0, let setup = fftSetup else { return }
        let rms = sqrt(frameEnergy / Float(max(1, ingestedFrames)))

        // Apply Hann window to chronological ring buffer
        let n = Self.fftSize
        let startIdx = ringWriteIndex
        for i in 0..<n {
            windowedSamples[i] = sampleRing[(startIdx + i) & (n - 1)] * window[i]
        }

        // Pack into split complex and run forward real FFT
        let halfN = n / 2
        realPart.withUnsafeMutableBufferPointer { realBuf in
            imagPart.withUnsafeMutableBufferPointer { imagBuf in
                var split = DSPSplitComplex(realp: realBuf.baseAddress!, imagp: imagBuf.baseAddress!)
                windowedSamples.withUnsafeBufferPointer { sampleBuf in
                    sampleBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { complexPtr in
                        vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, Self.log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        // Map 256 linear FFT bins (~48kHz / 512 = 93.75 Hz/bin) into 18 logarithmic perceptual bands!
        // Covers ~90 Hz (punchy bass) up to ~15 kHz (crisp vocals & hi-hats)
        let binRanges: [(Int, Int)] = [
            (1, 1), (2, 2), (3, 3), (4, 5), (6, 7), (8, 10),
            (11, 14), (15, 19), (20, 25), (26, 33), (34, 43), (44, 56),
            (57, 72), (73, 92), (93, 118), (119, 150), (151, 192), (193, 248)
        ]

        var rawBands = [Float](repeating: 0, count: Self.bandCount)
        var maxBand: Float = 0
        for (idx, range) in binRanges.enumerated() {
            var sum: Float = 0
            let count = max(1, range.1 - range.0 + 1)
            for b in range.0...min(halfN - 1, range.1) {
                sum += sqrt(max(0, magnitudes[b]))
            }
            // Gentle perceptual tilt so mids & highs stay lively alongside strong 808 sub-bass
            let tilt: Float = 0.78 + Float(idx) * 0.085
            let val = (sum / Float(count)) * tilt * 0.045
            rawBands[idx] = val
            if val > maxBand { maxBand = val }
        }

        // Adaptive peak tracking so both quiet songs and loud tracks fill the meter cleanly
        runningPeak = max(0.06, max(maxBand, runningPeak * 0.985))
        let now = CFAbsoluteTimeGetCurrent()

        lock.lock()
        if rms > 0.0006 {
            lastNonSilentTime = now
        }
        for i in 0..<Self.bandCount {
            let norm = min(1.0, pow(max(0, rawBands[i] / runningPeak), 0.72))
            let prev = smoothedBands[i]
            // Fast snappy attack on beats, fluid musical decay
            let alpha: Float = norm > prev ? 0.62 : 0.22
            smoothedBands[i] = prev + (norm - prev) * alpha
        }
        lock.unlock()
    }
}
