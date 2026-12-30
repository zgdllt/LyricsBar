import XCTest
import LyricCore

final class PlaybackTests: XCTestCase {
    private func fixture(playing: Bool, rate: Double = 1, elapsed: Int = 1250000) throws -> Playback {
        let json = """
        {"bundleIdentifier":"com.netease.163music","title":"test","artist":"test",
         "playing":\(playing),"playbackRate":\(rate),"durationMicros":180000000,
         "elapsedTimeMicros":\(elapsed),"timestampEpochMicros":1700000000000000}
        """
        return try JSONDecoder().decode(Playback.self, from: Data(json.utf8))
    }
    func testRateEpochAndCap() throws {
        let item = try fixture(playing: true, rate: 1.5)
        XCTAssertTrue(item.hasClock)
        XCTAssertEqual(item.position(at: Date(timeIntervalSince1970: 1700000002)), 4.25)
        XCTAssertEqual(item.position(at: Date(timeIntervalSince1970: 1700000600)), 180)
        XCTAssertEqual(item.position(at: Date(timeIntervalSince1970: 1699999999)), 1.25)
    }
    func testPauseAndBackwardSeek() throws {
        let timeline = LyricTimeline(lrc: "[00:01]first\n[00:02]second\n[00:03]third")
        let now = Date(timeIntervalSince1970: 1700000010)
        let pause = try fixture(playing: false, elapsed: 2900000)
        XCTAssertEqual(timeline.index(at: pause.position(at: now)), 1)
        let seek = try fixture(playing: false, elapsed: 1100000)
        XCTAssertEqual(timeline.index(at: seek.position(at: now)), 0)
    }
}
