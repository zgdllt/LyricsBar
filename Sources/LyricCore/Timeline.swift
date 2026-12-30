import Foundation

/// Timed LRC lines sorted by playback time. Empty text marks an interlude.
public struct LyricTimeline: Sendable {
    public struct Line: Sendable, Equatable {
        public let time: TimeInterval
        public let text: String

        public init(time: TimeInterval, text: String) {
            self.time = time
            self.text = text
        }
    }

    public let lines: [Line]

    public init(lrc: String) {
        var entries: [Int64: String] = [:]
        var offset: Int64 = 0

        for rawLine in lrc.split(whereSeparator: \.isNewline) {
            var remainder = Self.trim(rawLine)[...]
            var timestamps: [Int64] = []

            while remainder.first == "[", let close = remainder.firstIndex(of: "]") {
                let tag = Self.trim(remainder.dropFirst().prefix(upTo: close))
                if let time = Self.milliseconds(tag) {
                    timestamps.append(time)
                } else if let (key, value) = Self.labelAndValue(tag), Self.metadata.contains(key) {
                    if key == "offset", let validOffset = Int64(value) { offset = validOffset }
                } else if !tag.contains(":") || !tag.utf8.allSatisfy({ (48...57).contains($0) || $0 == 58 || $0 == 46 }) {
                    // A bracketed lyric such as [Chorus] starts the text.
                    break
                }
                remainder = Self.trim(remainder.suffix(from: remainder.index(after: close)))[...]
            }

            guard !timestamps.isEmpty else { continue }
            let text = Self.trim(remainder.replacingOccurrences(
                of: Self.wordTime, with: "", options: .regularExpression
            ))
            guard !Self.isCredit(text) else { continue }

            // Keep the first nonempty line in source order at each timestamp.
            for time in timestamps where entries[time, default: ""].isEmpty {
                entries[time] = text
            }
        }

        // A positive offset displays every line earlier, even before zero.
        lines = entries.sorted { $0.key < $1.key }.map { time, text in
            Line(time: (Double(time) - Double(offset)) / 1_000, text: text)
        }
    }

    /// The latest line at or before `time`, or nil before the first line.
    public func index(at time: TimeInterval) -> Int? {
        guard !time.isNaN else { return nil }
        var low = 0
        var high = lines.count
        while low < high {
            let middle = low + (high - low) / 2
            if lines[middle].time <= time {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low == 0 ? nil : low - 1
    }
}

private extension LyricTimeline {
    static let edgeWhitespace = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}"))
    static let clockPattern = #"[0-9]{1,9}:[0-5]?[0-9](?:[.:][0-9]{1,3})?"#
    static let wordTime = "<\\s*\(clockPattern)\\s*>"

    static let metadata: Set<String> = [
        "ti", "ar", "al", "au", "by", "re", "ve", "length", "offset", "la",
        "title", "artist", "album", "author", "language"
    ]

    static let creditRoles: Set<String> = [
        "作词", "作詞", "填词", "填詞", "作曲", "谱曲", "譜曲", "词曲", "詞曲", "词", "曲",
        "编曲", "編曲", "制作人", "製作人", "制作", "製作", "监制", "監製", "演唱", "原唱",
        "录音", "錄音", "混音", "母带", "母帶", "和声", "和聲", "出品", "发行", "發行",
        "編曲者", "作詞者", "作曲者", "プロデューサー", "歌唱",
        "lyrics", "lyricist", "music", "composer", "composed", "arranged", "arranger",
        "arrangement", "written", "songwriter", "produced", "producer", "production", "vocals",
        "vocal", "performed", "mixed", "mixing", "mastered", "mastering", "recorded",
        "recording engineer", "guitar", "bass", "drums", "piano", "copyright"
    ]

    static func trim(_ value: some StringProtocol) -> String {
        value.trimmingCharacters(in: edgeWhitespace)
    }

    static func milliseconds(_ tag: String) -> Int64? {
        guard tag.range(of: "^\(clockPattern)$", options: .regularExpression) != nil else { return nil }
        let parts = tag.split { $0 == ":" || $0 == "." }
        guard let minutes = Int64(parts[0]), let seconds = Int64(parts[1]) else { return nil }
        let fraction = parts.count == 3 ? String(parts[2]).padding(toLength: 3, withPad: "0", startingAt: 0) : "0"
        return minutes * 60_000 + seconds * 1_000 + (Int64(fraction) ?? 0)
    }

    static func labelAndValue(_ text: String) -> (String, String)? {
        guard let colon = text.firstIndex(where: { $0 == ":" || $0 == "：" }) else { return nil }
        return (trim(text[..<colon]).lowercased(), trim(text[text.index(after: colon)...]))
    }

    static func isCredit(_ text: String) -> Bool {
        guard var (label, _) = labelAndValue(text) else { return false }
        if label.hasSuffix(" by") { label.removeLast(3) }
        let separator = #"\s+and\s+|[/&+、,，]"#
        let roles = label.replacingOccurrences(of: separator, with: "|", options: .regularExpression)
            .components(separatedBy: "|")
        return roles.allSatisfy { creditRoles.contains(trim($0)) }
    }
}
