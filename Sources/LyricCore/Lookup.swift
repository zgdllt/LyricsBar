import Foundation

/// Looks up synchronized lyric text using public services.
public enum LyricLookup {
    private static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return "LyricsBar/\(version) (https://github.com/zgdllt/LyricsBar)"
    }()

    public static func fetch(title: String, artist: String, duration: TimeInterval) async throws -> String? {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var failures: [Error] = []
        for provider in [netease, lrclib] {
            try Task.checkCancellation()
            do {
                if let lyrics = try await provider(title, artist, duration) { return lyrics }
            } catch {
                if Task.isCancelled || error is CancellationError { throw CancellationError() }
                failures.append(error)
            }
        }
        if failures.count == 2 { throw failures[0] }
        return nil
    }

    private static func get(_ url: URL, referer: Bool = false) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if referer { request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer") }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private static func url(_ base: String, _ items: [URLQueryItem]) -> URL {
        var components = URLComponents(string: base)!
        components.queryItems = items
        return components.url!
    }

    private struct NetSearch: Decodable {
        struct Result: Decodable { let songs: [Song]? }
        struct Song: Decodable {
            struct Artist: Decodable { let name: String }
            let id: Int64
            let name: String
            let artists: [Artist]
            let duration: Double
        }
        let result: Result?
    }
    private struct NetLyric: Decodable {
        struct Text: Decodable { let lyric: String? }
        let lrc: Text?
    }
    private struct LRCSong: Decodable {
        let trackName: String
        let artistName: String
        let duration: Double
        let syncedLyrics: String?
    }

    private static func netease(_ title: String, _ artist: String, _ duration: TimeInterval) async throws -> String? {
        let search = url("https://music.163.com/api/search/get/web", [
            URLQueryItem(name: "s", value: "\(title) \(artist)"), URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "5"), URLQueryItem(name: "offset", value: "0")
        ])
        let response = try JSONDecoder().decode(NetSearch.self, from: await get(search, referer: true))
        let songs = (response.result?.songs ?? []).filter {
            matches(title: title, artist: artist, duration: duration, candidateTitle: $0.name,
                    candidateArtists: $0.artists.map(\.name), candidateDuration: $0.duration / 1000)
        }.sorted { abs($0.duration / 1000 - duration) < abs($1.duration / 1000 - duration) }
        var lastError: Error?
        var completed = false
        for song in songs {
            try Task.checkCancellation()
            do {
                let endpoint = url("https://music.163.com/api/song/lyric", [
                    URLQueryItem(name: "id", value: String(song.id)), URLQueryItem(name: "lv", value: "-1"),
                    URLQueryItem(name: "tv", value: "-1")
                ])
                let response = try JSONDecoder().decode(NetLyric.self, from: await get(endpoint, referer: true))
                completed = true
                if let lyric = response.lrc?.lyric, hasTimedText(lyric) { return lyric }
            } catch {
                if Task.isCancelled || error is CancellationError { throw CancellationError() }
                lastError = error
            }
        }
        if !completed, let lastError { throw lastError }
        return nil
    }

    private static func lrclib(_ title: String, _ artist: String, _ duration: TimeInterval) async throws -> String? {
        let endpoint = url("https://lrclib.net/api/search", [URLQueryItem(name: "track_name", value: title),
                                                          URLQueryItem(name: "artist_name", value: artist)])
        let songs = try JSONDecoder().decode([LRCSong].self, from: await get(endpoint))
        return songs.filter {
            matches(title: title, artist: artist, duration: duration, candidateTitle: $0.trackName,
                    candidateArtists: [$0.artistName], candidateDuration: $0.duration)
        }.sorted { abs($0.duration - duration) < abs($1.duration - duration) }
            .compactMap(\.syncedLyrics).first(where: hasTimedText)
    }

    // Deliberately preserve words such as live, remix and instrumental: they identify different recordings.
    static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }
    static func matches(title: String, artist: String, duration: TimeInterval, candidateTitle: String,
                        candidateArtists: [String], candidateDuration: TimeInterval) -> Bool {
        guard !normalized(title).isEmpty, normalized(title) == normalized(candidateTitle),
              duration.isFinite, candidateDuration.isFinite, duration > 0, candidateDuration > 0,
              abs(duration - candidateDuration) <= min(12, max(5, duration * 0.03)) else { return false }
        func parts(_ s: String) -> Set<String> {
            let separators = CharacterSet(charactersIn: ",，、/&;；+＆")
            return Set(s.components(separatedBy: separators).map(normalized).filter { !$0.isEmpty })
        }
        let wanted = parts(artist)
        let actual = candidateArtists.reduce(into: Set<String>()) { $0.formUnion(parts($1)) }
        return !wanted.isEmpty && !actual.isEmpty && (wanted.isSubset(of: actual) || actual.isSubset(of: wanted))
    }
    static func hasTimedText(_ value: String) -> Bool {
        LyricTimeline(lrc: value).lines.contains { !$0.text.isEmpty }
    }
}
