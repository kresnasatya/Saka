// MARK: - FetchedImage

struct FetchedImage: Sendable {
    let image: any BrowserImage
    // Fetch §2.2.6 "URL list"
    let addresses: [WebURL]
}
