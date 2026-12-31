import SwiftUI

struct RootView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var playlists: PlaylistStore
    @ObservedObject private var theme = ThemeStore.shared
    @State private var showPlayer = false
    @State private var showImporter = false
    @State private var importMessage: String?

    var body: some View {
        TabView {
            SongsView(showPlayer: $showPlayer, showImporter: $showImporter)
                .tabItem { Label("Songs", systemImage: "music.note") }
            PlaylistsView(showPlayer: $showPlayer)
                .tabItem { Label("Playlists", systemImage: "music.note.list") }
            AlbumsView(showPlayer: $showPlayer)
                .tabItem { Label("Albums", systemImage: "square.stack") }
            VideosView(showPlayer: $showPlayer)
                .tabItem { Label("Videos", systemImage: "play.rectangle") }
            SettingsView(showPlayer: $showPlayer, showImporter: $showImporter)
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(theme.color)
        .preferredColorScheme(theme.scheme)
        .onAppear {
            let store = playlists
            player.onTrackStarted = { track in
                store.recordPlay(track)
            }
        }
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
