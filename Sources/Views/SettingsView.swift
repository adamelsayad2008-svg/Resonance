import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var library: LibraryStore
    @ObservedObject private var theme = ThemeStore.shared
    @Binding var showPlayer: Bool
    @Binding var showImporter: Bool
    @State private var sleepMinutes = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Mode", selection: $theme.appearance) {
                        ForEach(AppearanceChoice.allCases) { choice in
                            Text(choice.label).tag(choice)
                        }
                    }
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Accent color")
                        HStack(spacing: 12) {
                            ForEach(AccentChoice.allCases) { choice in
                                Circle()
                                    .fill(choice.color)
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.primary, lineWidth: theme.accent == choice ? 3 : 0)
                                            .padding(-3)
                                    )
                                    .onTapGesture {
                                        Haptics.tap()
                                        theme.accent = choice
                                    }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Playback") {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Crossfade")
                            Spacer()
                            Text(player.crossfade < 1 ? "Off" : String(format: "%.0f sec", player.crossfade))
                                .foregroundStyle(Color.secondary)
                        }
                        Slider(value: $player.crossfade, in: 0...12, step: 1)
                    }
                    NavigationLink("Equalizer, Speed & Tone") {
                        SoundSettingsView()
                    }
                    Picker("Sleep timer", selection: $sleepMinutes) {
                        Text("Off").tag(0)
                        Text("15 minutes").tag(15)
                        Text("30 minutes").tag(30)
                        Text("45 minutes").tag(45)
                        Text("1 hour").tag(60)
                        Text("90 minutes").tag(90)
                    }
                    .onChange(of: sleepMinutes) { minutes in
                        player.setSleepTimer(minutes: minutes)
                    }
                }

                Section("Library") {
                    Button {
                        showImporter = true
                    } label: {
                        Label("Import songs & videos", systemImage: "square.and.arrow.down")
                    }
                    LabeledContent("Songs", value: "\(library.audio.count)")
                    LabeledContent("Videos", value: "\(library.videos.count)")
                }

                Section("Tips") {
                    Text("Add files from the + button. Pull down on a list to refresh.")
                    Text("Synced lyrics: put a .lrc file with exactly the same name next to the song (Song.mp3 and Song.lrc).")
                    Text("Swipe a song right to favorite it, left to delete it. Long-press for Play Next, Add to Queue and Add to Playlist.")
                    Text("In the player, the waveform button shows a live visualizer.")
                }
                .font(.footnote)
                .foregroundStyle(Color.secondary)
            }
            .navigationTitle("Settings")
        }
        .miniPlayer($showPlayer)
    }
}
