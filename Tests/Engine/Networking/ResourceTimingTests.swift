import Foundation
import Testing

@testable import Engine

struct ResourceTimingTests {
    private static let start: Date = Date(timeIntervalSince1970: 1000)

    // MARK: - Own files

    @Test func anOwnFileShowsEverythingThatWasMeasured() throws {
        let values: [String: ScriptValue] = try values(answer("https://a.example/x.js", http: measured()))
        #expect(numbers(["startTime", "fetchStart", "domainLookupStart", "connectEnd", "requestStart", "responseStart", "responseEnd"], in: values)
            == [1_000_000, 1_000_000, 1_000_010, 1_000_030, 1_000_040, 1_000_050, 1_000_060])
        #expect(numbers(["encodedBodySize", "decodedBodySize", "transferSize", "responseStatus"], in: values) == [40, 100, 340, 200])
        #expect(text("nextHopProtocol", in: values) == "h2" && text("contentType", in: values) == "text/javascript" && text("name", in: values) == "https://a.example/x.js")
    }

    @Test func aConnectionThatWasOpenAlreadyHasTheTimeTheRequestBegan() throws {
        var http: HTTPTiming = HTTPTiming()
        http.requestStart = Self.start.addingTimeInterval(0.04)
        let values: [String: ScriptValue] = try values(answer("https://a.example/x.js", http: http))
        #expect(numbers(["domainLookupStart", "connectStart", "connectEnd", "secureConnectionStart", "requestStart"], in: values) == [1_000_000, 1_000_000, 1_000_000, 1_000_000, 1_000_040])
    }

    @Test func roundedTimesStayInOrder() throws {
        var http: HTTPTiming = measured()
        http.domainLookupStart = Self.start.addingTimeInterval(-0.001)
        http.requestStart = Self.start.addingTimeInterval(0.029)
        let values: [String: ScriptValue] = try values(answer("https://a.example/x.js", http: http))
        #expect(numbers(["domainLookupStart", "connectEnd", "requestStart", "responseStart"], in: values) == [1_000_000, 1_000_030, 1_000_030, 1_000_050])
    }

    @Test func aFileFromTheCacheWasNotTransferred() throws {
        let values: [String: ScriptValue] = try values(answer("https://a.example/x.js", isCached: true))
        #expect(numbers(["transferSize", "decodedBodySize", "requestStart"], in: values) == [0, 100, nil])
        #expect(text("deliveryType", in: values) == "cache")
    }

    // MARK: - Files of other sites

    @Test(arguments: [(nil, false), ("*", true), ("https://a.example", true), ("https://c.example, https://a.example", true), ("https://c.example", false)] as [(String?, Bool)])
    func anotherSiteDecidesWhoSeesItsTimes(header: String?, isShown: Bool) throws {
        let headers: [String: String] = header.map({ ["timing-allow-origin": $0] }) ?? [:]
        let values: [String: ScriptValue] = try values(answer("https://b.example/x.png", headers: headers, http: measured()))
        #expect((number("requestStart", in: values) != nil) == isShown)
        #expect(numbers(["startTime", "responseEnd"], in: values) == [1_000_000, 1_000_060])
        #expect(numbers(["encodedBodySize", "decodedBodySize", "transferSize", "responseStatus"], in: values) == [nil, nil, nil, nil])
        #expect(text("contentType", in: values) == nil)
    }

    @Test func aRequestThatLeftTheSiteStaysHiddenWhenItComesBack() throws {
        var http: HTTPTiming = measured()
        http.redirects = [hop("https://a.example/1"), hop("https://b.example/2")]
        let values: [String: ScriptValue] = try values(answer("https://a.example/x.png", http: http))
        #expect(numbers(["requestStart", "redirectStart", "responseStatus"], in: values) == [nil, nil, nil])
    }

    @Test func aCORSAnswerShowsItsBodyButNotItsTimes() throws {
        let values: [String: ScriptValue] = try values(answer("https://b.example/data", http: measured()), initiator: "xmlhttprequest")
        #expect(numbers(["requestStart", "decodedBodySize", "responseStatus"], in: values) == [nil, 100, 200])
    }

    @Test func aFailedRequestHasOnlyItsStartAndEnd() throws {
        let values: [String: ScriptValue] = try values(nil)
        #expect(Set(values.keys) == ["name", "initiatorType", "startTime", "responseEnd", "fetchStart"])
        #expect(number("responseEnd", in: values) == 1_009_000)
    }

    // MARK: - Navigations

    @Test(arguments: [("https://b.example/1", 1.0), ("https://c.example/1", nil)] as [(String, Double?)])
    func aPageSeesOnlyRedirectsOnItsOwnSite(redirect: String, count: Double?) throws {
        var http: HTTPTiming = measured()
        http.redirects = [hop(redirect)]
        http.redirectStart = Self.start
        http.redirectEnd = Self.start.addingTimeInterval(0.005)
        let values: [String: ScriptValue] = try values(answer("https://b.example/x", http: http), initiator: "navigation")
        #expect(number("redirectCount", in: values) == count)
        #expect(number("redirectEnd", in: values) == count.map({ _ in 1_000_005 }))
        #expect(number("requestStart", in: values) == 1_000_040)
    }

    // MARK: - Helpers

    private func measured() -> HTTPTiming {
        func at(_ milliseconds: Double) -> Date { Self.start.addingTimeInterval(milliseconds / 1000) }
        var http: HTTPTiming = HTTPTiming()
        http.fetchStart = at(5)
        http.domainLookupStart = at(10)
        http.domainLookupEnd = at(15)
        http.connectStart = at(15)
        http.connectEnd = at(30)
        http.requestStart = at(40)
        http.responseStart = at(50)
        http.responseEnd = at(60)
        http.protocolName = "h2"
        http.encodedSize = 40
        return http
    }

    private func hop(_ address: String) -> HTTPRedirectHop {
        return HTTPRedirectHop(url: URL(string: address)!, headers: HTTPHeaders())
    }

    private func answer(_ address: String, headers: [String: String] = [:], http: HTTPTiming? = nil, isCached: Bool = false) -> ResourceTiming.Answer {
        return ResourceTiming.Answer(
            url: WebURL(address), status: 200, headers: headers.merging(["content-type": "Text/JavaScript; charset=utf-8"], uniquingKeysWith: { old, _ in old }),
            size: 100, isCached: isCached, end: Self.start.addingTimeInterval(0.07), http: http
        )
    }

    private func values(_ answer: ResourceTiming.Answer?, initiator: String = "script") throws -> [String: ScriptValue] {
        let request: ResourceTiming.Request = ResourceTiming.Request(url: answer?.url ?? WebURL("https://a.example/gone"), initiator: initiator, start: Self.start, isCORS: initiator == "xmlhttprequest")
        let origin: DocumentOrigin = DocumentOrigin(address: WebURL("https://a.example/"), owner: DocumentID(raw: 1))
        let timing: ResourceTiming = ResourceTiming(request: request, answer: answer, origin: origin, failure: Self.start.addingTimeInterval(9))
        guard case .object(let values) = timing.scriptValue else {
            Issue.record("not an object")
            return [:]
        }
        return values
    }

    private func number(_ name: String, in values: [String: ScriptValue]) -> Double? {
        guard case .number(let value)? = values[name] else { return nil }
        return value.rounded()
    }

    private func numbers(_ names: [String], in values: [String: ScriptValue]) -> [Double?] {
        return names.map({ number($0, in: values) })
    }

    private func text(_ name: String, in values: [String: ScriptValue]) -> String? {
        guard case .string(let value)? = values[name] else { return nil }
        return value
    }
}
