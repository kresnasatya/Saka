import Foundation

// MARK: - LocalStorage

@MainActor
public final class LocalStorage: StorageStore {
    public static let shared: LocalStorage = LocalStorage()

    private static let saveDelay: UInt64 = 500_000_000

    private var areas: [String: StorageArea] = [:]
    private var folder: URL? = nil
    private var unsaved: Set<String> = []
    private let writer: DispatchQueue = DispatchQueue(label: "saka.local-storage")

    public func persist(to folder: URL) {
        self.folder = folder
    }

    // HTML §12.2.2 and §12.2.3: a page with an opaque origin has no storage. Saka gives all
    // local files one shared area.
    static func origin(of url: WebURL?) -> String? {
        guard let url: WebURL else { return nil }
        switch url.scheme {
        case "http", "https": return url.origin().lowercased()
        case "file": return "file://"
        default: return nil
        }
    }

    func area(_ origin: String) -> StorageArea {
        if let area: StorageArea = areas[origin] { return area }
        let area: StorageArea = load(origin)
        areas[origin] = area
        return area
    }

    func update<T>(_ origin: String, _ body: (inout StorageArea) -> T) -> T {
        _ = area(origin)
        let result: T = body(&areas[origin, default: StorageArea()])
        scheduleSave(of: origin)
        return result
    }

    public func flush() {
        save()
        writer.sync(execute: {})
    }

    // MARK: - Files

    private func file(for origin: String) -> URL? {
        guard let name: String = origin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return folder?.appendingPathComponent(name + ".json")
    }

    private func load(_ origin: String) -> StorageArea {
        guard let file: URL = file(for: origin),
            let data: Data = try? Data(contentsOf: file),
            let items: [StorageItem] = try? JSONDecoder().decode([StorageItem].self, from: data)
        else { return StorageArea() }
        return StorageArea(items)
    }

    private func scheduleSave(of origin: String) {
        guard folder != nil else { return }
        let isScheduled: Bool = !unsaved.isEmpty
        unsaved.insert(origin)
        guard !isScheduled else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.saveDelay)
            save()
        }
    }

    private func save() {
        for origin in unsaved {
            guard let file: URL = file(for: origin), let area: StorageArea = areas[origin] else { continue }
            writer.async(execute: { Self.write(area.items, to: file) })
        }
        unsaved.removeAll()
    }

    private nonisolated static func write(_ items: [StorageItem], to file: URL) {
        do {
            if items.isEmpty {
                guard FileManager.default.fileExists(atPath: file.path) else { return }
                try FileManager.default.removeItem(at: file)
                return
            }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(items).write(to: file, options: .atomic)
        } catch {
            print("Could not save local storage to", file.path, "-", error)
        }
    }
}
