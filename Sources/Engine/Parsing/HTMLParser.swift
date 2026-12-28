import Foundation

// MARK: - HTMLParser

@MainActor
class HTMLParser {
    private let input: Input
    let dom: DOMTree = DOMTree()
    private var unfinished: [NodeID]
    private var sawTag: Bool

    static let selfClosingTags: Set<String> = [
        "area", "base", "br", "col", "embed",
        "hr", "img", "input", "link", "meta",
        "param", "source", "track", "wbr",
    ]

    static let foreignRoots: Set<String> = ["svg", "math"]

    static let headTags: Set<String> = [
        "base", "basefont", "bgsound",
        "noscript", "link", "meta",
        "title", "style", "script", "template",
    ]

    // HTML §13.2.6.4.6: after the head has ended, these still go into it, but a noscript does not.
    private static let lateHeadTags: Set<String> = headTags.subtracting(["noscript"])

    // HTML §13.2.5.3 and §13.2.5.4: "&" is an ordinary character in raw text and in scripts.
    // §13.2.6.4.4 and §13.2.6.4.7: a noscript is raw text when scripting is on, as it is in every page.
    static let rawTextTags: Set<String> = ["script", "style", "xmp", "iframe", "noembed", "noframes", "noscript"]

    // HTML §13.2.6.2: markup inside these is text up to their own end tag. In a title or a textarea
    // "&" still starts a character reference.
    private static let textOnlyTags: Set<String> = rawTextTags.union(["title", "textarea"])

    // HTML §13.2.6.4.5 "in head noscript"
    private static let headNoscriptTags: Set<String> = ["basefont", "bgsound", "link", "meta", "noframes", "style"]

    static let formattingTags: Set<String> = [
        "b", "i", "u", "em", "strong", "small",
        "s", "span", "code", "cite", "mark",
    ]

    private struct Input {
        let body: String
        let isScripting: Bool
    }

    private var body: String { input.body }

    init(body: String, isScripting: Bool = true) {
        self.input = Input(body: body, isScripting: isScripting)
        self.unfinished = []
        self.sawTag = false
        self.unfinished = [dom.root]
    }

    func parse() -> DOMTree {
        var text: String = ""
        var quoteChar: Character? = nil
        var inTag: Bool = false
        var textOnlyTag: String? = nil
        var i: String.Index = body.startIndex

        while i < body.endIndex {
            let ch: Character = body[i]

            if let tag: String = textOnlyTag {
                if isEndTag(tag, at: i) {
                    textOnlyTag = nil
                    if !text.isEmpty {
                        addText(text)
                        text = ""
                    }
                } else {
                    text.append(ch)
                    i = body.index(i, offsetBy: 1)
                }
            } else if inTag {
                if let q = quoteChar {
                    if ch == q { quoteChar = nil }
                    text.append(ch)
                    i = body.index(i, offsetBy: 1)
                } else if ch == "\"" || ch == "'" {
                    quoteChar = ch
                    text.append(ch)
                    i = body.index(i, offsetBy: 1)
                } else if ch == ">" {
                    inTag = false
                    addTag(text)
                    textOnlyTag = startOfTextOnly(text)
                    text = ""
                    i = body.index(i, offsetBy: 1)
                } else {
                    text.append(ch)
                    i = body.index(i, offsetBy: 1)
                }
            } else if ch == "<", let markup: Markup = markup(at: i) {
                if !text.isEmpty {
                    addText(text)
                    text = ""
                }
                switch markup {
                case .tag:
                    inTag = true
                    i = body.index(after: i)
                case .comment(let opening, let closing):
                    let comment: (data: String, end: String.Index) = readSection(at: i, opening: opening, closing: closing)
                    addComment(comment.data, source: body[i..<comment.end])
                    i = comment.end
                case .cdata:
                    let section: (data: String, end: String.Index) = readSection(at: i, opening: "<![CDATA[", closing: "]]>")
                    addCDATA(section.data)
                    i = section.end
                }
            } else {
                text.append(ch)
                i = body.index(after: i)
            }
        }

        if !inTag && !text.isEmpty {
            addText(text)
        }
        return finish()
    }

    func addText(_ text: String) {
        let isWhiteSpace: Bool = text.allSatisfy({ $0.isWhitespace })
        if isWhiteSpace {
            guard let parent = unfinished.last else { return }
            if unfinished.count == 1, !sawTag { return }
            appendText(text, to: parent)
            return
        }
        implicitTags(nil)
        appendText(text, to: unfinished.last!)
    }

    func addComment(_ data: String, source: Substring) {
        // HTML §13.2.6.4.1-2: a comment before <html> belongs to the Document,
        // which Saka does not model, so it is dropped.
        if unfinished.count == 1, !sawTag { return }
        guard let parent: NodeID = unfinished.last else { return }
        dom.append(dom.createComment(data), to: dom.holder(of: parent))
    }

    // HTML §13.2.5.69: "&" is an ordinary character in a CDATA section.
    private func addCDATA(_ data: String) {
        guard !data.isEmpty, let parent: NodeID = unfinished.last else { return }
        dom.append(dom.createText(data), to: dom.holder(of: parent))
    }

    private func appendText(_ text: String, to parent: NodeID) {
        let isRaw: Bool = holdsRawText(dom.tag(of: parent) ?? "")
        let node: NodeID = dom.createText(isRaw ? text : CharacterReferences.decode(text, inAttribute: false))
        dom.append(node, to: dom.holder(of: parent))
    }

    private func holdsRawText(_ tag: String) -> Bool {
        return HTMLParser.rawTextTags.contains(tag) && (input.isScripting || tag != "noscript")
    }

    // HTML §13.2.6.4.1: only the first DOCTYPE before everything else counts.
    private func noteDoctype(_ tag: String) {
        guard unfinished.count == 1, !sawTag, dom.links.documents.pageDoctype == nil else { return }
        dom.links.documents.pageDoctype = dom.createDoctype(DOMDoctypeData(markup: tag))
    }

    func addTag(_ tag: String) {
        let (tagName, attributes) = getAttributes(tag)
        // HTML §13.2.5.7: "</>" is dropped.
        if tagName.isEmpty { return }
        if tagName.hasPrefix("!") { return noteDoctype(tag) }
        sawTag = true
        if tagName == "html" {
            dom.setAttributeList(attributes, of: dom.root)
            return
        }
        if tagName == "p" {
            closeIfOpen("p", stoppedBy: [])
        }
        if tagName == "li" {
            closeIfOpen("li", stoppedBy: ["ul", "ol"])
        }
        implicitTags(tagName)

        if tagName.hasPrefix("/") {
            let baseTag: String = String(tagName.dropFirst())

            if baseTag == "template" { return closeTemplate() }
            // HTML §13.2.6.4.7: an end tag inside a template closes nothing outside of it.
            if dom.tag(of: unfinished.last!) == "template" { return }

            if HTMLParser.formattingTags.contains(baseTag),
                let targetIdx = unfinished.lastIndex(where: { [baseTag, "template"].contains(dom.tag(of: $0)) }),
                dom.tag(of: unfinished[targetIdx]) == baseTag,
                targetIdx < unfinished.count - 1
            {
                let toReopen: [String] = unfinished[(targetIdx + 1)...]
                    .filter({ HTMLParser.formattingTags.contains(dom.tag(of: $0) ?? "") })
                    .compactMap({ dom.tag(of: $0) })

                while unfinished.count > targetIdx + 1 {
                    let node: NodeID = unfinished.removeLast()
                    dom.append(node, to: dom.holder(of: unfinished.last!))
                }

                if unfinished.count > 1 {
                    let node: NodeID = unfinished.removeLast()
                    dom.append(node, to: dom.holder(of: unfinished.last!))
                }

                for tag in toReopen {
                    let node: NodeID = dom.createElement(tag: tag, attributes: [:])
                    unfinished.append(node)
                }
                return
            }

            if unfinished.count == 1 { return }
            let node: NodeID = unfinished.removeLast()
            dom.append(node, to: dom.holder(of: unfinished.last!))
        } else if HTMLParser.selfClosingTags.contains(tagName) || closesItself(tag, tagName: tagName) {
            let parent: NodeID = unfinished.last!
            let node: NodeID = dom.createElement(tag: tagName, list: attributes)
            dom.append(node, to: dom.holder(of: parent))
        } else {
            let node: NodeID = dom.createElement(tag: tagName, list: attributes)
            unfinished.append(node)
        }
    }

    // HTML §13.2.6.4.4: the end tag of a template also closes everything that is still open in it.
    private func closeTemplate() {
        guard let index: Int = unfinished.lastIndex(where: { dom.tag(of: $0) == "template" }) else { return }
        while unfinished.count > index {
            let node: NodeID = unfinished.removeLast()
            dom.append(node, to: dom.holder(of: unfinished.last!))
        }
    }

    // HTML §13.2.6.4.7 and §13.2.6.5: in SVG and MathML a start tag that ends in "/"
    // closes itself. On an HTML element the "/" is ignored (§13.2.2).
    private func closesItself(_ rawTag: String, tagName: String) -> Bool {
        guard rawTag.hasSuffix("/") else { return false }
        if HTMLParser.foreignRoots.contains(tagName) { return true }
        return isInForeignContent
    }

    private var isInForeignContent: Bool {
        return unfinished.contains(where: { HTMLParser.foreignRoots.contains(dom.tag(of: $0) ?? "") })
    }

    private func getAttributes(_ raw: String) -> (String, AttributeList) {
        let raw: String = raw.hasSuffix("/") ? String(raw.dropLast()) : raw
        var parts: [String] = []
        var current: String = ""
        var inQuote: Character? = nil

        for ch in raw {
            if let q = inQuote {
                if ch == q { inQuote = nil }
                current.append(ch)
            } else if ch == "\"" || ch == "'" {
                inQuote = ch
                current.append(ch)
            } else if ch == " " || ch == "\t" || ch == "\n" || ch == "\r" {
                if !current.isEmpty { parts.append(current) }
                current = ""
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { parts.append(current) }

        guard !parts.isEmpty else {
            return ("", AttributeList())
        }
        let tagName: String = parts[0].lowercased()
        var attributes: AttributeList = AttributeList()
        for pair in parts.dropFirst() {
            if let eqIdx = pair.firstIndex(of: "=") {
                let key: String = String(pair[pair.startIndex..<eqIdx]).lowercased()
                var value: String = String(pair[pair.index(after: eqIdx)...])
                if value.count > 1, value.first == "\"" || value.first == "'",
                    value.last == value.first
                {
                    value = String(value.dropFirst().dropLast())
                }
                attributes.add(key, CharacterReferences.decode(value, inAttribute: true))
            } else {
                attributes.add(pair.lowercased(), "")
            }
        }
        return (tagName, attributes)
    }

    func finish() -> DOMTree {
        while unfinished.count > 1 {
            let node: NodeID = unfinished.removeLast()
            dom.append(node, to: dom.holder(of: unfinished.last!))
        }
        // HTML §13.2.6.4.6: a page that ends without a body gets an empty one.
        if rootChild("body") == nil, rootChild("frameset") == nil {
            dom.append(dom.createElement(tag: "body", attributes: [:]), to: dom.root)
        }
        return dom
    }

    private func rootChild(_ tag: String) -> NodeID? {
        return dom.children(of: dom.root).first(where: { dom.tag(of: $0) == tag })
    }

    // HTML §13.2.6.4.17: whatever comes after the body goes into it. §13.2.6.4.6: after the head,
    // some tags go back into it, and anything else starts the body.
    private func openSection(for tag: String?) {
        if let body: NodeID = rootChild("body") {
            unfinished.append(body)
        } else if let head: NodeID = rootChild("head") {
            if let tag: String, HTMLParser.lateHeadTags.contains(tag) {
                unfinished.append(head)
            } else {
                addTag("body")
            }
        } else if let tag: String, HTMLParser.headTags.contains(tag) {
            addTag("head")
        } else {
            addTag("body")
        }
    }

    private func belongsInOpenHead(_ tag: String?) -> Bool {
        guard let tag: String else { return false }
        let isReopened: Bool = rootChild("head") != nil
        return isReopened ? HTMLParser.lateHeadTags.contains(tag) : HTMLParser.headTags.contains(tag)
    }

    private func leavesHeadNoscript(_ tag: String?) -> Bool {
        guard let tag: String else { return true }
        return !tag.hasPrefix("/") && !HTMLParser.headNoscriptTags.contains(tag)
    }

    private func implicitTags(_ tag: String?) {
        while true {
            let openTags: [String] = unfinished.compactMap({ dom.tag(of: $0) })
            if openTags.isEmpty, tag != "html" {
                addTag("html")
            } else if openTags == ["html"], tag != "head", tag != "body", tag != "/html" {
                openSection(for: tag)
            } else if openTags == ["html", "head"], tag != "/head", !belongsInOpenHead(tag) {
                addTag("/head")
            } else if openTags == ["html", "head", "noscript"], !input.isScripting, leavesHeadNoscript(tag) {
                addTag("/noscript")
            } else {
                break
            }
        }
    }

    private func closeIfOpen(_ target: String, stoppedBy stoppers: Set<String>) {
        for idx in stride(from: unfinished.count - 1, through: 0, by: -1) {
            let t: String = dom.tag(of: unfinished[idx]) ?? ""
            // HTML §13.2.4.2: a template bounds every scope.
            if t == "template" || stoppers.contains(t) { return }
            if t == target {
                while unfinished.count > idx {
                    let node: NodeID = unfinished.removeLast()
                    if !unfinished.isEmpty {
                        dom.append(node, to: dom.holder(of: unfinished.last!))
                    }
                }
                return
            }
        }
    }

    // HTML §13.2.6.5: inside SVG and MathML only a script holds text alone.
    private func startOfTextOnly(_ rawTag: String) -> String? {
        let name: String = rawTag.prefix(while: { !$0.isWhitespace && $0 != "/" }).lowercased()
        guard HTMLParser.textOnlyTags.contains(name), input.isScripting || name != "noscript" else { return nil }
        return isInForeignContent && name != "script" ? nil : name
    }

    private enum Markup {
        case tag
        case comment(opening: String, closing: String)
        case cdata
    }

    // HTML §13.2.5.6: before anything else, or at the end of the page, a "<" is ordinary text.
    // §13.2.5.72: only a malformed "<?", "<?xml" and "<?xml-stylesheet" are comments. Saka has no
    // processing instructions, so it keeps every "<?" as a comment.
    private func markup(at i: String.Index) -> Markup? {
        let next: String.Index = body.index(after: i)
        guard next < body.endIndex else { return nil }
        switch body.unicodeScalars[next] {
        case "a"..."z", "A"..."Z": return .tag
        case "!": return declarationMarkup(at: i)
        case "?": return .comment(opening: "<", closing: ">")
        case "/": return endTagMarkup(at: body.index(after: next))
        default: return nil
        }
    }

    // HTML §13.2.5.42: "<!" starts a comment or a DOCTYPE, and in SVG and MathML also a CDATA section.
    // Anything else is a comment up to the next ">".
    private func declarationMarkup(at i: String.Index) -> Markup {
        let rest: Substring = body[i...]
        if rest.hasPrefix("<!--") { return .comment(opening: "<!--", closing: "-->") }
        if rest.prefix("<!doctype".count).lowercased() == "<!doctype" { return .tag }
        if rest.hasPrefix("<![CDATA["), isInForeignContent { return .cdata }
        return .comment(opening: "<!", closing: ">")
    }

    // HTML §13.2.5.7: "</" before anything but a letter or ">" starts a comment, and at the end of the
    // page it is text.
    private func endTagMarkup(at name: String.Index) -> Markup? {
        guard name < body.endIndex else { return nil }
        switch body.unicodeScalars[name] {
        case "a"..."z", "A"..."Z", ">": return .tag
        default: return .comment(opening: "</", closing: ">")
        }
    }

    // HTML §13.2.5.41, §13.2.5.45 and §13.2.5.69: a comment or CDATA section that never closes runs to
    // the end of the page.
    private func readSection(at start: String.Index, opening: String, closing: String) -> (data: String, end: String.Index) {
        let dataStart: String.Index = body.index(start, offsetBy: opening.count)
        var dataEnd: String.Index = dataStart
        while dataEnd < body.endIndex, !body[dataEnd...].hasPrefix(closing) {
            dataEnd = body.index(after: dataEnd)
        }
        let end: String.Index = body.index(dataEnd, offsetBy: closing.count, limitedBy: body.endIndex) ?? body.endIndex
        return (String(body[dataStart..<dataEnd]), end)
    }

    // HTML §13.2.5.11: the name of an end tag ends at a space, "/" or ">".
    private func isEndTag(_ tag: String, at i: String.Index) -> Bool {
        guard body[i] == "<" else { return false }
        let marker: String = "</" + tag
        guard let end: String.Index = body.index(i, offsetBy: marker.count, limitedBy: body.endIndex)
            else { return false }
        guard String(body[i..<end]).lowercased() == marker else { return false }
        if end >= body.endIndex { return true }
        return body[end].isWhitespace || body[end] == "/" || body[end] == ">"
    }
}
