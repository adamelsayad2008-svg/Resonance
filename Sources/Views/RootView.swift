import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @State private var showPlayer = false
    @State private var showImporter = false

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
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [UTType.item],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                Task { await library.importFiles(urls) }
            }
        }
    }
}
