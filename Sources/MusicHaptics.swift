import Foundation
import AVFoundation
import CoreHaptics

enum HapticMode: Int, CaseIterable, Identifiable {
    case bassOnly = 0      // kick drum taps + soft bass rumble
    case fullMusic = 1     // everything: kicks, snares, textures
    case beatsOnly = 2     // only crisp taps on the beat

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .beatsOnly: return "Beats"
        case .bassOnly: return "Bass"
        case .fullMusic: return "Full"
        }
    }

    /// Order shown in the picker.
    static var ordered: [HapticMode] { [.beatsOnly, .bassOnly, .fullMusic] }
}

/// Plays a pre-planned pattern of taps in sync with the song (the same idea as Apple's Music Haptics):
/// the song is analysed once, then short slices of that plan are scheduled just ahead of playback.
final class MusicHaptics {
    static var supported: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    private let queue = DispatchQueue(label: "resonance.haptics")
    private var engine: CHHapticEngine?
    private var running = false
    private var wanted = false

    private var strength: Float = 0.7
    private var mode: HapticMode = .beatsOnly
    private var offset: Double = 0

    private var trackID: UUID?
    private var events: [HapticEvent] = []
    private var cache: [UUID: [HapticEvent]] = [:]
    private var cacheOrder: [UUID] = []

    private var scheduledUntil: Double = -1
    private var lastPosition: Double = -1
    private var live: [CHHapticPatternPlayer] = []
    private var lastStartAttempt = Date.distantPast

    // MARK: public API (safe to call from any thread)

    func configure(strength: Float, mode: HapticMode, offset: Double) {
        queue.async { [weak self] in
            self?.strength = strength
            self?.mode = mode
            self?.offset = offset
        }
    }

    func setRunning(_ on: Bool) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.wanted = on
            if on {
                self.startLocked()
            } else {
                self.stopLocked()
            }
        }
    }

    /// Tells the haptics which song is playing (analyses it the first time).
    func setTrack(id: UUID, url: URL) {
        queue.async { [weak self] in
            guard let self = self else { return }
            if self.trackID == id { return }
            self.trackID = id
            self.stopPlayersLocked()
            self.scheduledUntil = -1
            self.events = self.cache[id] ?? []
            if self.cache[id] != nil { return }

            DispatchQueue.global(qos: .utility).async { [weak self] in
                let planned = HapticAnalyzer.analyze(url: url) ?? []
                self?.queue.async {
                    guard let self = self else { return }
                    self.cache[id] = planned
                    self.cacheOrder.append(id)
                    if self.cacheOrder.count > 6 {
                        let old = self.cacheOrder.removeFirst()
                        self.cache[old] = nil
                    }
                    if self.trackID == id {
                        self.events = planned
                        self.scheduledUntil = -1
                    }
                }
            }
        }
    }

    /// Called ~20 times a second with the current playback position (seconds) and speed.
    func sync(position: Double, rate: Float) {
        queue.async { [weak self] in
            self?.syncLocked(position: position, rate: Double(max(rate, 0.1)))
        }
    }

    // MARK: private (always on `queue`)

    private func startLocked() {
        guard Self.supported else { return }
        lastStartAttempt = Date()
        scheduledUntil = -1
        do {
            if engine == nil {
                let e = try CHHapticEngine()
                e.isAutoShutdownEnabled = false
                e.stoppedHandler = { [weak self] _ in
                    self?.queue.async {
                        self?.running = false
                        self?.live.removeAll()
                    }
                }
                e.resetHandler = { [weak self] in
                    self?.queue.async {
                        self?.running = false
                        self?.live.removeAll()
                        if self?.wanted == true { self?.startLocked() }
                    }
                }
                engine = e
            }
            try engine?.start()
            running = true
        } catch {
            running = false
        }
    }

    private func stopLocked() {
        stopPlayersLocked()
        engine?.stop(completionHandler: nil)
        running = false
        scheduledUntil = -1
    }

    private func stopPlayersLocked() {
        for p in live {
            try? p.stop(atTime: CHHapticTimeImmediate)
        }
        live.removeAll()
    }

    private func syncLocked(position: Double, rate: Double) {
        guard wanted, !events.isEmpty else { return }
        if !running {
            if Date().timeIntervalSince(lastStartAttempt) > 1 { startLocked() }
            if !running { return }
        }

        let jumped = scheduledUntil < 0
            || scheduledUntil < position - 0.5
            || position < lastPosition - 0.25
            || position > lastPosition + 1.0
        lastPosition = position
        if jumped {
            stopPlayersLocked()
            scheduledUntil = position
        }

        var guardCount = 0
        while scheduledUntil < position + 1.2 && guardCount < 6 {
            let a = scheduledUntil
            let b = a + 0.6
            schedule(from: a, to: b, position: position, rate: rate)
            scheduledUntil = b
            guardCount += 1
        }
    }

    private func lowerBound(_ time: Double) -> Int {
        var lo = 0
        var hi = events.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if events[mid].t < time { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    private func include(_ kind: HapticEvent.Kind) -> Bool {
        switch mode {
        case .beatsOnly: return kind == .bassHit || kind == .trebleHit
        case .bassOnly: return kind == .bassHit || kind == .bassTexture
        case .fullMusic: return true
        }
    }

    private func schedule(from a: Double, to b: Double, position: Double, rate: Double) {
        guard let engine = engine else { return }
        let scale = min(max(strength * 1.25, 0.1), 1.5)

        var out: [CHHapticEvent] = []
        var i = lowerBound(a)
        while i < events.count, events[i].t < b {
            let e = events[i]
            i += 1
            guard include(e.kind) else { continue }
            let intensity = min(max(e.intensity * scale, 0), 1)
            if intensity < 0.04 { continue }
            let params = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: e.sharpness)
            ]
            let relative = (e.t - a) / rate
            if e.duration > 0 {
                out.append(CHHapticEvent(eventType: .hapticContinuous, parameters: params,
                                         relativeTime: relative, duration: e.duration / rate))
            } else {
                out.append(CHHapticEvent(eventType: .hapticTransient, parameters: params,
                                         relativeTime: relative))
            }
        }
        guard !out.isEmpty else { return }

        let latency = AVAudioSession.sharedInstance().outputLatency
        let now = engine.currentTime
        let when = max(now, now + (a - position) / rate + latency + offset)

        do {
            let pattern = try CHHapticPattern(events: out, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: when)
            live.append(player)
            if live.count > 12 { live.removeFirst(live.count - 12) }
        } catch {
            // ignore a failed slice; the next one will try again
        }
    }
}
