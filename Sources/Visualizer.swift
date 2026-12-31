import SwiftUI
import AVFoundation
import Accelerate

final class SpectrumModel: ObservableObject {
    static let bandCount = 24
    @Published var bands: [Float] = [Float](repeating: 0, count: SpectrumModel.bandCount)

    func reset() {
        bands = [Float](repeating: 0, count: SpectrumModel.bandCount)
    }
}

/// Turns audio buffers into a handful of frequency bands (0...1) using an FFT.
final class SpectrumAnalyzer {
    private let n = 1024
    private let log2n: vDSP_Length = 10
    private let setup: FFTSetup
    private var window: [Float]
    private var smoothed: [Float]
    var onUpdate: (([Float]) -> Void)?
    var onLevels: ((Float, Float) -> Void)?

    init() {
        var w = [Float](repeating: 0, count: 1024)
        vDSP_hann_window(&w, vDSP_Length(1024), Int32(vDSP_HANN_NORM))
        window = w
        smoothed = [Float](repeating: 0, count: SpectrumModel.bandCount)
        setup = vDSP_create_fftsetup(10, FFTRadix(kFFTRadix2))!
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
    }

    func process(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0], Int(buffer.frameLength) >= n else { return }
        let half = n / 2

        // use the most recent samples in the buffer (keeps haptics closer to what you hear)
        let latest = channel + (Int(buffer.frameLength) - n)
        var windowed = [Float](repeating: 0, count: n)
        vDSP_vmul(latest, 1, window, 1, &windowed, 1, vDSP_Length(n))

        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var mags = [Float](repeating: 0, count: half)

        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                        vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &mags, 1, vDSP_Length(half))
            }
        }

        let count = SpectrumModel.bandCount
        var rawBands = [Float](repeating: 0, count: count)
        for b in 0..<count {
            let lo = Int(2.0 * pow(200.0, Double(b) / Double(count)))
            let hi = max(lo + 1, Int(2.0 * pow(200.0, Double(b + 1) / Double(count))))
            var peak: Float = 0
            var i = lo
            while i < min(hi, half) {
                peak = max(peak, mags[i])
                i += 1
            }
            let amp = sqrt(peak) / Float(n)
            let db = 20 * log10(amp + 1e-9)
            var v = (db + 70) / 55
            v += 0.18 * Float(b) / Float(count)          // lift the quieter high end a little
            v = min(max(v, 0), 1)
            rawBands[b] = v
            if v > smoothed[b] {
                smoothed[b] = v
            } else {
                smoothed[b] = smoothed[b] * 0.82 + v * 0.18
            }
        }
        let bass = rawBands[0..<4].max() ?? 0
        let full = rawBands.reduce(0, +) / Float(count)
        onLevels?(bass, full)
        onUpdate?(smoothed)
    }
}

struct SpectrumView: View {
    @ObservedObject var model: SpectrumModel
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<model.bands.count, id: \.self) { i in
                    Capsule()
                        .fill(LinearGradient(colors: [theme.color, theme.color.opacity(0.35)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(height: max(5, CGFloat(model.bands[i]) * geo.size.height))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
            .animation(.easeOut(duration: 0.09), value: model.bands)
        }
    }
}
