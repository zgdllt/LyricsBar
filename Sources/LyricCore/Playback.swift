import Foundation

/// System timestamps describe the last transport change, not the time we read the event.
public struct Playback: Decodable, Equatable {
    public let bundleIdentifier: String
    public let title: String
    public let artist: String?
    public let playing: Bool
    private let playbackRate: Double?
    private let durationMicros: Double?
    private let elapsedTimeMicros: Double?
    private let timestampEpochMicros: Double?

    public var duration: Double { max(0, (durationMicros ?? 0) / 1e6) }
    public var speed: Double { playing ? (playbackRate.flatMap { $0 > 0 ? $0 : nil } ?? 1) : 0 }
    public var hasClock: Bool { elapsedTimeMicros != nil && (!playing || timestampEpochMicros != nil) }

    public func position(at date: Date = Date()) -> Double {
        let elapsed = (elapsedTimeMicros ?? 0) / 1e6
        let drift = timestampEpochMicros.map { max(0, date.timeIntervalSince1970 - $0 / 1e6) } ?? 0
        let value = max(0, elapsed + drift * speed)
        return duration > 0 ? min(duration, value) : value
    }

    public init(previewAt start: Date, elapsed: Double, playing: Bool, duration: Double) {
        bundleIdentifier = "preview"
        title = "风过站台"
        artist = "LyricsBar · 动效预览"
        self.playing = playing
        playbackRate = 1
        durationMicros = duration * 1e6
        elapsedTimeMicros = elapsed * 1e6
        timestampEpochMicros = start.timeIntervalSince1970 * 1e6
    }
}
