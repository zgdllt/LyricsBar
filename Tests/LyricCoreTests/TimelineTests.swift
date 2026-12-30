import XCTest
import LyricCore

final class TimelineTests: XCTestCase {
    func testTimestampFormatsAndOriginalSpacing() {
        let source = "\u{FEFF}[ti:Fixture]\r\n[00:02.5]  星の　灯り\r[ 00:01 ]城市  亮了\n" +
            "[00:03.125]Café 雨\n[01:05:50][Chorus] Go\n[123:45.678]long"
        XCTAssertEqual(LyricTimeline(lrc: source).lines, [
            .init(time: 1, text: "城市  亮了"),
            .init(time: 2.5, text: "星の　灯り"),
            .init(time: 3.125, text: "Café 雨"),
            .init(time: 65.5, text: "[Chorus] Go"),
            .init(time: 7_425.678, text: "long")
        ])
    }

    func testRepeatedTimestampsKeepFirstNonemptyTextAndStandaloneInterludes() {
        let source = """
        [00:00.100]
        [00:03][00:00.1][00:03]原文
        [00:00.10][00:03]translation
        [00:02]
        [00:03]
        """
        XCTAssertEqual(LyricTimeline(lrc: source).lines, [
            .init(time: 0.1, text: "原文"), .init(time: 2, text: ""), .init(time: 3, text: "原文")
        ])
    }

    func testOffsetAppliesToWholeTimelineAndLastValidTagWins() {
        let source = """
        [offset:-50]
        [00:00.25]early
        [offset：+500]
        [offset:invalid]
        [00:04]later
        """
        XCTAssertEqual(LyricTimeline(lrc: source).lines.map(\.time), [-0.25, 3.5])
        XCTAssertEqual(LyricTimeline(lrc: "[offset:-250]\n[00:01]late").lines.map(\.time), [1.25])
    }

    func testOnlyTimestampShapedWordTagsAreRemoved() {
        let source = """
        [00:01]<00:01.00>Hello <00:01:20>世界<00:01.500>
        [00:02]< 00:02 >
        [00:03]<echo> a < b > c [00:04]
        """
        XCTAssertEqual(LyricTimeline(lrc: source).lines.map(\.text), ["Hello 世界", "", "<echo> a < b > c [00:04]"])
    }

    func testCreditsRequireExplicitLabels() {
        let source = """
        [00:01][00:02]制作人：甲
        [00:03]作詞 / 作曲：乙
        [00:04]編曲: 丙
        [00:05]Lyrics and Music by: Person
        [00:06]Written & Produced by: Person
        [00:07]Recording Engineer: Person
        [00:08]作曲家的窗前：灯还亮着
        [00:09]Music by moonlight
        [00:10]我说作词：也可以很自由
        [00:11]制作人 也会难过
        """
        XCTAssertEqual(LyricTimeline(lrc: source).lines.map(\.text), [
            "作曲家的窗前：灯还亮着", "Music by moonlight", "我说作词：也可以很自由", "制作人 也会难过"
        ])
    }

    func testUntimedAndBrokenInputDoesNotBecomeLyrics() {
        let source = "[artist:Someone]\nuntimed\n[00:60]bad seconds\n[00:02.5\n[00:99][00:03]valid"
        XCTAssertEqual(LyricTimeline(lrc: source).lines, [.init(time: 3, text: "valid")])
        XCTAssertTrue(LyricTimeline(lrc: " \t").lines.isEmpty)
    }

    func testLookupAcrossBoundariesAndBackwardSeeks() {
        let timeline = LyricTimeline(lrc: "[00:05]end\n[00:01.5]start\n[00:02]")
        XCTAssertNil(timeline.index(at: 1.49))
        XCTAssertEqual(timeline.index(at: 1.5), 0)
        XCTAssertEqual(timeline.index(at: 2), 1)
        XCTAssertEqual(timeline.index(at: 20), 2)
        XCTAssertEqual(timeline.index(at: 1.9), 0)
        XCTAssertNil(timeline.index(at: .nan))
        XCTAssertNil(LyricTimeline(lrc: "").index(at: 0))
    }
}
