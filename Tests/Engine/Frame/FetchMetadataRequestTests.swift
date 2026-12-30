import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// The page and its sibling are on two ports of 127.0.0.1, which are two origins of one site. The other
// server is on [::1], which is another site.
@Suite(.serialized)
@MainActor
struct FetchMetadataRequestTests {
    private struct Place {
        let server: LocalPageServer
        let address: String

        func heads(at path: String) -> [String] {
            return server.heads.filter({ $0.contains(" \(path) ") || $0.contains(" \(path)?") })
        }

        func said(at path: String) -> String? {
            return heads(at: path).last.map({ FetchMetadataRequestTests.metadata(in: $0) })
        }
    }

    private struct Places {
        let own: Place
        let sibling: Place
        let other: Place
    }

    enum Target: String, CaseIterable, Sendable {
        case own = "same-origin"
        case sibling = "same-site"
        case other = "cross-site"
    }

    nonisolated private static let frame: String = "var e = document.createElement('iframe'); e.src = address; document.body.appendChild(e);"
    nonisolated private static let image: String = "new Image().src = address;"
    nonisolated private static let style: String = "var e = document.createElement('link'); e.rel = 'stylesheet'; e.href = address; document.head.appendChild(e);"
    nonisolated private static let form: String = "var f = document.createElement('form'); f.action = address; document.body.appendChild(f); f.innerHTML = '<button name=q>x</button>';"
    nonisolated private static let steps: [(code: String, expected: String)] = [
        ("location.href = address;", "document navigate"),
        ("location.replace(address);", "document navigate"),
        ("document.body.innerHTML = '<a>x</a>'; document.body.firstChild.href = address; document.body.firstChild.click();", "document navigate"),
        (form + "f.firstChild.click();", "document navigate"),
        (form + "f.method = 'post'; f.firstChild.click();", "document navigate"),
        (frame, "iframe navigate"),
        (image, "image no-cors"),
        ("document.body.style.backgroundImage = 'url(' + address + ')';", "image no-cors"),
        ("var e = document.createElement('script'); e.src = address; document.body.appendChild(e);", "script no-cors"),
        (style, "style no-cors"),
        ("fetch(address);", "empty cors"),
        ("fetch(address, { mode: 'no-cors' });", "empty no-cors"),
        ("var x = new XMLHttpRequest(); x.open('GET', address); x.send();", "empty cors"),
        ("new Worker(URL.createObjectURL(new Blob([\"fetch('\" + address + \"')\"])));", "empty cors"),
    ]

    private let id: String = String(UUID().uuidString.prefix(8))

    // MARK: - What a page asks for

    @Test(arguments: steps, Target.allCases)
    func everyRequestSaysWhatItIsAndWhoAsks(step: (code: String, expected: String), target: Target) async throws {
        try await open { tab, places in
            let place: Place = target == .own ? places.own : target == .sibling ? places.sibling : places.other
            #expect(await said(by: step.code, in: tab, to: place) == "\(step.expected) \(target.rawValue)")
        }
    }

    @Test func whatIsInTheMarkupSaysItToo() async throws {
        let html: String = "<html><head><link rel=stylesheet href='/m.css'><script src='/m.js'></script></head><body><img src='/m.png'><iframe src='/m.html'></iframe></body></html>"
        try await open(html: html) { tab, places in
            for (path, expected) in [("/m.css", "style no-cors"), ("/m.js", "script no-cors"), ("/m.png", "image no-cors"), ("/m.html", "iframe navigate")] {
                #expect(await ScriptedSite.wait({ places.own.said(at: path) != nil }))
                #expect(places.own.said(at: path) == "\(expected) same-origin")
            }
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
        }
    }

    // HTML §8.1.4.2 "fetch a classic worker script"
    @Test func aWorkerStaysOnItsOrigin() async throws {
        try await open { tab, places in
            places.own.server.setReply(.routes(["/s/\(id)": "\(places.sibling.address)/w"]))
            #expect(await said(by: "var failed = false; new Worker(address).onerror = function () { failed = true; };", in: tab, to: places.own) == "worker same-origin same-origin")
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("failed") == true }))
            #expect(places.sibling.server.heads.isEmpty)
        }
    }

    // Fetch §4.8 "CORS-preflight fetch"
    @Test func aQuestionBeforeARequestIsForTheSameDestination() async throws {
        try await open { tab, places in
            #expect(await said(by: "fetch(address, { headers: { 'X-Own': '1' } });", in: tab, to: places.sibling) == "empty cors same-site")
            #expect(places.sibling.server.requests.map(\.method) == ["OPTIONS"])
        }
    }

    @Test(arguments: [
        "fetch(address, { headers: { 'Sec-Fetch-Site': 'none', 'Sec-Fetch-Dest': 'document', 'sec-fetch-mode': 'navigate' } });",
        "var x = new XMLHttpRequest(); x.open('GET', address); x.setRequestHeader('Sec-Fetch-Site', 'none'); x.setRequestHeader('Sec-Fetch-Dest', 'document'); x.send();",
    ])
    func aScriptCannotChangeThem(code: String) async throws {
        try await open { tab, places in
            #expect(await said(by: code, in: tab, to: places.other) == "empty cors cross-site")
        }
    }

    // MARK: - Accept

    // Fetch §4 "fetch"
    @Test(arguments: [
        (frame, "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"), (image, "image/png,image/svg+xml,image/*;q=0.8,*/*;q=0.5"),
        (style, "text/css,*/*;q=0.1"), ("fetch(address);", "*/*"), ("fetch(address, { headers: { Accept: 'text/x-own' } });", "text/x-own"),
    ])
    func theAnswerThatIsWantedFitsTheRequest(code: String, expected: String) async throws {
        try await open { tab, places in
            _ = await said(by: code, in: tab, to: places.own)
            #expect(Self.field("Accept", in: places.own.heads(at: "/s/\(id)").last ?? "") == expected)
        }
    }

    // MARK: - The user

    @Test func aTypedAddressHasNoSite() async throws {
        try await open { tab, places in
            #expect(places.own.said(at: "/page") == "document navigate none")
            for path: String in ["/t/\(id)", "/hop/\(id)"] {
                tab.load(WebURL(places.other.address + path))
                #expect(await ScriptedSite.wait({ places.other.said(at: path) != nil && !tab.isLoading }))
                #expect(places.other.said(at: path) == "document navigate none")
            }
            #expect(places.other.said(at: "/landed") == "document navigate none")
        }
    }

    @Test func theSourceOfAPageIsAskedForLikeThePage() async throws {
        try await open { tab, places in
            tab.load(WebURL("view-source:\(places.other.address)/v"))
            #expect(await ScriptedSite.wait({ tab.url.scheme == "view-source" && !tab.isLoading }))
            #expect(places.other.said(at: "/v") == "document navigate none")
        }
    }

    @Test func reloadingAndGoingBackSayTheSameAsTheFirstTime() async throws {
        try await open { tab, places in
            let path: String = "/s/\(id)"
            #expect(await said(by: "location.href = address;", in: tab, to: places.other) == "document navigate cross-site")
            #expect(await ScriptedSite.wait({ tab.url.path == path && !tab.isLoading }))

            tab.reload()
            #expect(await ScriptedSite.wait({ places.other.heads(at: path).count == 2 && !tab.isLoading }))
            tab.load(WebURL("about:blank"))
            #expect(await ScriptedSite.wait({ tab.url.scheme == "about" && !tab.isLoading }))
            tab.goBack()
            #expect(await ScriptedSite.wait({ places.other.heads(at: path).count == 3 && !tab.isLoading }))
            #expect(places.other.heads(at: path).map({ Self.metadata(in: $0) }) == Array(repeating: "document navigate cross-site", count: 3))
        }
    }

    // MARK: - Redirects

    // Fetch Metadata §4.1
    @Test(arguments: [("location.href = address;", "document navigate"), (image, "image no-cors")])
    func everyAddressOnTheWayCounts(code: String, kind: String) async throws {
        try await open { tab, places in
            places.own.server.setReply(.routes(["/s/\(id)": "\(places.own.address)/2", "/2": "\(places.sibling.address)/3"]))
            places.sibling.server.setReply(.routes(["/3": "\(places.other.address)/4"]))
            places.other.server.setReply(.routes(["/4": "\(places.own.address)/5"]))
            #expect(await said(by: code, in: tab, to: places.own) == "\(kind) same-origin")
            #expect(await ScriptedSite.wait({ places.own.said(at: "/5") != nil && !tab.isLoading }))
            #expect(places.own.said(at: "/2") == "\(kind) same-origin")
            #expect(places.sibling.said(at: "/3") == "\(kind) same-site")
            #expect(places.other.said(at: "/4") == "\(kind) cross-site")
            #expect(places.own.said(at: "/5") == "\(kind) cross-site")
        }
    }

    // MARK: - Frames

    @Test func aFrameOfAnotherSiteIsAtHomeOnItsOwnServer() async throws {
        try await open { tab, places in
            let child: Frame = try await openFrame(Self.frame, in: tab, at: places.other)
            #expect(places.other.said(at: "/s/\(id)") == "iframe navigate cross-site")
            child.js.run(script: "test", code: "fetch('/own'); new Image().src = '/image';")
            #expect(await ScriptedSite.wait({ places.other.said(at: "/own") != nil && places.other.said(at: "/image") != nil }))
            #expect(places.other.said(at: "/own") == "empty cors same-origin")
            #expect(places.other.said(at: "/image") == "image no-cors same-origin")

            child.js.run(script: "test", code: "location.href = '/next';")
            #expect(await ScriptedSite.wait({ child.url.path == "/next" && !tab.isLoading }))
            #expect(places.other.said(at: "/next") == "iframe navigate same-origin")
        }
    }

    // HTML §7.3.2.1 "determine the origin"
    @Test func aSandboxedFrameIsAStrangerEverywhere() async throws {
        try await open { tab, places in
            let child: Frame = try await openFrame(Self.frame.replacingOccurrences(of: "e.src", with: "e.setAttribute('sandbox', 'allow-scripts'); e.src"), in: tab, at: places.own)
            #expect(places.own.said(at: "/s/\(id)") == "iframe navigate same-origin")
            child.js.run(script: "test", code: "fetch('/own');")
            #expect(await ScriptedSite.wait({ places.own.said(at: "/own") != nil }))
            #expect(places.own.said(at: "/own") == "empty cors cross-site")
        }
    }

    // HTML §7.3.2.1 "determine the origin"
    @Test func aBlankFrameHasTheOriginOfThePageAroundIt() async throws {
        try await open { tab, places in
            tab.rootFrame.js.run(script: "test", code: "document.body.appendChild(document.createElement('iframe'));")
            #expect(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading }))
            let child: Frame = try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame }))
            child.js.run(script: "test", code: "fetch('\(places.own.address)/own');")
            #expect(await ScriptedSite.wait({ places.own.said(at: "/own") != nil }))
            #expect(places.own.said(at: "/own") == "empty cors same-origin")
        }
    }

    // MARK: - Helpers

    private func open(html: String = "<html><head></head><body></body></html>", _ check: (BrowserTab, Places) async throws -> Void) async throws {
        let own: LocalPageServer = try LocalPageServer(reply: .page(html))
        let sibling: LocalPageServer = try LocalPageServer(reply: .page("<p>sibling</p>"))
        let other: LocalPageServer = try LocalPageServer(reply: .page("<p>other</p>"))
        defer { for server: LocalPageServer in [own, sibling, other] { server.stop() } }
        let siblingAddress: String = WebURL(try await sibling.start()).origin()
        let otherAddress: String = "http://[::1]:\(WebURL(try await other.start()).port)"
        try await ServedPage.open(own) { tab in
            try await check(tab, Places(
                own: Place(server: own, address: tab.url.origin()), sibling: Place(server: sibling, address: siblingAddress), other: Place(server: other, address: otherAddress)
            ))
        }
    }

    private func said(by code: String, in tab: BrowserTab, to place: Place) async -> String? {
        let path: String = "/s/\(id)"
        tab.rootFrame.js.run(script: "test", code: "var address = '\(place.address)\(path)'; \(code)")
        _ = await ScriptedSite.wait({
            tab.browser?.advanceFrame()
            return !place.heads(at: path).isEmpty
        })
        return place.said(at: path)
    }

    private func openFrame(_ code: String, in tab: BrowserTab, at place: Place) async throws -> Frame {
        _ = await said(by: code, in: tab, to: place)
        try #require(await ScriptedSite.wait({ tab.allFrames.contains(where: { $0.url.path == "/s/\(id)" }) && !tab.isLoading }))
        return try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame }))
    }

    nonisolated private static func metadata(in head: String) -> String {
        return ["Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site"].map({ field($0, in: head) ?? "-" }).joined(separator: " ")
    }

    nonisolated private static func field(_ name: String, in head: String) -> String? {
        let line: Substring? = head.split(separator: "\r\n").first(where: { $0.lowercased().hasPrefix(name.lowercased() + ": ") })
        return line.map({ String($0.dropFirst(name.count + 2)) })
    }
}
