import Foundation

// MARK: - BlobURLBridge

final class BlobURLBridge {
    typealias Page = (runtime: AnyObject, origin: DocumentOrigin)

    private let page: () -> Page?

    init(page: @escaping () -> Page?) {
        self.page = page
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_makeBlobURL", {
            [page] (bytes: String, type: String) -> String in
            guard let (runtime, origin): Page = page() else { return "" }
            let entry: BlobURLEntry = BlobURLEntry(data: Data(base64Encoded: bytes) ?? Data(), type: type, origin: origin)
            return BlobURLStore.shared.add(entry, for: runtime)
        })

        functions.define("_revokeBlobURL", {
            [page] (address: String) -> Void in
            guard let (_, origin): Page = page() else { return }
            BlobURLStore.shared.remove(WebURL(address), by: origin)
        })
    }
}
