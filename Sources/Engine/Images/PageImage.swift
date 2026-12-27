// MARK: - PageImage

// HTML §4.12.5.6: a page can show every image, and read only those of its own origin.
struct PageImage {
    let image: any BrowserImage
    let isReadable: Bool
}
