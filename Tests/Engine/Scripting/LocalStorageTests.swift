import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite
@MainActor
struct LocalStorageTests {
    private static let site: String = "https://a.example:443"
    private static let other: String = "https://b.example:443"

    // MARK: - Restart

    @Test func itemsSurviveARestartInOrder() throws {
        try withFolder { folder in
            let first: LocalStorage = Self.open(folder)
            first.update(Self.site, { area in
                for key in ["z", "a", "m"] { _ = area.set("1", for: key) }
                _ = area.set("2", for: "z")
            })
            first.flush()

            let second: LocalStorage = Self.open(folder)
            #expect(second.area(Self.site).items.map({ $0.key + $0.value }) == ["z2", "a1", "m1"])
            #expect(second.area(Self.other).items.isEmpty)
        }
    }

    @Test func changesAreSavedWithoutAFlush() async throws {
        let folder: URL = Self.newFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        Self.open(folder).update(Self.site, { area in _ = area.set("1", for: "k") })

        #expect(await ScriptedSite.wait({ Self.open(folder).area(Self.site)["k"] == "1" }))
    }

    @Test func clearingASiteDeletesItsFile() throws {
        try withFolder { folder in
            let storage: LocalStorage = Self.open(folder)
            storage.update(Self.site, { area in _ = area.set("1", for: "k") })
            storage.update(Self.other, { area in _ = area.set("1", for: "k") })
            storage.flush()
            #expect(Self.files(in: folder).count == 2)

            storage.update(Self.site, { area in area.removeAll() })
            storage.flush()

            #expect(Self.files(in: folder).count == 1)
            #expect(Self.open(folder).area(Self.other)["k"] == "1")
        }
    }

    @Test func readingWritesNothing() throws {
        try withFolder { folder in
            let storage: LocalStorage = Self.open(folder)
            _ = storage.area(Self.site)
            storage.flush()
            #expect(!FileManager.default.fileExists(atPath: folder.path))
        }
    }

    // MARK: - Broken files

    @Test(arguments: ["{not json", "", "[]", #"{"k":"v"}"#])
    func aDamagedFileStartsEmptyAndIsReplaced(content: String) throws {
        try withFolder { folder in
            let first: LocalStorage = Self.open(folder)
            first.update(Self.site, { area in _ = area.set("1", for: "k") })
            first.flush()
            let name: String = try #require(Self.files(in: folder).first)
            try Data(content.utf8).write(to: folder.appendingPathComponent(name))

            let second: LocalStorage = Self.open(folder)
            #expect(second.area(Self.site).items.isEmpty)
            second.update(Self.site, { area in _ = area.set("2", for: "k") })
            second.flush()
            #expect(Self.open(folder).area(Self.site)["k"] == "2")
        }
    }

    @Test func aFolderThatCannotBeWrittenKeepsItemsInMemory() throws {
        try withFolder { folder in
            try Data().write(to: folder)
            let storage: LocalStorage = Self.open(folder)
            storage.update(Self.site, { area in _ = area.set("1", for: "k") })
            storage.flush()
            #expect(storage.area(Self.site)["k"] == "1")
        }
    }

    // MARK: - Origins

    @Test(arguments: [
        ("https://A.example/x", "https://a.example:443"), ("http://a.example:8080/", "http://a.example:8080"), ("file:///tmp/a.html", "file://"),
        ("about:blank", nil), ("data:text/html,x", nil), ("view-source:https://a.example/", nil),
    ])
    func origins(address: String, expected: String?) {
        #expect(LocalStorage.origin(of: WebURL(address)) == expected)
    }

    @Test func anOriginCannotEscapeTheFolder() throws {
        try withFolder { folder in
            let storage: LocalStorage = Self.open(folder.appendingPathComponent("inner"))
            storage.update("https://../../x:443", { area in _ = area.set("1", for: "k") })
            storage.flush()
            #expect(Self.files(in: folder) == ["inner"])
            #expect(Self.files(in: folder.appendingPathComponent("inner")).count == 1)
        }
    }

    // MARK: - Size

    @Test func theLimitCountsKeysAndValuesAndFreesRemovedOnes() {
        var area: StorageArea = StorageArea()
        let half: String = String(repeating: "x", count: StorageArea.limit / 2)
        let fitting: String = String(half.dropLast())
        let accepted: [Bool] = [
            area.set(fitting, for: "a"), area.set(half, for: "b"), area.set(fitting, for: "b"), area.set("", for: "c"), area.set("", for: "a"),
        ]
        #expect(accepted == [true, false, true, false, true])

        let removed: String? = area.remove("b")
        let fitsAgain: Bool = area.set(half, for: "a")
        #expect(removed == fitting)
        #expect(fitsAgain)
        #expect(area.items.map(\.key) == ["a"])
    }

    // MARK: - Threads

    @Test func writesOfTwoThreadsToTheSameAndToOtherKeysAreAllKept() {
        let storage: LocalStorage = LocalStorage()
        let count: Int = 2000
        DispatchQueue.concurrentPerform(iterations: 2) { (thread: Int) -> Void in
            for index in 0..<count {
                storage.update(Self.site, { (area: inout StorageArea) -> Void in
                    _ = area.set("\(thread)", for: "own-\(thread)-\(index)")
                    _ = area.set("\(thread)-\(index)", for: "same")
                })
            }
        }
        let area: StorageArea = storage.area(Self.site)
        #expect(area.count == 2 * count + 1)
        #expect(area["own-0-\(count - 1)"] == "0" && area["own-1-\(count - 1)"] == "1")
        #expect(["0-\(count - 1)", "1-\(count - 1)"].contains(area["same"]))
    }

    @Test func readingWhileAnotherThreadWritesSeesWholeAreas() {
        let storage: LocalStorage = LocalStorage()
        DispatchQueue.concurrentPerform(iterations: 2) { (thread: Int) -> Void in
            for index in 0..<1000 {
                if thread == 0 {
                    storage.update(Self.site, { (area: inout StorageArea) -> Void in
                        _ = area.set("v", for: "a\(index)")
                        _ = area.set("v", for: "b\(index)")
                    })
                } else {
                    let count: Int = storage.read(Self.site, { (area: StorageArea) -> Int in area.count })
                    #expect(count % 2 == 0)
                }
            }
        }
    }

    // MARK: - Helpers

    private static func newFolder() -> URL {
        return FileManager.default.temporaryDirectory.appendingPathComponent("local-storage-\(UUID().uuidString)")
    }

    private static func files(in folder: URL) -> [String] {
        return (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    }

    private static func open(_ folder: URL) -> LocalStorage {
        let storage: LocalStorage = LocalStorage()
        storage.persist(to: folder)
        return storage
    }

    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder: URL = Self.newFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }
}
