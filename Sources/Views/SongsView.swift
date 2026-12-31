import SwiftUI

enum SongSort: String, CaseIterable, Identifiable {
    case title, artist, recent, duration

    var id: String { rawValue }
    var label: String {
        switch self {
        case .title: return "Title"
        case .artist: return "Artist"
        case .recent: return "Recently Added"
        case .duration: return "Duration"
        }
    }
}

struct SongsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @Binding var showPlayer: Bool
    @Binding var showImporter: Bool
    @State private var search = ""
    @State private var favoritesOnly = false
    @AppStorage("songSort") private var sortRaw = SongSort.title.rawValue

    private var displayed: [Track] {
        var list = library.audio
        if favoritesOnly { list = list.filter { $0.isFavorite } }
        if !search.isEmpty {
            list = list.filter {
                $0.title.localizedCaseInsensitiveContains(search)
                    || $0.artist.localizedCaseInsensitiveContains(search)
                    || $0.album.localizedCaseInsensitiveContains(search)
            }
        }
        switch SongSort(rawValue: sortRaw) ?? .title {
        case .title:
            return list.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return list.sorted {
                let c = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                if c != .orderedSame { return c == .orderedAscending }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .recent:
            return list.sorted { ($0.addedAt ?? Date.distantPast) > ($1.addedAt ?? Date.distantPast) }
        case .duration:
            return list.sorted { $0.duration < $1.duration }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if library.audio.isEmpty {
                    EmptyLibraryView(showImporter: $showImporter, busy: library.isBusy)
                } else {
                    let list = displayed
                    List {
                        PlayShuffleHeader(tracks: list)
                            .listRowSeparator(.hidden)
                        ForEach(Array(list.enumerated()), id: \.element.id) { index, track in
                            Button {
                                player.play(list, startAt: index)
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
                                .tint(ThemeStore.shared.color)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    library.delete(track)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                TrackContextMenu(track: track)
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
                        Picker("Sort by", selection: $sortRaw) {
                            ForEach(SongSort.allCases) { option in
                                Text(option.label).tag(option.rawValue)
                            }
                        }
                        Toggle(isOn: $favoritesOnly) {
                            Label("Favorites only", systemImage: "heart")
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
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
