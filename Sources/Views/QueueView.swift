import SwiftUI

struct QueueView: View {
    @EnvironmentObject var player: PlayerController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.offset) { index, track in
                    Button {
                        player.jump(to: index)
                    } label: {
                        TrackRow(track: track,
                                 isCurrent: index == player.queueIndex,
                                 isPlaying: player.isPlaying)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Up Next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
