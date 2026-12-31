import SwiftUI

struct RootView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @State private var showPlayer = false
    @State private var showImporter = false
    @State private var importMessage: String?

    var body: some View {
        TabView {
            SongsView(showPlayer: $showPlayer, showImporter: $showImporter)
                .tabItem { Label("Songs", systemImage: "music.note") }
            AlbumsView(showPlayer: $showPlayer)
                .tabItem { Label("Albums", systemImage: "square.stack") }
            VideosView(showPlayer: $showPlayer)
                .tabItem { Label("Videos", systemImage: "play.rectangle") }
            SettingsView(showPlayer: $showPlayer, showImporter: $showImporter)
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(Color.pink)
        .sheet(isPresented: $showPlayer) {
            NowPlayingView()
                .environmentObject(player)
                .environmentObject(player.clock)
                .environmentObject(library)
        }
        .sheet(isPresented: $showImporter) {
            DocumentPicker(
                onPick: { urls in
                    showImporter = false
                    Task {
                        let added = await library.importFiles(urls)
                        if added > 0 {
                            importMessage = "Added \(added) file(s) to your library."
                        } else if urls.isEmpty {
                            importMessage = "No files were selected."
                        } else {
                            importMessage = "Nothing new was added. Pick MP3, M4A, FLAC, WAV or MP4 files that are not already in the library."
                        }
                    }
                },
                onCancel: { showImporter = false }
            )
        }
        .alert("Import", isPresented: Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
    }
}
