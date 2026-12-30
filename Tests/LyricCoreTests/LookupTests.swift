import XCTest
@testable import LyricCore

final class LookupTests: XCTestCase {
    func testMatchesUnicodeAndArtistLists() {
        XCTAssertTrue(LyricLookup.matches(title: "風の停留所", artist: "アオ・ソラ", duration: 210,
            candidateTitle: "風の停留所", candidateArtists: ["アオ・ソラ", "Other"], candidateDuration: 210.25))
        XCTAssertTrue(LyricLookup.matches(title: "Song", artist: "Alice / Bob", duration: 180,
            candidateTitle: "song", candidateArtists: ["Alice", "Bob"], candidateDuration: 181))
    }
    func testRejectsDifferentRecordingOrArtist() {
        func match(_ title: String, _ artist: String, _ duration: Double) -> Bool {
            LyricLookup.matches(title: "Song", artist: "Alice", duration: 180,
                candidateTitle: title, candidateArtists: [artist], candidateDuration: duration)
        }
        XCTAssertFalse(match("Song (Live)", "Alice", 180))
        XCTAssertFalse(match("Song", "Alicia", 180))
        XCTAssertFalse(match("Song", "Alice", 200))
        XCTAssertFalse(match("Song", "Alice", 0))
        XCTAssertFalse(LyricLookup.matches(title: "Song", artist: "Alice / Bob", duration: 180,
            candidateTitle: "Song", candidateArtists: ["Alice", "Carol"], candidateDuration: 180))
    }
    func testRequiresTimedText() {
        XCTAssertTrue(LyricLookup.hasTimedText("[00:01.20]hello"))
        XCTAssertFalse(LyricLookup.hasTimedText("[00:01.20]\nplain text"))
        XCTAssertFalse(LyricLookup.hasTimedText("[ar:artist]\nplain text"))
        XCTAssertFalse(LyricLookup.hasTimedText("[00:00.00]作曲：甲\n[00:00.10]作词：乙"))
    }
}
