import Foundation

enum MediaKind: String, Codable {
    case audio, video
}

enum Paths {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var support: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var artwork: URL {
        let url = support.appendingPathComponent("Artwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

struct Track: Identifiable, Codable, Hashable {
    var id: UUID
    var fileName: String          // path relative to the Documents folder
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var kind: MediaKind
    var hasArtwork: Bool
    var lyrics: String?
    var isFavorite: Bool
    var addedAt: Date?

    var url: URL { Paths.documents.appendingPathComponent(fileName) }
    var artworkURL: URL { Paths.artwork.appendingPathComponent("\(id.uuidString).jpg") }
}

func formatTime(_ t: Double) -> String {
    guard t.isFinite, t >= 0 else { return "0:00" }
    let s = Int(t)
    let h = s / 3600
    let m = (s % 3600) / 60
    let sec = s % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
    return String(format: "%d:%02d", m, sec)
}
