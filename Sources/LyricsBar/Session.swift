import AppKit
import Combine
import CryptoKit
import LyricCore
import UniformTypeIdentifiers

@MainActor final class Session: ObservableObject {
    struct Song: Equatable {
        let title, artist: String
        let seconds: Int
        init(_ item: Playback) {
            title = item.title
            artist = item.artist ?? ""
            seconds = Int(item.duration.rounded())
        }
        var key: String {
            let bytes = SHA256.hash(data: Data("\(title)\0\(artist)\0\(seconds)".utf8))
            return bytes.map { String(format: "%02x", $0) }.joined()
        }
        var localFile: URL {
            URL.applicationSupportDirectory.appending(path: "LyricsBar/\(key).lrc")
        }
    }
    enum Source: String {
        case searching = "正在匹配歌词…", online = "同步歌词", local = "本地歌词", missing = "未找到匹配的同步歌词"
        case failed = "歌词服务暂时不可用", offline = "已关闭在线匹配", preview = "动效预览"
    }
    let player = Player()
    private var live: Playback?
    @Published private(set) var item: Playback?
    @Published private(set) var timeline = LyricTimeline(lrc: "")
    @Published private(set) var index: Int?
    @Published private(set) var source = Source.searching
    @Published private(set) var disconnected = false
    @Published private(set) var offset = 0.0
    @Published var error: String?
    @Published var online = UserDefaults.standard.object(forKey: "online") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(online, forKey: "online")
            if !preview { reload() }
        }
    }
    var preview: Bool { item?.bundleIdentifier == "preview" }
    var song: Song? { item.map(Song.init) }
    var lines: [LyricTimeline.Line] { timeline.lines }
    var title: String { item?.title ?? "LyricsBar" }
    var message: String {
        if let error { return error }
        if disconnected && !preview { return "正在重新连接播放器…" }
        guard let item else { return "在网易云音乐中播放一首歌" }
        if !item.hasClock { return "播放器未提供进度" }
        return source.rawValue
    }
    var current: String {
        guard let index, lines.indices.contains(index) else { return title }
        return lines[index].text.isEmpty ? "·  ·  ·" : lines[index].text
    }
    var interval: Range<Double>? {
        guard let i = index, lines.indices.contains(i) else { return nil }
        let start = lines[i].time - offset
        let end = i + 1 < lines.count ? lines[i+1].time - offset : (item?.duration ?? 0)
        return end > start ? start..<end : nil
    }
    private var lookup: Task<Void, Never>?
    private var wake: Timer?
    private let cache = NSCache<NSString, NSString>()
    private static let demo = LyricTimeline(lrc: """
    [00:00.00]风把站台吹成海岸
    [00:02.50]末班车慢慢靠岸
    [00:05.00]你从车窗里抬起头
    [00:07.50]星光就落在我肩上
    [00:10.00]我们走过安静的桥
    [00:12.50]听城市轻轻换气
    """)

    init() {
        cache.countLimit = 40
        player.onChange = { [weak self] item, failed in
            guard let self else { return }
            self.disconnected = failed
            self.live = item
            if !self.preview { self.receive(item) }
        }
        player.onControlFailure = { [weak self] in self?.error = "播放器没有响应，请重试" }
    }

    private func receive(_ next: Playback?) {
        let old = song
        item = next
        error = nil
        if old != song {
            offset = song.map { UserDefaults.standard.double(forKey: "offset." + $0.key) } ?? 0
            reload()
        } else { sync() }
    }

    func reload(force: Bool = false) {
        lookup?.cancel()
        error = nil
        if preview { apply(Self.demo, .preview); return }
        apply(LyricTimeline(lrc: ""), .searching)
        guard let song else { return }
        if let text = try? String(contentsOf: song.localFile, encoding: .utf8) {
            apply(LyricTimeline(lrc: text), .local)
            return
        }
        guard online else { source = .offline; return }
        let key = song.key as NSString
        if !force, let text = cache.object(forKey: key) {
            apply(LyricTimeline(lrc: text as String), .online)
            return
        }
        lookup = Task { [weak self] in
            do {
                // Skip transient metadata while the player is switching tracks.
                try await Task.sleep(for: .milliseconds(180))
                let result = try await LyricLookup.fetch(title: song.title, artist: song.artist, duration: Double(song.seconds))
                guard let self, !Task.isCancelled, self.song == song else { return }
                if let text = result {
                    let parsed = LyricTimeline(lrc: text)
                    if parsed.lines.contains(where: { !$0.text.isEmpty }) {
                        self.cache.setObject(text as NSString, forKey: key)
                        self.apply(parsed, .online)
                        return
                    }
                }
                self.source = .missing
            } catch {
                if !Task.isCancelled { self?.source = .failed }
            }
        }
    }

    private func apply(_ timeline: LyricTimeline, _ source: Source) {
        self.timeline = timeline
        self.source = source
        sync()
    }

    // Wake only for an actual cue. Start the movement just before the timestamp so
    // that the incoming baseline crosses into focus as the line starts.
    private func sync() {
        wake?.invalidate()
        guard let item, item.hasClock else { index = nil; return }
        let position = item.position()
        let lead = !item.playing || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.0 : 0.145 * item.speed
        let t = position + offset + lead
        let i = timeline.index(at: t)
        if index != i { index = i }
        guard item.speed > 0 else { return }
        let next = (i ?? -1) + 1
        let deadline: Double
        if next < lines.count { deadline = lines[next].time - offset - lead }
        else if preview { deadline = item.duration }
        else { return }
        guard item.duration <= 0 || deadline <= item.duration else { return }
        let timer = Timer(timeInterval: max(0.005, (deadline - position) / item.speed), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self, self.preview, let item = self.item, item.position() >= item.duration - 0.001 {
                    self.runPreview(at: 0)
                } else { self?.sync() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        wake = timer
    }

    func setOffset(_ value: Double) {
        guard let song else { return }
        offset = min(10, max(-10, (value * 10).rounded() / 10))
        if !preview { UserDefaults.standard.set(offset, forKey: "offset." + song.key) }
        sync()
    }

    func togglePreview() {
        if preview { receive(live) } else { runPreview(at: 0) }
    }
    private func runPreview(at time: Double, playing: Bool = true) {
        receive(Playback(previewAt: Date(), elapsed: time, playing: playing, duration: 15))
    }
    func send(_ command: Player.Command) {
        guard let item else { return }
        if !preview { player.send(command); return }
        switch command {
        case .toggle: runPreview(at: item.position(), playing: !item.playing)
        case .next, .previous:
            let i = ((index ?? 0) + (command == .next ? 1 : -1) + lines.count) % lines.count
            runPreview(at: lines[i].time, playing: item.playing)
        }
    }

    func importLyrics() {
        guard let song, !preview else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "lrc") ?? .plainText, .plainText]
        panel.prompt = "为这首歌导入"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, self.song == song else { return }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard LyricTimeline(lrc: text).lines.contains(where: { !$0.text.isEmpty }) else {
                error = "文件中没有带时间的歌词"; return
            }
            try FileManager.default.createDirectory(at: song.localFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: song.localFile, atomically: true, encoding: .utf8)
            reload()
        } catch { self.error = "导入失败，请选择 UTF-8 编码的 LRC 文件" }
    }
    func removeLyrics() {
        guard let song, source == .local else { return }
        do { try FileManager.default.removeItem(at: song.localFile); reload() }
        catch { self.error = "无法移除导入的副本" }
    }
}
