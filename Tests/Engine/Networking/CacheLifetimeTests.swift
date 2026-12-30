import Foundation
import Testing

@testable import Engine

@Suite struct CacheLifetimeTests {
    // Wed, 21 Oct 2015 07:28:00 GMT
    private static let now: Date = Date(timeIntervalSince1970: 1_445_412_480)
    private static let sent: String = "Wed, 21 Oct 2015 07:28:00 GMT"
    private static let later: String = "Wed, 21 Oct 2015 07:38:00 GMT"

    private func secondsLeft(_ headers: [String: String]) -> Double? {
        return CacheLifetime.end(for: headers, now: Self.now)?.timeIntervalSince(Self.now)
    }

    // MARK: - Lifetime

    @Test(arguments: [
        ("max-age=600", 600), ("public, MAX-AGE=600", 600), ("max-age=\"600\"", 600), ("private ,  max-age=600 ", 600),
        ("max-age=600, max-age=5", 600), ("max-age=99999999999999999999", 2_147_483_648), ("s-maxage=5, max-age=600", 600),
    ] as [(String, Double)])
    func maxAgeIsRead(cacheControl: String, seconds: Double) {
        #expect(secondsLeft(["cache-control": cacheControl]) == seconds)
    }

    @Test(arguments: [
        "", "public", "max-age", "max-age=", "max-age=-1", "max-age=x", "max-age=1.5", "max-age=0", "s-maxage=600", "x-max-age=600",
        "no-store, max-age=600", "max-age=600, No-Cache", "no-cache=\"Set-Cookie\", max-age=600", ",,=,",
    ])
    func withoutAUsableLifetimeNothingIsKept(cacheControl: String) {
        #expect(secondsLeft(["cache-control": cacheControl]) == nil)
    }

    @Test func expiresCountsFromTheTimeOfTheAnswer() {
        #expect(secondsLeft(["expires": Self.later, "date": Self.sent]) == 600)
        #expect(secondsLeft(["expires": Self.later, "date": Self.sent, "cache-control": "max-age=60"]) == 60)
        #expect(secondsLeft(["expires": Self.later, "date": Self.sent, "cache-control": "max-age=0"]) == nil)
    }

    @Test(arguments: ["0", "-1", "soon", sent, "Tue, 20 Oct 2015 07:28:00 GMT"])
    func anExpiresInThePastOrBrokenKeepsNothing(expires: String) {
        #expect(secondsLeft(["expires": expires, "date": Self.sent]) == nil)
    }

    // MARK: - Age

    @Test func theAgeIsTakenOffTheLifetime() {
        #expect(secondsLeft(["cache-control": "max-age=600", "age": "100"]) == 500)
        #expect(secondsLeft(["cache-control": "max-age=600", "age": "600"]) == nil)
        #expect(secondsLeft(["cache-control": "max-age=600", "age": "broken"]) == 600)
        #expect(secondsLeft(["cache-control": "max-age=600", "date": "Wed, 21 Oct 2015 07:27:00 GMT"]) == 540)
        #expect(secondsLeft(["cache-control": "max-age=600", "date": Self.later]) == 600)
    }

    // MARK: - Vary

    @Test(arguments: [
        ("Accept-Encoding", true), ("Origin, User-Agent", true), ("Accept-Encoding, cookie", false), ("Referer", false), ("*", false), ("Accept", true),
        ("Sec-Fetch-Dest", false), ("sec-fetch-mode", false), ("Accept-Encoding, Sec-Fetch-Site", false),
    ])
    func anAnswerMadeForOneRequestIsNotKept(vary: String, isKept: Bool) {
        #expect((secondsLeft(["cache-control": "max-age=600", "vary": vary]) != nil) == isKept)
    }
}
