import SwiftUI

struct VerticalSlider: View {
    @Binding var value: Float

    var body: some View {
        Slider(value: Binding(get: { Double(value) }, set: { value = Float($0) }),
               in: -12...12, step: 0.5)
            .frame(width: 140)
            .rotationEffect(.degrees(-90))
            .frame(width: 30, height: 140)
    }
}

struct SoundSettingsView: View {
    @EnvironmentObject var player: PlayerController
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {

                // Feel the music (haptics)
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Feel the Music", isOn: $player.hapticsEnabled)
                        .font(.headline)
                        .disabled(!MusicHaptics.supported)
                    Text(MusicHaptics.supported
                         ? "Taps follow the kick drum and beat of each song. The first time a song plays it is analyzed for a second or two. Needs System Haptics on (Settings → Sounds & Haptics)."
                         : "This device doesn't support haptics.")
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                    if player.hapticsEnabled {
                        Picker("Style", selection: $player.hapticsMode) {
                            ForEach(HapticMode.ordered) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        HStack {
                            Text("Strength")
                            Spacer()
                            Text(String(format: "%.0f%%", player.hapticsStrength * 100))
                                .foregroundStyle(Color.secondary)
                        }
                        Slider(value: Binding(get: { Double(player.hapticsStrength) },
                                              set: { player.hapticsStrength = Float($0) }),
                               in: 0.2...1.0)
                        HStack {
                            Text("Timing")
                            Spacer()
                            Text(String(format: "%+.0f ms", player.hapticsOffset * 1000))
                                .foregroundStyle(Color.secondary)
                            Button("Reset") { player.hapticsOffset = 0 }
                                .font(.caption)
                        }
                        Slider(value: $player.hapticsOffset, in: -0.3...0.4)
                        Text("If the taps come after the sound, move Timing to the left. If they come before, move it right.")
                            .font(.caption)
                            .foregroundStyle(Color.secondary)
                    }
                }

                Divider()

                // Equalizer
                VStack(alignment: .leading, spacing: 14) {
                    Toggle("Equalizer", isOn: $player.eqEnabled)
                        .font(.headline)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(EQPreset.all) { preset in
                                Button(preset.name) { player.apply(preset: preset) }
                                    .buttonStyle(.bordered)
                                    .tint(player.eqPreset == preset.name ? theme.color : Color.gray)
                            }
                        }
                    }

                    HStack(alignment: .center, spacing: 2) {
                        ForEach(0..<10, id: \.self) { i in
                            VStack(spacing: 4) {
                                Text(String(format: "%+.0f", player.eqGains[i]))
                                    .font(.system(size: 9))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.secondary)
                                VerticalSlider(value: Binding(
                                    get: { player.eqGains[i] },
                                    set: { player.setBand(i, gain: $0) }
                                ))
                                Text(EQPreset.labels[i])
                                    .font(.system(size: 10))
                                    .foregroundStyle(Color.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .opacity(player.eqEnabled ? 1 : 0.4)
                    .disabled(!player.eqEnabled)

                    VStack(alignment: .leading) {
                        HStack {
                            Text("Preamp")
                            Spacer()
                            Text(String(format: "%+.1f dB", player.preamp))
                                .foregroundStyle(Color.secondary)
                        }
                        Slider(value: Binding(get: { Double(player.preamp) },
                                              set: { player.preamp = Float($0) }),
                               in: -12...12)
                    }
                }

                Divider()

                // Crossfade
                VStack(alignment: .leading) {
                    HStack {
                        Text("Crossfade").font(.headline)
                        Spacer()
                        Text(player.crossfade < 1 ? "Off" : String(format: "%.0f sec", player.crossfade))
                            .foregroundStyle(Color.secondary)
                    }
                    Slider(value: $player.crossfade, in: 0...12, step: 1)
                    Text("The end of a song fades into the start of the next one.")
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }

                Divider()

                // Speed
                VStack(alignment: .leading) {
                    HStack {
                        Text("Speed").font(.headline)
                        Spacer()
                        Text(String(format: "%.2fx", player.speed))
                            .foregroundStyle(Color.secondary)
                        Button("Reset") { player.speed = 1 }
                            .font(.caption)
                    }
                    Slider(value: Binding(get: { Double(player.speed) },
                                          set: { player.speed = Float($0) }),
                           in: 0.5...2.0, step: 0.05)
                }

                // Pitch / tone
                VStack(alignment: .leading) {
                    HStack {
                        Text("Pitch (tone)").font(.headline)
                        Spacer()
                        Text(String(format: "%+.0f semitones", player.pitchSemitones))
                            .foregroundStyle(Color.secondary)
                        Button("Reset") { player.pitchSemitones = 0 }
                            .font(.caption)
                    }
                    Slider(value: Binding(get: { Double(player.pitchSemitones) },
                                          set: { player.pitchSemitones = Float($0) }),
                           in: -6...6, step: 1)
                }
            }
            .padding()
        }
        .navigationTitle("Sound")
        .navigationBarTitleDisplayMode(.inline)
    }
}
