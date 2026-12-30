// MARK: - PageScript

struct PageScript {
    enum Content {
        case inline
        case file(address: String, code: String)
        case missing
    }

    let element: ElementRef
    let content: Content
}
