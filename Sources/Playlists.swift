import Foundation

struct Playlist: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var trackIDs: [UUID] = []
}

/// Playlists plus listening history (recently played / play counts).
final class PlaylistStore: ObservableObject {
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var recent: [UUID] = []
    @Published private(set) var playCounts: [UUID: Int] = [:]

    private struct Snapshot: Codable {
        var playlists: [Playlist]
        var recent: [UUID]
        var playCounts: [UUID: Int]
    }

    private let url = Paths.support.appendingPathComponent("playlists.json")

    init() {
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        playlists = snap.playlists
        recent = snap.recent
        playCounts = snap.playCounts
    }

    private func save() {
        let snap = Snapshot(playlists: playlists, recent: recent, playCounts: playCounts)
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: playlists

    @discardableResult
    func create(name: String) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let playlist = Playlist(name: trimmed)
        playlists.append(playlist)
        save()
        return playlist.id
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].name = trimmed
        save()
    }

    func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func deletePlaylists(at offsets: IndexSet) {
        playlists.remove(atOffsets: offsets)
        save()
    }

    func add(_ trackID: UUID, to playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        if !playlists[i].trackIDs.contains(trackID) {
            playlists[i].trackIDs.append(trackID)
            save()
        }
    }

    func remove(trackID: UUID, from playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[i].trackIDs.removeAll { $0 == trackID }
        save()
    }

    func setOrder(_ ids: [UUID], for playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[i].trackIDs = ids
        save()
    }

    // MARK: history

    func recordPlay(_ track: Track) {
        let id = track.id
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
        if recent.count > 100 { recent.removeLast(recent.count - 100) }
        playCounts[id, default: 0] += 1
        save()
    }

    var mostPlayedIDs: [UUID] {
        playCounts
            .sorted { $0.value > $1.value }
            .map { $0.key }
    }
}
