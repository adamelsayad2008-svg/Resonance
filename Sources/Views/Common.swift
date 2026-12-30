import SwiftUI
import AVKit

struct ArtworkView: View {
    let track: Track?
    let size: CGFloat
    var corner: CGFloat = 8

    var body: some View {
        Group {
            if let t = track, let img = ArtworkStore.image(for: t, maxPixel: size * 3) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Color.pink.opacity(0.75), Color.purple.opacity(0.75)],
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

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(track: track, size: 48, corner: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.body)
                    .lineLimit(1)
                    .foregroundStyle(isCurrent ? Color.pink : Color.primary)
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
                    .foregroundStyle(Color.pink)
            }
            if isCurrent {
                Image(systemName: isPlaying ? "waveform" : "pause.fill")
                    .foregroundStyle(Color.pink)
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

struct MiniPlayerBar: View {
    @EnvironmentObject var player: PlayerController
    @Binding var show: Bool

    var body: some View {
        if let t = player.current {
            HStack(spacing: 12) {
                ArtworkView(track: t, size: 42, corner: 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(t.artist).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                }
                Spacer()
                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3)
                }
                .buttonStyle(.plain)
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill").font(.title3)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) { Divider() }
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

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note.list")
                .font(.system(size: 56))
                .foregroundStyle(Color.pink)
            Text("Your library is empty")
                .font(.title2.weight(.semibold))
            Text("Tap Import to add MP3, M4A, FLAC, WAV or MP4 files from the Files app.\n\nTip: you can also open Files → On My iPhone → Resonance and drop songs there. Put a .lrc file with the same name next to a song to get synced lyrics.")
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
