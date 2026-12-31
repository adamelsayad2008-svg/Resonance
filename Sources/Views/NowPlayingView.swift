import SwiftUI

enum PlayerMode {
    case artwork, lyrics, visualizer
}

struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var library: LibraryStore
    @ObservedObject private var theme = ThemeStore.shared
    @State private var mode: PlayerMode = .artwork
    @State private var showSound = false
    @State private var showQueue = false

    var body: some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(Color.white.opacity(0.35))
                .frame(width: 40, height: 5)
                .padding(.top, 10)

            GeometryReader { geo in
                content(geo)
            }

            titleRow
            SeekBar()
            controls
            bottomBar
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 14)
        .background { backdrop }
        .preferredColorScheme(.dark)
        .onChange(of: mode) { newMode in
            player.setVisualizerActive(newMode == .visualizer)
        }
        .onDisappear {
            player.setVisualizerActive(false)
        }
        .sheet(isPresented: $showSound) {
            NavigationStack {
                SoundSettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showSound = false }
                        }
                    }
            }
            .environmentObject(player)
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showQueue) {
            QueueView()
                .environmentObject(player)
        }
    }

    // MARK: pieces

    private var backdrop: some View {
        GeometryReader { geo in
            ZStack {
                if let t = player.current, let img = ArtworkStore.image(for: t, maxPixel: 200) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(1.5)
                        .blur(radius: 50)
                        .clipped()
                } else {
                    LinearGradient(colors: [theme.color.opacity(0.7), Color.black],
                                   startPoint: .top, endPoint: .bottom)
                }
                Color.black.opacity(0.38)
                LinearGradient(colors: [Color.clear, Color.black.opacity(0.55)],
                               startPoint: .center, endPoint: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func content(_ geo: GeometryProxy) -> some View {
        switch mode {
        case .lyrics:
            LyricsView()
        case .visualizer:
            VStack(spacing: 20) {
                ArtworkView(track: player.current,
                            size: max(min(geo.size.width, geo.size.height * 0.6), 60),
                            corner: 16)
                    .shadow(radius: 20, y: 10)
                SpectrumView(model: player.spectrum)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        case .artwork:
            ArtworkView(track: player.current,
                        size: max(min(geo.size.width, geo.size.height), 60),
                        corner: 18)
                .shadow(color: Color.black.opacity(0.45), radius: 28, y: 14)
                .scaleEffect(player.isPlaying ? 1.0 : 0.86)
                .animation(.spring(response: 0.45, dampingFraction: 0.7), value: player.isPlaying)
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var titleRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(player.current?.title ?? "Not Playing")
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                Text(player.current?.artist ?? "")
                    .font(.title3)
                    .foregroundStyle(Color.white.opacity(0.7))
                    .lineLimit(1)
            }
            Spacer()
            if let t = player.current {
                let fav = library.tracks.first(where: { $0.id == t.id })?.isFavorite ?? t.isFavorite
                Button {
                    Haptics.tap()
                    library.toggleFavorite(t)
                } label: {
                    Image(systemName: fav ? "heart.fill" : "heart")
                        .font(.title2)
                        .foregroundStyle(fav ? theme.color : Color.white)
                        .frame(width: 44, height: 44)
                }
            }
        }
        .foregroundStyle(Color.white)
    }

    private var controls: some View {
        HStack {
            Button { player.toggleShuffle() } label: {
                Image(systemName: "shuffle")
                    .font(.title3)
                    .foregroundStyle(player.shuffle ? theme.color : Color.white.opacity(0.7))
                    .frame(width: 44, height: 44)
            }
            Spacer()
            Button {
                Haptics.tap()
                player.previous()
            } label: {
                Image(systemName: "backward.fill").font(.system(size: 30))
            }
            Spacer()
            Button {
                Haptics.tap()
                player.togglePlayPause()
            } label: {
                ZStack {
                    Circle().fill(Color.white).frame(width: 74, height: 74)
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(Color.black)
                        .offset(x: player.isPlaying ? 0 : 2)
                }
            }
            Spacer()
            Button {
                Haptics.tap()
                player.next()
            } label: {
                Image(systemName: "forward.fill").font(.system(size: 30))
            }
            Spacer()
            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.title3)
                    .foregroundStyle(player.repeatMode == .off ? Color.white.opacity(0.7) : theme.color)
                    .frame(width: 44, height: 44)
            }
        }
        .foregroundStyle(Color.white)
    }

    private var bottomBar: some View {
        HStack {
            Button { toggle(.lyrics) } label: {
                Image(systemName: mode == .lyrics ? "quote.bubble.fill" : "quote.bubble")
                    .foregroundStyle(mode == .lyrics ? theme.color : Color.white)
            }
            Spacer()
            Button { toggle(.visualizer) } label: {
                Image(systemName: "waveform")
                    .foregroundStyle(mode == .visualizer ? theme.color : Color.white)
            }
            if MusicHaptics.supported {
                Spacer()
                Button {
                    Haptics.tap()
                    player.hapticsEnabled.toggle()
                } label: {
                    Image(systemName: "hand.tap")
                        .foregroundStyle(player.hapticsEnabled ? theme.color : Color.white)
                }
            }
            Spacer()
            Button { showSound = true } label: {
                Image(systemName: "slider.horizontal.3")
            }
            Spacer()
            RoutePicker()
                .frame(width: 32, height: 32)
            Spacer()
            Button { showQueue = true } label: {
                Image(systemName: "list.bullet")
            }
        }
        .font(.title3)
        .foregroundStyle(Color.white)
        .padding(.horizontal, 10)
    }

    private func toggle(_ target: PlayerMode) {
        mode = (mode == target) ? .artwork : target
    }
}

struct SeekBar: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var clock: PlaybackClock
    @State private var dragging = false
    @State private var dragValue: Double = 0

    var body: some View {
        let shown = dragging ? dragValue : clock.time
        VStack(spacing: 4) {
            Slider(
                value: Binding(get: { dragging ? dragValue : clock.time },
                               set: { dragValue = $0 }),
                in: 0...max(player.duration, 1),
                onEditingChanged: { editing in
                    if editing {
                        dragValue = clock.time
                        dragging = true
                    } else {
                        player.seek(to: dragValue)
                        dragging = false
                    }
                }
            )
            .tint(Color.white)

            HStack {
                Text(formatTime(shown))
                Spacer()
                Text("-" + formatTime(max(player.duration - shown, 0)))
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(Color.white.opacity(0.65))
        }
    }
}

struct LyricsView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var clock: PlaybackClock

    private var activeIndex: Int? {
        player.lyrics.lastIndex(where: { ($0.time ?? Double.infinity) <= clock.time + 0.2 })
    }

    var body: some View {
        if player.lyrics.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "text.quote")
                    .font(.largeTitle)
                    .foregroundStyle(Color.white.opacity(0.6))
                Text("No lyrics found")
                    .font(.headline)
                Text("Add a .lrc file with the same name as the song (for synced lyrics), or use songs that have lyrics inside their tags.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.65))
            }
            .foregroundStyle(Color.white)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(player.lyrics.enumerated()), id: \.offset) { index, line in
                            let isActive = index == activeIndex
                            let timed = line.time != nil
                            Text(line.text)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(Color.white.opacity(!timed || isActive ? 1.0 : 0.35))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(index)
                                .onTapGesture {
                                    if let t = line.time { player.seek(to: t) }
                                }
                                .animation(.easeInOut(duration: 0.25), value: isActive)
                        }
                    }
                    .padding(.vertical, 40)
                }
                .onChange(of: activeIndex) { idx in
                    if let idx = idx {
                        withAnimation(.easeInOut(duration: 0.4)) {
                            proxy.scrollTo(idx, anchor: .center)
                        }
                    }
                }
            }
        }
    }
}
