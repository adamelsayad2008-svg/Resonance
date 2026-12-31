import Foundation
import CoreHaptics

enum HapticMode: Int, CaseIterable, Identifiable {
    case bassOnly = 0
    case fullMusic = 1

    var id: Int { rawValue }
    var label: String { self == .bassOnly ? "Bass only" : "Full music" }
}

/// Makes the Taptic Engine pulse with the music: a soft continuous rumble that follows the
/// loudness, plus a sharper tap on every bass hit.
final class MusicHaptics {
    static var supported: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    private let queue = DispatchQueue(label: "resonance.haptics")
    private var engine: CHHapticEngine?
    private var player: CHHapticAdvancedPatternPlayer?
    private var running = false
    private var wanted = false
    private var strength: Float = 0.7
    private var mode: HapticMode = .bassOnly
    private var lastBass: Float = 0
    private var lastBeat = Date.distantPast
    private var lastStartAttempt = Date.distantPast

    func configure(strength: Float, mode: HapticMode) {
        queue.async { [weak self] in
            self?.strength = strength
            self?.mode = mode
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

    /// Called many times a second with the current bass level and overall level (both 0...1).
    func update(bass: Float, full: Float) {
        queue.async { [weak self] in
            guard let self = self, self.wanted else { return }
            if !self.running {
                if Date().timeIntervalSince(self.lastStartAttempt) > 1 {
                    self.startLocked()
                }
                if !self.running { return }
            }

            let base: Float = self.mode == .bassOnly ? bass : (0.55 * bass + 0.45 * full)
            let gated = max(base - 0.08, 0) / 0.92
            let level = powf(gated, 1.4) * self.strength
            self.sendIntensity(level)

            let rise = bass - self.lastBass
            self.lastBass = bass
            let now = Date()
            if rise > 0.16, bass > 0.35, now.timeIntervalSince(self.lastBeat) > 0.12 {
                self.lastBeat = now
                self.fireBeat(intensity: min(1, (0.5 + bass * 0.7) * self.strength + 0.1))
            }
        }
    }

    // MARK: private (always on `queue`)

    private func startLocked() {
        guard Self.supported else { return }
        lastStartAttempt = Date()
        do {
            if engine == nil {
                let e = try CHHapticEngine()
                e.isAutoShutdownEnabled = false
                e.stoppedHandler = { [weak self] _ in
                    self?.queue.async {
                        self?.running = false
                        self?.player = nil
                    }
                }
                e.resetHandler = { [weak self] in
                    self?.queue.async {
                        self?.running = false
                        self?.player = nil
                        if self?.wanted == true { self?.startLocked() }
                    }
                }
                engine = e
            }
            try engine?.start()

            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25)
                ],
                relativeTime: 0,
                duration: 30
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let p = try engine?.makeAdvancedPlayer(with: pattern)
            p?.loopEnabled = true
            try p?.start(atTime: CHHapticTimeImmediate)
            player = p
            running = true
            sendIntensity(0)
        } catch {
            running = false
        }
    }

    private func stopLocked() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
        engine?.stop(completionHandler: nil)
        running = false
        lastBass = 0
    }

    private func sendIntensity(_ value: Float) {
        guard let p = player else { return }
        let param = CHHapticDynamicParameter(parameterID: .hapticIntensityControl,
                                             value: min(max(value, 0), 1),
                                             relativeTime: 0)
        try? p.sendParameters([param], atTime: CHHapticTimeImmediate)
    }

    private func fireBeat(intensity: Float) {
        guard let engine = engine else { return }
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.7)
            ],
            relativeTime: 0
        )
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let p = try? engine.makePlayer(with: pattern) {
            try? p.start(atTime: CHHapticTimeImmediate)
        }
    }
}
