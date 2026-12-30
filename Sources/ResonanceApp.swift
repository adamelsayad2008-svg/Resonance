import SwiftUI

@main
struct ResonanceApp: App {
    @StateObject private var library = LibraryStore()
    @StateObject private var player = PlayerController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(player.clock)
                .onOpenURL { url in
                    Task { await library.importFiles([url]) }
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        Task { await library.scan() }
                    }
                }
        }
    }
}
