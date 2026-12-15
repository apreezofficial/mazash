import XCTest
@testable import Mazash

final class VerseMatcherTests: XCTestCase {
    private var matcher: VerseMatcher!

    override func setUp() {
        super.setUp()
        matcher = VerseMatcher(verses: VerseCorpus.loadBundledVerses(bundle: Bundle(for: IdentifiedVerse.self)))
    }

    func testDirectReferenceMatch() {
        let matches = matcher.match("John 3:16")
        XCTAssertEqual(matches.first?.verse.id, "john-3-16")
        XCTAssertGreaterThanOrEqual(matches.first?.confidence ?? 0, 0.95)
    }

    func testAbbreviatedReferenceMatch() {
        let matches = matcher.match("Phil 4 13")
        XCTAssertEqual(matches.first?.verse.id, "phil-4-13")
    }

    func testModernSpokenPhraseMatchesKJV() {
        let matches = matcher.match("I can do all things through Christ who strengthens me")
        XCTAssertEqual(matches.first?.verse.id, "phil-4-13")
        XCTAssertTrue(matcher.shouldAutoLock(matches.first!, spokenText: "I can do all things through Christ who strengthens me"))
    }

    func testPartialSpokenPhraseMatchesPsalm23() {
        let matches = matcher.match("The Lord is my shepherd I shall not want")
        XCTAssertEqual(matches.first?.verse.id, "ps-23-1")
        XCTAssertGreaterThan(matches.first?.confidence ?? 0, 0.75)
    }

    func testFuzzySpeechRecognitionTypoStillMatches() {
        let matches = matcher.match("The Lord is my shepard I shall not want")
        XCTAssertEqual(matches.first?.verse.id, "ps-23-1")
    }

    func testMazashStatsStreakCalculation() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date.now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: today)!

        XCTAssertEqual(MazashStats.currentStreak([today, yesterday, twoDaysAgo], calendar: calendar, now: today), 3)
        XCTAssertEqual(MazashStats.dailyCounts([today, today, yesterday], days: 7, calendar: calendar, now: today).last?.count, 2)
    }
}
