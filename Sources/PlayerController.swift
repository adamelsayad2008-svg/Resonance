import Foundation
import AVFoundation
import MediaPlayer
import UIKit

enum RepeatMode: Int {
    case off, all, one
}

struct EQPreset: Identifiable {
    let name: String
    let gains: [Float]
    var id: String { name }

    static let frequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let labels: [String] = ["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]

    static let all: [EQPreset] = [
        EQPreset(name: "Flat", gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        EQPreset(name: "Bass Boost", gains: [6, 5, 4, 2, 1, 0, 0, 0, 0, 0]),
        EQPreset(name: "Treble Boost", gains: [0, 0, 0, 0, 0, 1, 2, 4, 5, 6]),
        EQPreset(name: "Vocal", gains: [-2, -2, -1, 1, 3, 4, 3, 1, 0, -1]),
        EQPreset(name: "Rock", gains: [5, 4, 2, -1, -2, -1, 2, 4, 5, 5]),
        EQPreset(name: "Pop", gains: [-1, 1, 3, 4, 3, 0, -1, -1, 1, 2]),
        EQPreset(name: "Jazz", gains: [3, 2, 1, 2, -2, -2, 0, 1, 2, 3]),
        EQPreset(name: "Classical", gains: [4, 3, 2, 1, -1, -1, 0, 2, 3, 4]),
        EQPreset(name: "Electronic", gains: [5, 4, 1, 0, -2, 2, 1, 1, 4, 5]),
        EQPreset(name: "Hip-Hop", gains: [5, 4, 1, 3, -1, -1, 1, -1, 2, 3])
    ]
}

/// Playback position lives in its own object so only the seek bar / lyrics redraw 20 times a second.
final class PlaybackClock: ObservableObject {
    @Published var time: Double = 0
}

final class PlayerController: ObservableObject {
    // MARK: published state
    @Published private(set) var current: Track?
    @Published private(set) var isPlaying = false {
        didSet { syncHaptics() }
    }
    @Published private(set) var duration: Double = 0
    @Published private(set) var queue: [Track] = []
    @Published private(set) var queueIndex = 0
    @Published private(set) var shuffle = false
    @Published private(set) var repeatMode: RepeatMode = .off
    @Published private(set) var lyrics: [LyricLine] = []
    @Published private(set) var sleepTimerEnd: Date?

    let clock = PlaybackClock()
    let spectrum = SpectrumModel()
    var onTrackStarted: ((Track) -> Void)?
    var currentTime: Double {
        get { clock.time }
        set { clock.time = newValue }
    }

    // MARK: settings (saved automatically)
    @Published var crossfade: Double = PlayerController.stored("crossfade", 5.0) {
        didSet { UserDefaults.standard.set(crossfade, forKey: "crossfade") }
    }
    @Published var eqEnabled: Bool = PlayerController.stored("eqEnabled", true) {
        didSet {
            UserDefaults.standard.set(eqEnabled, forKey: "eqEnabled")
            applyEQ()
        }
    }
    @Published var eqGains: [Float] = PlayerController.storedGains() {
        didSet {
            UserDefaults.standard.set(eqGains.map { Double($0) }, forKey: "eqGains")
            applyEQ()
        }
    }
    @Published var eqPreset: String = PlayerController.stored("eqPreset", "Flat") {
        didSet { UserDefaults.standard.set(eqPreset, forKey: "eqPreset") }
    }
    @Published var preamp: Float = PlayerController.stored("preamp", Float(0)) {
        didSet {
            UserDefaults.standard.set(preamp, forKey: "preamp")
            applyEQ()
        }
    }
    @Published var speed: Float = PlayerController.stored("speed", Float(1)) {
        didSet {
            UserDefaults.standard.set(speed, forKey: "speed")
            timePitch.rate = speed
            updateNowPlaying()
        }
    }
    @Published var hapticsEnabled: Bool = PlayerController.stored("hapticsOn", false) {
        didSet {
            UserDefaults.standard.set(hapticsEnabled, forKey: "hapticsOn")
            if hapticsEnabled, let t = current, t.kind == .audio {
                musicHaptics.setTrack(id: t.id, url: t.url)
            }
            syncHaptics()
        }
    }
    /// Seconds. Positive delays the vibration, negative makes it earlier.
    @Published var hapticsOffset: Double = PlayerController.stored("hapticsOffset", 0.0) {
        didSet {
            UserDefaults.standard.set(hapticsOffset, forKey: "hapticsOffset")
            musicHaptics.configure(strength: hapticsStrength, mode: hapticsMode, offset: hapticsOffset)
        }
    }
    @Published var hapticsStrength: Float = PlayerController.stored("hapticsStrength", Float(0.7)) {
        didSet {
            UserDefaults.standard.set(hapticsStrength, forKey: "hapticsStrength")
            musicHaptics.configure(strength: hapticsStrength, mode: hapticsMode, offset: hapticsOffset)
        }
    }
    @Published var hapticsMode: HapticMode = HapticMode(rawValue: PlayerController.stored("hapticsMode", 2)) ?? .beatsOnly {
        didSet {
            UserDefaults.standard.set(hapticsMode.rawValue, forKey: "hapticsMode")
            musicHaptics.configure(strength: hapticsStrength, mode: hapticsMode, offset: hapticsOffset)
        }
    }
    @Published var pitchSemitones: Float = PlayerController.stored("pitch", Float(0)) {
        didSet {
            UserDefaults.standard.set(pitchSemitones, forKey: "pitch")
            timePitch.pitch = pitchSemitones * 100
        }
    }

    private static func stored<T>(_ key: String, _ fallback: T) -> T {
        (UserDefaults.standard.object(forKey: key) as? T) ?? fallback
    }

    private static func storedGains() -> [Float] {
        if let saved = UserDefaults.standard.array(forKey: "eqGains") as? [Double], saved.count == 10 {
            return saved.map { Float($0) }
        }
        return [Float](repeating: 0, count: 10)
    }

    // MARK: engine
    private let engine = AVAudioEngine()
    private let players = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private let mixer = AVAudioMixerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: 10)
    private let timePitch = AVAudioUnitTimePitch()
    private let chainFormat = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    private let analyzer = SpectrumAnalyzer()
    private var tapInstalled = false
    private var visualizerOn = false
    private let musicHaptics = MusicHaptics()

    private var files: [AVAudioFile?] = [nil, nil]
    private var segmentStart: [Double] = [0, 0]
    private var generation: [Int] = [0, 0]
    private var active = 0
    private var outgoing: Int?
    private var fadeStart: Date?
    private var fadeDuration: Double = 0
    private var crossfadeSuppressed = false
    private var failures = 0
    private var originalQueue: [Track] = []
    private var timer: Timer?
    private var resumeAfterInterruption = false

    init() {
        analyzer.onUpdate = { [weak self] bands in
            DispatchQueue.main.async {
                guard let self = self, self.visualizerOn else { return }
                self.spectrum.bands = bands
            }
        }
        musicHaptics.configure(strength: hapticsStrength, mode: hapticsMode, offset: hapticsOffset)
        setupEngine()
        setupRemoteCommands()
        setupObservers()
        updateTap()
    }

    private func setupEngine() {
        for p in players { engine.attach(p) }
        engine.attach(mixer)
        engine.attach(eq)
        engine.attach(timePitch)

        for i in 0..<players.count {
            engine.connect(players[i], to: mixer, fromBus: 0, toBus: i, format: chainFormat)
        }
        engine.connect(mixer, to: eq, format: chainFormat)
        engine.connect(eq, to: timePitch, format: chainFormat)
        engine.connect(timePitch, to: engine.mainMixerNode, format: chainFormat)

        for (i, band) in eq.bands.enumerated() {
            band.frequency = EQPreset.frequencies[i]
            band.bandwidth = 1.0
            band.bypass = false
            if i == 0 {
                band.filterType = .lowShelf
            } else if i == 9 {
                band.filterType = .highShelf
            } else {
                band.filterType = .parametric
            }
        }
        applyEQ()
        timePitch.rate = speed
        timePitch.pitch = pitchSemitones * 100
        engine.prepare()
    }

    private func applyEQ() {
        for (i, band) in eq.bands.enumerated() where i < eqGains.count {
            band.gain = eqGains[i]
        }
        eq.globalGain = preamp
        eq.bypass = !eqEnabled
    }

    private func activateSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func ensureEngineRunning() {
        if !engine.isRunning {
            engine.prepare()
            try? engine.start()
        }
    }

    // MARK: loading

    @discardableResult
    private func load(_ track: Track, onto i: Int, at time: Double) -> Bool {
        guard let file = try? AVAudioFile(forReading: track.url) else { return false }
        let sampleRate = file.processingFormat.sampleRate
        guard sampleRate > 0, file.length > 0 else { return false }

        let p = players[i]
        generation[i] += 1
        let gen = generation[i]
        p.stop()
        engine.disconnectNodeOutput(p)
        engine.connect(p, to: mixer, fromBus: 0, toBus: i, format: file.processingFormat)
        files[i] = file
        p.volume = 1

        let totalSeconds = Double(file.length) / sampleRate
        let startSeconds = max(0, min(time, totalSeconds - 0.1))
        let startFrame = AVAudioFramePosition(startSeconds * sampleRate)
        let frames = AVAudioFrameCount(max(file.length - startFrame, 1))
        segmentStart[i] = Double(startFrame) / sampleRate

        p.scheduleSegment(file, startingFrame: startFrame, frameCount: frames, at: nil,
                          completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async { self?.nodeFinished(i, generation: gen) }
        }
        return true
    }

    private func position(of i: Int) -> Double {
        let p = players[i]
        guard let nodeTime = p.lastRenderTime,
              let playerTime = p.playerTime(forNodeTime: nodeTime),
              playerTime.sampleRate > 0 else { return segmentStart[i] }
        return segmentStart[i] + max(0, Double(playerTime.sampleTime) / playerTime.sampleRate)
    }

    private func setCurrent(_ track: Track) {
        current = track
        if hapticsEnabled && track.kind == .audio {
            musicHaptics.setTrack(id: track.id, url: track.url)
        }
        if let f = files[active] {
            duration = Double(f.length) / f.processingFormat.sampleRate
        } else {
            duration = track.duration
        }
        currentTime = 0
        lyrics = LyricsLoader.load(for: track)
        crossfadeSuppressed = false
        updateNowPlaying()
    }

    // MARK: public controls

    func play(_ tracks: [Track], startAt index: Int) {
        guard tracks.indices.contains(index) else { return }
        originalQueue = tracks
        if shuffle {
            var rest = tracks
            let first = rest.remove(at: index)
            rest.shuffle()
            queue = [first] + rest
            queueIndex = 0
        } else {
            queue = tracks
            queueIndex = index
        }
        startTrack(queue[queueIndex], at: 0, autoplay: true)
    }

    func playShuffled(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        shuffle = true
        originalQueue = tracks
        queue = tracks.shuffled()
        queueIndex = 0
        startTrack(queue[0], at: 0, autoplay: true)
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        guard current != nil else { return }
        if isPlaying { currentTime = min(position(of: active), duration) }
        finishFade()
        players[active].pause()
        isPlaying = false
        stopTimer()
        updateNowPlaying()
    }

    func resume() {
        guard let t = current, t.kind == .audio else { return }
        activateSession()
        ensureEngineRunning()
        guard engine.isRunning else { return }
        if files[active] == nil { load(t, onto: active, at: currentTime) }
        players[active].play()
        isPlaying = true
        startTimer()
        updateNowPlaying()
    }

    func stopAll() {
        finishFade()
        for i in 0..<players.count {
            generation[i] += 1
            players[i].stop()
            files[i] = nil
        }
        isPlaying = false
        stopTimer()
    }

    func next() {
        if let idx = upcomingIndex(auto: false) {
            queueIndex = idx
            startTrack(queue[idx], at: 0, autoplay: true)
        } else if let t = current {
            startTrack(t, at: 0, autoplay: false)
        }
    }

    func previous() {
        guard let t = current else { return }
        if currentTime > 3 || queue.count < 2 {
            seek(to: 0)
        } else if queueIndex > 0 {
            queueIndex -= 1
            startTrack(queue[queueIndex], at: 0, autoplay: true)
        } else if repeatMode == .all {
            queueIndex = queue.count - 1
            startTrack(queue[queueIndex], at: 0, autoplay: true)
        } else {
            startTrack(t, at: 0, autoplay: isPlaying)
        }
    }

    func seek(to time: Double) {
        guard let t = current, t.kind == .audio else { return }
        finishFade()
        let target = max(0, min(time, max(duration - 0.1, 0)))
        let wasPlaying = isPlaying
        if load(t, onto: active, at: target) {
            currentTime = target
            if wasPlaying {
                ensureEngineRunning()
                if engine.isRunning { players[active].play() }
            }
        }
        updateNowPlaying()
    }

    func jump(to index: Int) {
        guard queue.indices.contains(index) else { return }
        queueIndex = index
        startTrack(queue[index], at: 0, autoplay: true)
    }

    func playNext(_ track: Track) {
        if current == nil {
            play([track], startAt: 0)
            return
        }
        queue.insert(track, at: min(queueIndex + 1, queue.count))
        originalQueue.append(track)
    }

    func addToQueue(_ track: Track) {
        if current == nil {
            play([track], startAt: 0)
            return
        }
        queue.append(track)
        originalQueue.append(track)
    }

    func toggleShuffle() {
        shuffle.toggle()
        guard let cur = current, !queue.isEmpty else { return }
        if shuffle {
            var rest = queue
            if rest.indices.contains(queueIndex) { rest.remove(at: queueIndex) }
            rest.shuffle()
            queue = [cur] + rest
            queueIndex = 0
        } else {
            if !originalQueue.isEmpty { queue = originalQueue }
            queueIndex = queue.firstIndex(where: { $0.id == cur.id }) ?? 0
        }
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    /// Turns the live spectrum on or off (only needed while the visualizer is on screen).
    func setVisualizerActive(_ on: Bool) {
        visualizerOn = on
        updateTap()
    }

    /// The audio analysis tap is shared by the visualizer and the music haptics.
    private func updateTap() {
        let want = visualizerOn
        if want && !tapInstalled {
            timePitch.installTap(onBus: 0, bufferSize: 1024, format: chainFormat) { [weak self] buffer, _ in
                self?.analyzer.process(buffer)
            }
            tapInstalled = true
        } else if !want && tapInstalled {
            timePitch.removeTap(onBus: 0)
            tapInstalled = false
            spectrum.reset()
        }
    }

    private func syncHaptics() {
        musicHaptics.setRunning(hapticsEnabled && isPlaying)
    }

    func setSleepTimer(minutes: Int) {
        sleepTimerEnd = minutes > 0 ? Date().addingTimeInterval(Double(minutes) * 60) : nil
    }

    func setBand(_ index: Int, gain: Float) {
        guard eqGains.indices.contains(index) else { return }
        eqGains[index] = gain
        eqPreset = "Custom"
    }

    func apply(preset: EQPreset) {
        eqGains = preset.gains
        eqPreset = preset.name
    }

    // MARK: track flow

    private func upcomingIndex(auto: Bool) -> Int? {
        guard !queue.isEmpty else { return nil }
        if auto && repeatMode == .one { return queueIndex }
        let n = queueIndex + 1
        if n < queue.count { return n }
        return repeatMode == .all ? 0 : nil
    }

    private func startTrack(_ t: Track, at time: Double, autoplay: Bool) {
        finishFade()
        activateSession()
        let other = 1 - active
        generation[other] += 1
        players[other].stop()
        files[other] = nil

        guard t.kind == .audio else { return }

        if load(t, onto: active, at: time) {
            failures = 0
            setCurrent(t)
            currentTime = time
            if autoplay {
                ensureEngineRunning()
                if engine.isRunning {
                    players[active].play()
                    isPlaying = true
                    startTimer()
                    onTrackStarted?(t)
                } else {
                    isPlaying = false
                }
            } else {
                isPlaying = false
                stopTimer()
            }
            updateNowPlaying()
        } else {
            failures += 1
            if failures < max(queue.count, 1), let idx = upcomingIndex(auto: false) {
                queueIndex = idx
                startTrack(queue[idx], at: 0, autoplay: autoplay)
            } else {
                failures = 0
                isPlaying = false
                stopTimer()
            }
        }
    }

    private func nodeFinished(_ i: Int, generation gen: Int) {
        guard generation[i] == gen, i == active, outgoing == nil, isPlaying else { return }
        trackEnded()
    }

    private func trackEnded() {
        if let idx = upcomingIndex(auto: true) {
            queueIndex = idx
            startTrack(queue[idx], at: 0, autoplay: true)
        } else if let t = current {
            startTrack(t, at: 0, autoplay: false)
        }
    }

    // MARK: crossfade

    private func beginFade(to idx: Int) {
        let incoming = 1 - active
        let track = queue[idx]
        let remaining = max(0.3, (duration - currentTime) / Double(max(speed, 0.1)) - 0.05)
        guard load(track, onto: incoming, at: 0) else {
            crossfadeSuppressed = true
            return
        }
        players[incoming].volume = 0
        ensureEngineRunning()
        players[incoming].play()

        outgoing = active
        active = incoming
        fadeStart = Date()
        fadeDuration = min(crossfade, remaining)
        queueIndex = idx
        setCurrent(track)
        onTrackStarted?(track)
    }

    private func finishFade() {
        guard let out = outgoing else { return }
        generation[out] += 1
        players[out].stop()
        files[out] = nil
        players[out].volume = 1
        players[active].volume = 1
        outgoing = nil
        fadeStart = nil
    }

    // MARK: timer

    private func startTimer() {
        stopTimer()
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard current != nil, isPlaying else { return }
        currentTime = min(max(position(of: active), 0), duration)
        if hapticsEnabled {
            musicHaptics.sync(position: currentTime, rate: speed)
        }

        if let start = fadeStart, let out = outgoing {
            let p = min(1.0, Date().timeIntervalSince(start) / max(fadeDuration, 0.01))
            players[out].volume = Float(cos(p * Double.pi / 2))
            players[active].volume = Float(sin(p * Double.pi / 2))
            if p >= 1 { finishFade() }
        } else if crossfade >= 1, !crossfadeSuppressed, duration > crossfade * 2,
                  (duration - currentTime) / Double(max(speed, 0.1)) <= crossfade,
                  let idx = upcomingIndex(auto: true), queue[idx].kind == .audio {
            beginFade(to: idx)
        }

        if let end = sleepTimerEnd, Date() >= end {
            sleepTimerEnd = nil
            pause()
        }
    }

    // MARK: system integration

    private func setupObservers() {
        let nc = NotificationCenter.default

        _ = nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.engineConfigChanged()
        }

        _ = nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self = self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began {
                if self.isPlaying {
                    self.pause()
                    self.resumeAfterInterruption = true
                }
            } else if let optRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                      AVAudioSession.InterruptionOptions(rawValue: optRaw).contains(.shouldResume),
                      self.resumeAfterInterruption {
                self.resumeAfterInterruption = false
                self.resume()
            }
        }

        _ = nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            guard let self = self,
                  let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            if reason == .oldDeviceUnavailable, self.isPlaying { self.pause() }
        }
    }

    private func engineConfigChanged() {
        guard let t = current, t.kind == .audio else { return }
        let wasPlaying = isPlaying
        let pos = currentTime
        finishFade()
        ensureEngineRunning()
        if load(t, onto: active, at: pos), wasPlaying, engine.isRunning {
            players[active].play()
        }
    }

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.resume() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.pause() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.togglePlayPause() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.previous() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let e = event as? MPChangePlaybackPositionCommandEvent {
                let pos = e.positionTime
                DispatchQueue.main.async { self?.seek(to: pos) }
            }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let t = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyAlbumTitle: t.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(speed) : 0.0
        ]
        if let img = ArtworkStore.image(for: t, maxPixel: 600) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
