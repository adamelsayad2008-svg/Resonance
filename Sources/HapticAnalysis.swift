import Foundation
import AVFoundation

/// One planned vibration, at a fixed time in the song.
struct HapticEvent {
    enum Kind: UInt8 {
        case bassHit        // kick drum / bass punch
        case trebleHit      // snare / hi-hat style tick
        case bassTexture    // soft low rumble under sustained bass
        case midTexture     // light texture following the body of the music
    }

    let t: Double
    let duration: Double    // 0 for a single tap
    let intensity: Float
    let sharpness: Float
    let kind: Kind
}

/// Reads a whole song once and plans when the Taptic Engine should fire (like Apple's Music Haptics).
enum HapticAnalyzer {
    static func analyze(url: URL) -> [HapticEvent]? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let sr = format.sampleRate
        guard sr > 0, file.length > 0 else { return nil }

        let hop = 512
        let chunk: AVAudioFrameCount = 16384
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return nil }
        let channels = Int(format.channelCount)
        guard channels > 0 else { return nil }

        // simple filters: bass (~140 Hz, 2 poles) and a split at ~2 kHz for the highs
        let aLow = Float(1 - exp(-2 * Double.pi * 140 / sr))
        let aMid = Float(1 - exp(-2 * Double.pi * 2000 / sr))
        var lp1: Float = 0
        var lp2: Float = 0
        var lpm: Float = 0

        var bass: [Float] = []
        var full: [Float] = []
        var high: [Float] = []
        var accB: Float = 0
        var accF: Float = 0
        var accH: Float = 0
        var count = 0

        while file.framePosition < file.length {
            do {
                try file.read(into: buffer, frameCount: chunk)
            } catch {
                break
            }
            let n = Int(buffer.frameLength)
            if n == 0 { break }
            guard let data = buffer.floatChannelData else { break }
            for i in 0..<n {
                var x: Float = 0
                for c in 0..<channels { x += data[c][i] }
                x /= Float(channels)
                lp1 += aLow * (x - lp1)
                lp2 += aLow * (lp1 - lp2)
                lpm += aMid * (x - lpm)
                let h = x - lpm
                accB += lp2 * lp2
                accF += x * x
                accH += h * h
                count += 1
                if count == hop {
                    let inv = 1 / Float(hop)
                    bass.append((accB * inv).squareRoot())
                    full.append((accF * inv).squareRoot())
                    high.append((accH * inv).squareRoot())
                    accB = 0
                    accF = 0
                    accH = 0
                    count = 0
                }
            }
        }

        guard bass.count > 8 else { return nil }
        let fps = sr / Double(hop)

        let bassN = normalize(bass)
        let fullN = normalize(full)
        let highN = normalize(high)
        let window = max(Int(fps * 0.6), 4)

        var events: [HapticEvent] = []

        // kick / bass punches
        for (i, v) in peaks(bassN, window: window, ratio: 1.3, floor: 0.08, minGap: Int(fps * 0.09)) {
            let strength = min(v, 1.0)
            events.append(HapticEvent(t: Double(i) / fps, duration: 0,
                                      intensity: 0.45 + 0.55 * strength,
                                      sharpness: strength > 0.8 ? 0.5 : 0.3,
                                      kind: .bassHit))
        }

        // snare / hi-hat ticks
        for (i, v) in peaks(highN, window: window, ratio: 1.6, floor: 0.12, minGap: Int(fps * 0.08)) {
            let strength = min(v, 1.0)
            events.append(HapticEvent(t: Double(i) / fps, duration: 0,
                                      intensity: 0.3 + 0.4 * strength,
                                      sharpness: 0.9,
                                      kind: .trebleHit))
        }

        // soft textures, one short slice every ~80 ms
        let step = max(Int(fps * 0.08), 1)
        let bassSmooth = smooth(bassN, radius: 3)
        let fullSmooth = smooth(fullN, radius: 3)
        var i = 0
        while i < bassSmooth.count {
            let t = Double(i) / fps
            let b = bassSmooth[i]
            if b > 0.2 {
                events.append(HapticEvent(t: t, duration: Double(step) / fps,
                                          intensity: 0.12 + 0.33 * min(b, 1),
                                          sharpness: 0.1, kind: .bassTexture))
            }
            let f = fullSmooth[i]
            if f > 0.25 {
                events.append(HapticEvent(t: t, duration: Double(step) / fps,
                                          intensity: 0.08 + 0.22 * min(f, 1),
                                          sharpness: 0.45, kind: .midTexture))
            }
            i += step
        }

        events.sort { $0.t < $1.t }
        return events
    }

    // MARK: helpers

    private static func normalize(_ a: [Float]) -> [Float] {
        guard !a.isEmpty else { return a }
        let sorted = a.sorted()
        let index = min(sorted.count - 1, Int(Float(sorted.count - 1) * 0.97))
        let p = max(sorted[index], 1e-6)
        return a.map { min($0 / p, 1.3) }
    }

    private static func smooth(_ a: [Float], radius: Int) -> [Float] {
        guard !a.isEmpty else { return a }
        var out = [Float](repeating: 0, count: a.count)
        for i in 0..<a.count {
            let lo = max(0, i - radius)
            let hi = min(a.count - 1, i + radius)
            var sum: Float = 0
            for j in lo...hi { sum += a[j] }
            out[i] = sum / Float(hi - lo + 1)
        }
        return out
    }

    /// Local peaks that stand out from the recent average.
    private static func peaks(_ env: [Float], window: Int, ratio: Float, floor: Float, minGap: Int) -> [(Int, Float)] {
        guard env.count >= 3 else { return [] }
        var prefix = [Float](repeating: 0, count: env.count + 1)
        for i in 0..<env.count { prefix[i + 1] = prefix[i] + env[i] }

        var result: [(Int, Float)] = []
        var last = -1_000_000
        for i in 1..<(env.count - 1) {
            let lo = max(0, i - window)
            let mean = (prefix[i] - prefix[lo]) / Float(max(i - lo, 1))
            let v = env[i]
            if v > mean * ratio + floor, v >= env[i - 1], v > env[i + 1], i - last >= minGap {
                result.append((i, v))
                last = i
            }
        }
        return result
    }
}
