// MARK: - IframeSource

struct IframeSource {
    let iframe: ElementRef
    let attribute: String
    let address: WebURL

    var isBlank: Bool { address.scheme == "about" }
}
