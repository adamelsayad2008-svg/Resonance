import Foundation
import AVFoundation
import UIKit

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var tracks: [Track] = []
    @Published private(set) var isBusy = false

    nonisolated static let audioExts: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "caf"]
    nonisolated static let videoExts: Set<String> = ["mp4", "m4v", "mov"]
    nonisolated static let importExts: Set<String> = audioExts.union(videoExts).union(["lrc"])

    private let dbURL = Paths.support.appendingPathComponent("library.json")
    private var scanning = false
    private var rescanRequested = false

    init() {
        load()
        Task { await scan() }
    }

    var audio: [Track] { tracks.filter { $0.kind == .audio } }
    var videos: [Track] { tracks.filter { $0.kind == .video } }

    /// Looks up tracks by id, in the given order, skipping ones that no longer exist.
    func tracks(for ids: [UUID]) -> [Track] {
        var byID: [UUID: Track] = [:]
        for t in tracks { byID[t.id] = t }
        return ids.compactMap { byID[$0] }
    }

    // MARK: persistence

    private func load() {
        guard let data = try? Data(contentsOf: dbURL),
              let decoded = try? JSONDecoder().decode([Track].self, from: data) else { return }
        tracks = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(tracks) {
            try? data.write(to: dbURL, options: .atomic)
        }
    }

    // MARK: import

    @discardableResult
    func importFiles(_ urls: [URL]) async -> Int {
        isBusy = true
        var copied = 0
        let docs = Paths.documents.standardizedFileURL.path
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            // Files already inside our Documents folder are picked up by the scan.
            if url.standardizedFileURL.path.hasPrefix(docs) { continue }

            let ext = url.pathExtension.lowercased()
            guard Self.importExts.contains(ext) else { continue }

            let name = url.lastPathComponent
            let base = url.deletingPathExtension().lastPathComponent
            let source = url
            let destination: URL? = await Task.detached(priority: .userInitiated) { () -> URL? in
                let fm = FileManager.default
                var dest = Paths.documents.appendingPathComponent(name)
                if fm.fileExists(atPath: dest.path) {
                    let a = (try? fm.attributesOfItem(atPath: source.path))?[.size] as? NSNumber
                    let b = (try? fm.attributesOfItem(atPath: dest.path))?[.size] as? NSNumber
                    if a != nil, a == b { return nil }      // same file already imported
                    var n = 1
                    while fm.fileExists(atPath: dest.path) {
                        dest = Paths.documents.appendingPathComponent("\(base) \(n).\(ext)")
                        n += 1
                    }
                }
                do {
                    try fm.copyItem(at: source, to: dest)
                    return dest
                } catch {
                    return nil
                }
            }.value
            if destination != nil { copied += 1 }
        }
        await scan()
        isBusy = false
        return copied
    }

    // MARK: scanning

    func scan() async {
        if scanning {
            rescanRequested = true
            return
        }
        scanning = true
        repeat {
            rescanRequested = false
            await performScan()
        } while rescanRequested
        scanning = false
    }

    private func performScan() async {
        let found = Self.listMedia(in: Paths.documents)
        let foundSet = Set(found)

        // Drop tracks whose files disappeared
        let kept = tracks.filter { foundSet.contains($0.fileName) }
        if kept.count != tracks.count { tracks = kept }

        let known = Set(tracks.map { $0.fileName })
        let newOnes = found.filter { !known.contains($0) }
        if newOnes.isEmpty { return }

        isBusy = true
        for rel in newOnes {
            let track = await Self.makeTrack(rel: rel)
            tracks.append(track)
        }
        tracks.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        save()
        isBusy = false
    }

    nonisolated private static func listMedia(in root: URL) -> [String] {
        let fm = FileManager.default
        let rootPath = root.standardizedFileURL.path
        var result: [String] = []
        guard let enumerator = fm.enumerator(at: root,
                                             includingPropertiesForKeys: [.isRegularFileKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return result
        }
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            guard audioExts.contains(ext) || videoExts.contains(ext) else { continue }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(rootPath) else { continue }
            result.append(String(path.dropFirst(rootPath.count + 1)))
        }
        return result
    }

    nonisolated private static func makeTrack(rel: String) async -> Track {
        let url = Paths.documents.appendingPathComponent(rel)
        let ext = url.pathExtension.lowercased()
        let kind: MediaKind = videoExts.contains(ext) ? .video : .audio
        let id = UUID()

        var title = url.deletingPathExtension().lastPathComponent
        var artist = kind == .audio ? "Unknown Artist" : ""
        var album = kind == .audio ? "Unknown Album" : ""
        var lyrics: String?
        var artData: Data?

        let asset = AVURLAsset(url: url)
        var duration: Double = 0
        if let d = try? await asset.load(.duration).seconds, d.isFinite { duration = d }

        if let common = try? await asset.load(.commonMetadata) {
            for item in common {
                guard let key = item.commonKey else { continue }
                switch key {
                case .commonKeyTitle:
                    if let s = try? await item.load(.stringValue), !s.isEmpty { title = s }
                case .commonKeyArtist:
                    if let s = try? await item.load(.stringValue), !s.isEmpty { artist = s }
                case .commonKeyAlbumName:
                    if let s = try? await item.load(.stringValue), !s.isEmpty { album = s }
                case .commonKeyArtwork:
                    if artData == nil { artData = try? await item.load(.dataValue) }
                default:
                    break
                }
            }
        }

        if kind == .audio, let all = try? await asset.load(.metadata) {
            for item in all where item.identifier == .id3MetadataUnsynchronizedLyric
                || item.identifier == .iTunesMetadataLyrics {
                if let s = try? await item.load(.stringValue), !s.isEmpty {
                    lyrics = s
                    break
                }
            }
        }

        let artworkURL = Paths.artwork.appendingPathComponent("\(id.uuidString).jpg")
        var hasArt = false
        if let data = artData, let img = UIImage(data: data), let jpeg = img.jpegData(compressionQuality: 0.85) {
            hasArt = (try? jpeg.write(to: artworkURL)) != nil
        }

        if kind == .video && !hasArt {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 640, height: 640)
            let time = CMTime(seconds: min(1.0, max(duration / 2, 0)), preferredTimescale: 600)
            if let result = try? await generator.image(at: time),
               let jpeg = UIImage(cgImage: result.image).jpegData(compressionQuality: 0.8) {
                hasArt = (try? jpeg.write(to: artworkURL)) != nil
            }
        }

        return Track(id: id, fileName: rel, title: title, artist: artist, album: album,
                     duration: duration, kind: kind, hasArtwork: hasArt, lyrics: lyrics, isFavorite: false, addedAt: Date())
    }

    // MARK: editing

    func toggleFavorite(_ track: Track) {
        guard let i = tracks.firstIndex(where: { $0.id == track.id }) else { return }
        tracks[i].isFavorite.toggle()
        save()
    }

    func delete(_ track: Track) {
        let fm = FileManager.default
        try? fm.removeItem(at: track.url)
        try? fm.removeItem(at: track.url.deletingPathExtension().appendingPathExtension("lrc"))
        try? fm.removeItem(at: track.artworkURL)
        tracks.removeAll { $0.id == track.id }
        save()
    }
}
