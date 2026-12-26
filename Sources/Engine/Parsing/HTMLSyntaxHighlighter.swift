@MainActor
class HTMLSyntaxHighlighter: HTMLParser {
    private(set) var result = ""

    override func addText(_ text: String) {
        result += "<b>\(escape(text))</b>"
    }

    override func addComment(_ data: String, source: Substring) {
        result += escape(String(source))
    }

    override func addTag(_ tag: String) {
        result += "&lt;\(escape(tag))&gt;"
    }

    private func escape(_ source: String) -> String {
        return source
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    func highlight() -> String {
        _ = parse()
        return "<pre>\(result)</pre>"
    }

    override func finish() -> DOMTree {
        return dom
    }
}
