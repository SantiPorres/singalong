import Foundation

struct LyricLine {
    let time: Double
    let text: String
}

struct Lyrics {
    let lines: [LyricLine]
    /// true when the source only had plain lyrics and timing was estimated.
    let approximate: Bool
}

/// Fetches lyrics from LRCLIB (https://lrclib.net), a free, keyless lyrics database.
final class LyricsService {
    private var cache: [Track: Lyrics?] = [:]
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.httpAdditionalHeaders = ["User-Agent": "Singalong/1.0 (macOS)"]
        return URLSession(configuration: cfg)
    }()

    private struct Record: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    func lyrics(for track: Track) async -> Lyrics? {
        if let cached = cache[track] { return cached }
        let result = await fetch(track)
        cache[track] = result
        return result
    }

    private func fetch(_ track: Track) async -> Lyrics? {
        let title = Self.cleanTitle(track.title)
        let artist = Self.primaryArtist(track.artist)

        // 1) Exact match endpoint.
        var getComps = URLComponents(string: "https://lrclib.net/api/get")!
        getComps.queryItems = [
            .init(name: "track_name", value: title),
            .init(name: "artist_name", value: artist),
        ]
        if !track.album.isEmpty { getComps.queryItems?.append(.init(name: "album_name", value: track.album)) }
        if track.duration > 0 { getComps.queryItems?.append(.init(name: "duration", value: String(Int(track.duration.rounded())))) }
        if let rec: Record = await request(getComps.url!), let l = build(rec, duration: track.duration), !l.approximate {
            return l
        }

        // 2) Search endpoint, prefer synced lyrics with a close duration.
        var searchComps = URLComponents(string: "https://lrclib.net/api/search")!
        searchComps.queryItems = [
            .init(name: "track_name", value: title),
            .init(name: "artist_name", value: artist),
        ]
        var records: [Record] = await request(searchComps.url!) ?? []
        if records.isEmpty {
            searchComps.queryItems = [.init(name: "q", value: "\(title) \(artist)")]
            records = await request(searchComps.url!) ?? []
        }
        func durationOK(_ r: Record) -> Bool {
            guard track.duration > 0, let d = r.duration else { return true }
            return abs(d - track.duration) <= 4
        }
        let ranked = records.filter { $0.syncedLyrics?.isEmpty == false && durationOK($0) }
            + records.filter { $0.syncedLyrics?.isEmpty == false && !durationOK($0) }
            + records.filter { $0.plainLyrics?.isEmpty == false }
        for r in ranked {
            if let l = build(r, duration: track.duration) { return l }
        }
        return nil
    }

    private func request<T: Decodable>(_ url: URL) async -> T? {
        do {
            let (data, resp) = try await session.data(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let dec = JSONDecoder()
            return try dec.decode(T.self, from: data)
        } catch {
            return nil
        }
    }

    private func build(_ r: Record, duration: Double) -> Lyrics? {
        if let synced = r.syncedLyrics, !synced.isEmpty {
            let lines = Self.parseLRC(synced)
            if !lines.isEmpty { return Lyrics(lines: lines, approximate: false) }
        }
        if let plain = r.plainLyrics, !plain.isEmpty, duration > 0 {
            let texts = plain.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard !texts.isEmpty else { return nil }
            // Spread lines evenly between ~8% and ~95% of the song.
            let start = duration * 0.08, end = duration * 0.95
            let step = (end - start) / Double(texts.count)
            let lines = texts.enumerated().map { LyricLine(time: start + Double($0.offset) * step, text: $0.element) }
            return Lyrics(lines: lines, approximate: true)
        }
        return nil
    }

    static func parseLRC(_ lrc: String) -> [LyricLine] {
        let regex = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:[.:]\d+)?)\]"#)
        var out: [LyricLine] = []
        for rawLine in lrc.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length).trimmingCharacters(in: .whitespaces)
            for m in matches {
                let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                out.append(LyricLine(time: min * 60 + sec, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    /// Removes YouTube-style noise like "(Official Video)" or "[Lyrics]".
    static func cleanTitle(_ title: String) -> String {
        let noise = #"\s*[\(\[][^\)\]]*(official|video|audio|lyric|letra|visualizer|remaster|hd|4k|mv)[^\)\]]*[\)\]]"#
        let cleaned = title.replacingOccurrences(of: noise, with: "", options: [.regularExpression, .caseInsensitive])
        return cleaned.trimmingCharacters(in: .whitespaces)
    }

    static func primaryArtist(_ artist: String) -> String {
        // YouTube Music joins artists with " & " or ", "; LRCLIB usually matches the first.
        let separators = [" & ", ", ", " feat. ", " ft. ", " x "]
        var a = artist
        for s in separators {
            if let r = a.range(of: s, options: .caseInsensitive) { a = String(a[..<r.lowerBound]) }
        }
        return a.trimmingCharacters(in: .whitespaces)
    }
}
