import SwiftUI
import AVKit
import UIKit

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

struct ArtworkView: View {
    let track: Track?
    let size: CGFloat
    var corner: CGFloat = 8
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        Group {
            if let t = track, let img = ArtworkStore.image(for: t, maxPixel: size * 3) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [theme.color.opacity(0.9), theme.color.opacity(0.45)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: track?.kind == .video ? "film" : "music.note")
                        .font(.system(size: size * 0.4))
                        .foregroundStyle(Color.white.opacity(0.9))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

struct TrackRow: View {
    let track: Track
    let isCurrent: Bool
    let isPlaying: Bool
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(track: track, size: 50, corner: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.body.weight(isCurrent ? .semibold : .regular))
                    .lineLimit(1)
                    .foregroundStyle(isCurrent ? theme.color : Color.primary)
                if !track.artist.isEmpty {
                    Text(track.artist)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if track.isFavorite {
                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(theme.color)
            }
            if isCurrent {
                Image(systemName: isPlaying ? "waveform" : "pause.fill")
                    .foregroundStyle(theme.color)
            } else {
                Text(formatTime(track.duration))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Long-press menu shared by every song list.
struct TrackContextMenu: View {
    let track: Track
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var playlists: PlaylistStore

    var body: some View {
        Button { player.playNext(track) } label: {
            Label("Play Next", systemImage: "text.insert")
        }
        Button { player.addToQueue(track) } label: {
            Label("Add to Queue", systemImage: "text.append")
        }
        Button { library.toggleFavorite(track) } label: {
            Label(track.isFavorite ? "Remove Favorite" : "Favorite",
                  systemImage: track.isFavorite ? "heart.slash" : "heart")
        }
        Menu {
            if playlists.playlists.isEmpty {
                Text("No playlists yet")
            }
            ForEach(playlists.playlists) { playlist in
                Button(playlist.name) {
                    playlists.add(track.id, to: playlist.id)
                }
            }
        } label: {
            Label("Add to Playlist", systemImage: "music.note.list")
        }
    }
}

struct MiniPlayerBar: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var clock: PlaybackClock
    @ObservedObject private var theme = ThemeStore.shared
    @Binding var show: Bool

    var body: some View {
        if let t = player.current {
            let progress: CGFloat = player.duration > 0
                ? CGFloat(min(max(clock.time / player.duration, 0), 1)) : 0
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ArtworkView(track: t, size: 44, corner: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(t.artist).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button {
                        Haptics.tap()
                        player.togglePlayPause()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    Button {
                        Haptics.tap()
                        player.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.title3)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

                GeometryReader { geo in
                    Rectangle()
                        .fill(theme.color)
                        .frame(width: geo.size.width * progress, height: 2)
                }
                .frame(height: 2)
            }
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.18), radius: 10, y: 3)
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            .contentShape(Rectangle())
            .onTapGesture { show = true }
        }
    }
}

extension View {
    func miniPlayer(_ show: Binding<Bool>) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            MiniPlayerBar(show: show)
        }
    }
}

struct PillButtonLabel: View {
    let title: String
    let icon: String
    let filled: Bool
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(theme.color.opacity(filled ? 1.0 : 0.15))
            .foregroundStyle(filled ? Color.white : theme.color)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Play / Shuffle buttons shown at the top of song lists.
struct PlayShuffleHeader: View {
    @EnvironmentObject var player: PlayerController
    let tracks: [Track]

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                player.play(tracks, startAt: 0)
            } label: {
                PillButtonLabel(title: "Play", icon: "play.fill", filled: true)
            }
            Button {
                Haptics.tap()
                player.playShuffled(tracks)
            } label: {
                PillButtonLabel(title: "Shuffle", icon: "shuffle", filled: false)
            }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
    }
}

struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = UIColor.white
        v.activeTintColor = UIColor.systemPink
        v.prioritizesVideoDevices = false
        return v
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct EmptyLibraryView: View {
    @Binding var showImporter: Bool
    let busy: Bool
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note.list")
                .font(.system(size: 56))
                .foregroundStyle(theme.color)
            Text("Your library is empty")
                .font(.title2.weight(.semibold))
            Text("Tap Import to add MP3, M4A, FLAC, WAV or MP4 files from the Files app.\n\nPut a .lrc file with the same name next to a song to get synced lyrics.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 32)
            if busy {
                ProgressView("Reading files…")
            } else {
                Button {
                    showImporter = true
                } label: {
                    Label("Import files", systemImage: "square.and.arrow.down")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
