import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var library: LibraryStore
    @Binding var showPlayer: Bool
    @Binding var showImporter: Bool
    @State private var sleepMinutes = 0

    var body: some View {
        NavigationStack {
            Form {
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
                    Text("Add files from the + button, or open the Files app → On My iPhone → Resonance and drop them in. Pull down on a list to refresh.")
                    Text("Synced lyrics: put a .lrc file with exactly the same name next to the song (Song.mp3 and Song.lrc).")
                    Text("Swipe a song right to favorite it, left to delete it. Long-press for Play Next / Add to Queue.")
                }
                .font(.footnote)
                .foregroundStyle(Color.secondary)
            }
            .navigationTitle("Settings")
        }
        .miniPlayer($showPlayer)
    }
}
