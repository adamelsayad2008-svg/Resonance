import SwiftUI

struct SongsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @Binding var showPlayer: Bool
    @Binding var showImporter: Bool
    @State private var search = ""
    @State private var favoritesOnly = false

    private var filtered: [Track] {
        var list = library.audio
        if favoritesOnly { list = list.filter { $0.isFavorite } }
        if search.isEmpty { return list }
        return list.filter {
            $0.title.localizedCaseInsensitiveContains(search)
                || $0.artist.localizedCaseInsensitiveContains(search)
                || $0.album.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if library.audio.isEmpty {
                    EmptyLibraryView(showImporter: $showImporter, busy: library.isBusy)
                } else {
                    List {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, track in
                            Button {
                                player.play(filtered, startAt: index)
                            } label: {
                                TrackRow(track: track,
                                         isCurrent: player.current?.id == track.id,
                                         isPlaying: player.isPlaying)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .leading) {
                                Button {
                                    library.toggleFavorite(track)
                                } label: {
                                    Label("Favorite", systemImage: "heart")
                                }
                                .tint(Color.pink)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    library.delete(track)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button { player.playNext(track) } label: {
                                    Label("Play Next", systemImage: "text.insert")
                                }
                                Button { player.addToQueue(track) } label: {
                                    Label("Add to Queue", systemImage: "text.append")
                                }
                                Button { library.toggleFavorite(track) } label: {
                                    Label(track.isFavorite ? "Unfavorite" : "Favorite", systemImage: "heart")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .refreshable { await library.scan() }
                }
            }
            .navigationTitle("Songs")
            .searchable(text: $search, prompt: "Songs, artists, albums")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button {
                            player.playShuffled(filtered)
                        } label: {
                            Label("Shuffle All", systemImage: "shuffle")
                        }
                        Toggle(isOn: $favoritesOnly) {
                            Label("Favorites only", systemImage: "heart")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .miniPlayer($showPlayer)
    }
}
