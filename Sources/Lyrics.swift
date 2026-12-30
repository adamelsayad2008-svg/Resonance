import Foundation

struct LyricLine: Identifiable {
    let id = UUID()
    let time: Double?      // nil for plain, unsynced lyrics
    let text: String
}

enum LyricsLoader {
    /// Looks for a .lrc file next to the song (same name), then for lyrics embedded in the file tags.
    static func load(for track: Track) -> [LyricLine] {
        let sidecar = track.url.deletingPathExtension().appendingPathExtension("lrc")
        if let text = readText(sidecar) {
            let lines = parse(text)
            if !lines.isEmpty { return lines }
        }
        if let text = track.lyrics, !text.isEmpty {
            return parse(text)
        }
        return []
    }

    private static func readText(_ url: URL) -> String? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        var encoding = String.Encoding.utf8
        if let s = try? String(contentsOf: url, usedEncoding: &encoding) { return s }
        return try? String(contentsOf: url, encoding: .isoLatin1)
    }

    static func parse(_ text: String) -> [LyricLine] {
        guard let regex = try? NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#) else {
            return []
        }
        var result: [LyricLine] = []
        var anyTimed = false

        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let ns = line as NSString
            let full = NSRange(location: 0, length: ns.length)
            let matches = regex.matches(in: line, range: full)

            if matches.isEmpty {
                // Skip tag lines such as [ar:Artist] or [ti:Title]
                if line.hasPrefix("["), line.hasSuffix("]"), line.contains(":") { continue }
                result.append(LyricLine(time: nil, text: line))
                continue
            }

            anyTimed = true
            var content = regex.stringByReplacingMatches(in: line, range: full, withTemplate: "")
            content = content.trimmingCharacters(in: .whitespaces)
            if content.isEmpty { content = "♪" }
            for m in matches {
                let minutes = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let secText = ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")
                let seconds = Double(secText) ?? 0
                result.append(LyricLine(time: minutes * 60 + seconds, text: content))
            }
        }

        if anyTimed {
            return result
                .filter { $0.time != nil }
                .sorted { ($0.time ?? 0) < ($1.time ?? 0) }
        }
        return result
    }
}
