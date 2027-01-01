import Foundation

// MARK: - LocalStorage

public final class LocalStorage: StorageStore, @unchecked Sendable {
    public static let shared: LocalStorage = LocalStorage()

    private static let saveDelay: DispatchTimeInterval = .milliseconds(500)

    private let lock: NSLock = NSLock()
    private var areas: [String: StorageArea] = [:]
    private var files: StorageFiles = StorageFiles()
    private let writer: DispatchQueue = DispatchQueue(label: "saka.local-storage")

    public func persist(to folder: URL) {
        lock.withLock({ files.folder = folder })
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

    func read<T>(_ origin: String, _ body: (StorageArea) -> T) -> T {
        return lock.withLock({ body(loaded(origin)) })
    }

    func update<T>(_ origin: String, _ body: (inout StorageArea) -> T) -> T {
        return lock.withLock({
            _ = loaded(origin)
            let result: T = body(&areas[origin, default: StorageArea()])
            scheduleSave(of: origin)
            return result
        })
    }

    public func flush() {
        save()
        writer.sync(execute: {})
    }

    // MARK: - Files

    private func loaded(_ origin: String) -> StorageArea {
        if let area: StorageArea = areas[origin] { return area }
        let area: StorageArea = load(origin)
        areas[origin] = area
        return area
    }

    private func load(_ origin: String) -> StorageArea {
        guard let file: URL = files.file(for: origin),
            let data: Data = try? Data(contentsOf: file),
            let items: [StorageItem] = try? JSONDecoder().decode([StorageItem].self, from: data)
        else { return StorageArea() }
        return StorageArea(items)
    }

    private func scheduleSave(of origin: String) {
        guard files.folder != nil else { return }
        let isScheduled: Bool = !files.unsaved.isEmpty
        files.unsaved.insert(origin)
        guard !isScheduled else { return }
        writer.asyncAfter(deadline: .now() + Self.saveDelay, execute: { [self] in save() })
    }

    private func save() {
        let pending: [(file: URL, items: [StorageItem])] = lock.withLock({
            let pending: [(file: URL, items: [StorageItem])] = files.unsaved.compactMap({ (origin: String) -> (file: URL, items: [StorageItem])? in
                guard let file: URL = files.file(for: origin), let area: StorageArea = areas[origin] else { return nil }
                return (file, area.items)
            })
            files.unsaved.removeAll()
            return pending
        })
        for (file, items) in pending {
            writer.async(execute: { Self.write(items, to: file) })
        }
    }

    private static func write(_ items: [StorageItem], to file: URL) {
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
