import SwiftUI
import AVKit

struct VideosView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerController
    @Binding var showPlayer: Bool
    @State private var videoTrack: Track?
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        NavigationStack {
            Group {
                if library.videos.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "play.rectangle")
                            .font(.system(size: 52))
                            .foregroundStyle(theme.color)
                        Text("No videos yet").font(.title3.weight(.semibold))
                        Text("Import an MP4, M4V or MOV file from the Songs tab (+ button) and it will show up here.")
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(library.videos) { video in
                            Button {
                                player.pause()
                                videoTrack = video
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        ArtworkView(track: video, size: 64, corner: 8)
                                        Image(systemName: "play.fill")
                                            .font(.caption)
                                            .foregroundStyle(Color.white)
                                            .shadow(radius: 3)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(video.title).lineLimit(2)
                                        Text(formatTime(video.duration))
                                            .font(.caption)
                                            .foregroundStyle(Color.secondary)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    library.delete(video)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .refreshable { await library.scan() }
                }
            }
            .navigationTitle("Videos")
        }
        .miniPlayer($showPlayer)
        .fullScreenCover(item: $videoTrack) { track in
            VideoScreen(track: track)
        }
    }
}

struct VideoScreen: View {
    let track: Track
    @Environment(\.dismiss) private var dismiss
    @State private var avPlayer: AVPlayer?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            if let avPlayer = avPlayer {
                VideoPlayer(player: avPlayer)
                    .ignoresSafeArea()
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.white, Color.black.opacity(0.5))
            }
            .padding()
        }
        .onAppear {
            let p = AVPlayer(url: track.url)
            avPlayer = p
            p.play()
        }
        .onDisappear {
            avPlayer?.pause()
            avPlayer = nil
        }
    }
}
