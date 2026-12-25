import Foundation

// MARK: - BlobURLBridge

final class BlobURLBridge {
    typealias Page = (runtime: JSRuntime, origin: DocumentOrigin)

    private let page: @MainActor () -> Page?

    init(page: @escaping @MainActor () -> Page?) {
        self.page = page
    }

    func register(on engine: any ScriptEngine) {
        engine.define("_makeBlobURL", {
            [page] (bytes: String, type: String) -> String in
            guard let (runtime, origin): Page = MainActor.assumeIsolated({ page() }) else { return "" }
            let entry: BlobURLEntry = BlobURLEntry(data: Data(base64Encoded: bytes) ?? Data(), type: type, origin: origin)
            return BlobURLStore.shared.add(entry, for: runtime)
        })

        engine.define("_revokeBlobURL", {
            [page] (address: String) -> Void in
            guard let (_, origin): Page = MainActor.assumeIsolated({ page() }) else { return }
            BlobURLStore.shared.remove(WebURL(address), by: origin)
        })
    }
}
