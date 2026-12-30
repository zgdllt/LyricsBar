import AppKit
import LyricCore

/// The helper is shipped inside the app. Subscribe once, without polling the player or streaming artwork.
@MainActor final class Player {
    private var stream: Process?
    private var reader: Task<Void, Never>?
    private let bundle = Bundle.main.bundleURL.appendingPathComponent("Contents")
    var onChange: (Playback?, Bool) -> Void = { _, _ in }
    var onControlFailure: () -> Void = {}

    private func process(_ arguments: [String]) -> Process {
        let job = Process()
        job.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        job.arguments = [bundle.appendingPathComponent("Resources/mediaremote-adapter.pl").path,
                         bundle.appendingPathComponent("Frameworks/MediaRemoteAdapter.framework").path] + arguments
        job.standardError = FileHandle.nullDevice
        job.standardInput = FileHandle.nullDevice
        return job
    }

    func start() {
        stop()
        let job = process(["stream", "--micros", "--no-artwork", "--no-diff", "--debounce=55"])
        let pipe = Pipe()
        job.standardOutput = pipe
        stream = job
        reader = Task { [weak self] in
            guard !Task.isCancelled else { return }
            defer { if job.isRunning { job.terminate() } }
            do {
                try job.run()
                for try await line in pipe.fileHandleForReading.bytes.lines {
                    guard !Task.isCancelled else { return }
                    guard let envelope = try? JSONDecoder().decode(Event.self, from: Data(line.utf8)) else { continue }
                    let track = envelope.payload.flatMap { Self.players.contains($0.bundleIdentifier) ? $0 : nil }
                    self?.onChange(track, false)
                }
            } catch { /* Report a closed stream in the same way as a failed launch. */ }
            guard !Task.isCancelled else { return }
            self?.onChange(nil, true)
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.start() }
        }
    }

    func stop() {
        reader?.cancel()
        if let stream, stream.isRunning { stream.terminate() }
        stream = nil
    }

    // Only send music app metadata for matching. Ignore browser tabs, podcasts and video players.
    private static let players: Set<String> = ["com.netease.163music", "com.apple.Music", "com.spotify.client",
                                               "com.tencent.QQMusicMac", "com.tidal.desktop"]
    private struct Event: Decodable {
        let payload: Playback?
        private enum CodingKeys: CodingKey { case payload }
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            payload = try? values.decode(Playback.self, forKey: .payload) // {} = no player
        }
    }

    enum Command: Int { case toggle = 2, next = 4, previous = 5 }
    func send(_ command: Command) {
        let job = process(["send", String(command.rawValue)])
        job.terminationHandler = { [weak self] job in
            if job.terminationStatus != 0 { Task { @MainActor in self?.onControlFailure() } }
        }
        do { try job.run() } catch { onControlFailure() }
    }
}
