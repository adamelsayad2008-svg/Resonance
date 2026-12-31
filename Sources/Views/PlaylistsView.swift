import SwiftUI

struct SmartListRow: View {
    let icon: String
    let color: Color
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color)
                Image(systemName: icon).foregroundStyle(Color.white)
            }
            .frame(width: 40, height: 40)
            Text(title)
            Spacer()
            Text("\(count)").foregroundStyle(Color.secondary)
        }
    }
}

struct PlaylistsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playlists: PlaylistStore
    @Binding var showPlayer: Bool
    @ObservedObject private var theme = ThemeStore.shared
    @State private var showNew = false
    @State private var newName = ""

    var body: some View {
        let favorites = library.audio.filter { $0.isFavorite }
        let recent = library.tracks(for: playlists.recent).filter { $0.kind == .audio }
        let mostPlayed = library.tracks(for: playlists.mostPlayedIDs).filter { $0.kind == .audio }

        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        TrackListView(title: "Favorites", tracks: favorites, showPlayer: $showPlayer)
                    } label: {
                        SmartListRow(icon: "heart.fill", color: theme.color, title: "Favorites", count: favorites.count)
                    }
                    NavigationLink {
                        TrackListView(title: "Recently Played", tracks: recent, showPlayer: $showPlayer)
                    } label: {
                        SmartListRow(icon: "clock.fill", color: Color.orange, title: "Recently Played", count: recent.count)
                    }
                    NavigationLink {
                        TrackListView(title: "Most Played", tracks: mostPlayed, showPlayer: $showPlayer)
                    } label: {
                        SmartListRow(icon: "flame.fill", color: Color.red, title: "Most Played", count: mostPlayed.count)
                    }
                }

                Section("My Playlists") {
                    if playlists.playlists.isEmpty {
                        Text("Tap + to create your first playlist.")
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                    }
                    ForEach(playlists.playlists) { playlist in
                        NavigationLink {
                            PlaylistDetailView(playlistID: playlist.id, showPlayer: $showPlayer)
                        } label: {
                            SmartListRow(icon: "music.note.list", color: Color.indigo,
                                         title: playlist.name, count: playlist.trackIDs.count)
                        }
                    }
                    .onDelete { offsets in
                        playlists.deletePlaylists(at: offsets)
                    }
                }
            }
            .navigationTitle("Playlists")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        newName = ""
                        showNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .alert("New Playlist", isPresented: $showNew) {
                TextField("Name", text: $newName)
                Button("Create") { playlists.create(name: newName) }
                Button("Cancel", role: .cancel) {}
            }
        }
        .miniPlayer($showPlayer)
    }
}

/// A plain list of songs with Play / Shuffle (used by Favorites, Recently Played, Most Played).
struct TrackListView: View {
    let title: String
    let tracks: [Track]
    @Binding var showPlayer: Bool
    @EnvironmentObject var player: PlayerController

    var body: some View {
        List {
            if tracks.isEmpty {
                Text("Nothing here yet.")
                    .foregroundStyle(Color.secondary)
            } else {
                PlayShuffleHeader(tracks: tracks)
                    .listRowSeparator(.hidden)
                ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                    Button {
                        player.play(tracks, startAt: index)
                    } label: {
                        TrackRow(track: track,
                                 isCurrent: player.current?.id == track.id,
                                 isPlaying: player.isPlaying)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        TrackContextMenu(track: track)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayer($showPlayer)
    }
}

struct PlaylistDetailView: View {
    let playlistID: UUID
    @Binding var showPlayer: Bool
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var player: PlayerController
    @Environment(\.dismiss) private var dismiss
    @State private var showRename = false
    @State private var nameDraft = ""

    private var playlist: Playlist? {
        playlists.playlists.first { $0.id == playlistID }
    }

    var body: some View {
        let tracks = library.tracks(for: playlist?.trackIDs ?? [])
        List {
            if tracks.isEmpty {
                Text("This playlist is empty. Long-press a song and choose Add to Playlist.")
                    .foregroundStyle(Color.secondary)
            } else {
                PlayShuffleHeader(tracks: tracks)
                    .listRowSeparator(.hidden)
                ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                    Button {
                        player.play(tracks, startAt: index)
                    } label: {
                        TrackRow(track: track,
                                 isCurrent: player.current?.id == track.id,
                                 isPlaying: player.isPlaying)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        TrackContextMenu(track: track)
                    }
                }
                .onDelete { offsets in
                    for i in offsets where tracks.indices.contains(i) {
                        playlists.remove(trackID: tracks[i].id, from: playlistID)
                    }
                }
                .onMove { from, to in
                    var reordered = tracks
                    reordered.move(fromOffsets: from, toOffset: to)
                    playlists.setOrder(reordered.map { $0.id }, for: playlistID)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(playlist?.name ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        nameDraft = playlist?.name ?? ""
                        showRename = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        playlists.deletePlaylist(playlistID)
                        dismiss()
                    } label: {
                        Label("Delete Playlist", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                EditButton()
            }
        }
        .alert("Rename Playlist", isPresented: $showRename) {
            TextField("Name", text: $nameDraft)
            Button("Save") { playlists.rename(playlistID, to: nameDraft) }
            Button("Cancel", role: .cancel) {}
        }
        .miniPlayer($showPlayer)
    }
}
