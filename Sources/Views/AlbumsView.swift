import SwiftUI

struct AlbumGroup: Identifiable {
    let id: String
    let name: String
    let artist: String
    let tracks: [Track]
}

struct AlbumsView: View {
    @EnvironmentObject var library: LibraryStore
    @Binding var showPlayer: Bool

    private var albums: [AlbumGroup] {
        let grouped = Dictionary(grouping: library.audio, by: { $0.album })
        let groups: [AlbumGroup] = grouped.map { key, tracks in
            let artists = Set(tracks.map { $0.artist })
            let artist = artists.count == 1 ? (artists.first ?? "") : "Various Artists"
            return AlbumGroup(id: key, name: key, artist: artist, tracks: tracks)
        }
        return groups.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 20) {
                    ForEach(albums) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, showPlayer: $showPlayer)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkView(track: album.tracks.first(where: { $0.hasArtwork }) ?? album.tracks.first,
                                            size: 160, corner: 12)
                                    .shadow(color: Color.black.opacity(0.2), radius: 6, y: 3)
                                Text(album.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text(album.artist)
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Albums")
        }
        .miniPlayer($showPlayer)
    }
}

struct AlbumDetailView: View {
    @EnvironmentObject var player: PlayerController
    let album: AlbumGroup
    @Binding var showPlayer: Bool

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    ArtworkView(track: album.tracks.first(where: { $0.hasArtwork }) ?? album.tracks.first,
                                size: 220, corner: 12)
                        .shadow(radius: 10, y: 6)
                    Text(album.artist).font(.subheadline).foregroundStyle(Color.secondary)
                    HStack(spacing: 12) {
                        Button {
                            player.play(album.tracks, startAt: 0)
                        } label: {
                            Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        Button {
                            player.playShuffled(album.tracks)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowSeparator(.hidden)
            }
            Section {
                ForEach(Array(album.tracks.enumerated()), id: \.element.id) { index, track in
                    Button {
                        player.play(album.tracks, startAt: index)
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
        .navigationTitle(album.name)
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayer($showPlayer)
    }
}
