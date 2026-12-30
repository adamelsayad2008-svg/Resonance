import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var library: LibraryStore
    @State private var showLyrics = false
    @State private var showSound = false
    @State private var showQueue = false
    @State private var background: Color = Color.pink.opacity(0.6)

    var body: some View {
        ZStack {
            LinearGradient(colors: [background, Color.black], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Capsule()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: 40, height: 5)
                    .padding(.top, 10)

                GeometryReader { geo in
                    if showLyrics {
                        LyricsView()
                    } else {
                        ArtworkView(track: player.current,
                                    size: max(min(geo.size.width, geo.size.height), 50),
                                    corner: 16)
                            .shadow(radius: 24, y: 12)
                            .scaleEffect(player.isPlaying ? 1.0 : 0.86)
                            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: player.isPlaying)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }

                titleRow
                SeekBar()
                controls
                bottomBar
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 16)
        }
        .preferredColorScheme(.dark)
        .onAppear { updateBackground() }
        .onChange(of: player.current?.id) { _ in updateBackground() }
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

    private var titleRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(player.current?.title ?? "Not Playing")
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                Text(player.current?.artist ?? "")
                    .font(.title3)
                    .foregroundStyle(Color.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer()
            if let t = player.current {
                let fav = library.tracks.first(where: { $0.id == t.id })?.isFavorite ?? t.isFavorite
                Button {
                    library.toggleFavorite(t)
                } label: {
                    Image(systemName: fav ? "heart.fill" : "heart")
                        .font(.title2)
                        .foregroundStyle(fav ? Color.pink : Color.white)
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
                    .foregroundStyle(player.shuffle ? Color.pink : Color.white.opacity(0.7))
            }
            Spacer()
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 30))
            }
            Spacer()
            Button { player.togglePlayPause() } label: {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 76))
            }
            Spacer()
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 30))
            }
            Spacer()
            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.title3)
                    .foregroundStyle(player.repeatMode == .off ? Color.white.opacity(0.7) : Color.pink)
            }
        }
        .foregroundStyle(Color.white)
    }

    private var bottomBar: some View {
        HStack {
            Button { showLyrics.toggle() } label: {
                Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .foregroundStyle(showLyrics ? Color.pink : Color.white)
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
        .padding(.horizontal, 12)
    }

    private func updateBackground() {
        if let t = player.current, let img = ArtworkStore.image(for: t, maxPixel: 120) {
            background = Color(uiColor: ArtworkStore.averageColor(of: img)).opacity(0.85)
        } else {
            background = Color.pink.opacity(0.6)
        }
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
            .foregroundStyle(Color.white.opacity(0.6))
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
