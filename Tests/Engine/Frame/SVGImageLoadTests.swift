import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@MainActor
@Suite struct SVGImageLoadTests {
    private static let square: String =
        #"<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20" viewBox="0 0 4 2"><path fill="red" d="M0 0h4v2H0z"/></svg>"#

    @Test func anSVGFileReplacesTheBrokenImage() async throws {
        let image: any BrowserImage = try #require(await loadedImage(Self.square))

        #expect(image !== BrokenImage.image)
        #expect(image.width == 40)
        #expect(image.height == 20)
    }

    @Test func aDamagedSVGFileShowsTheBrokenImage() async throws {
        let image: any BrowserImage = try #require(await loadedImage(#"<svg width="40" height="20"><path d="M0 0"#))

        #expect(image === BrokenImage.image)
    }

    private func loadedImage(_ svg: String) async throws -> (any BrowserImage)? {
        let folder: URL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file: URL = folder.appendingPathComponent("logo.svg")
        try Data(svg.utf8).write(to: file)
        let page: String = "<img src=\"file://\(file.path)\" alt=\"logo\">"

        let path: String = "/svg-\(UUID().uuidString)"
        return try await PageSourceOverride.with({ (_: String, requested: String) in
            requested == path ? (200, ["content-type": "text/html"], page) : nil
        }) {
            let browser: Browser = PageSourceOverride.browser(tracePath: folder.appendingPathComponent("load.trace").path)
            defer { browser.stopAnimationTimer() }
            browser.newTab(WebURL("https://svg.example\(path)"))
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            let deadline: Date = Date().addingTimeInterval(10)
            while !tab.isLoaded, Date() < deadline {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            try #require(tab.isLoaded)
            let frame: Frame = try #require(tab.allFrames.first)
            return treeToList(frame.nodes).compactMap({ $0.element }).first(where: { $0.tag == "img" })?.image
        }
    }
}
