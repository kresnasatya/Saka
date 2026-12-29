// MARK: - TagCategory

enum TagCategory {
    static let foreignRoots: Set<String> = ["svg", "math"]

    static let headings: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]

    // HTML §13.2.6: MathML text integration points and HTML integration points
    static let integrationPoints: Set<String> = [
        "mi", "mo", "mn", "ms", "mtext", "annotation-xml", "foreignobject", "desc", "title",
    ]

    // HTML §13.2.6.5: these start tags end an SVG or MathML element that is still open.
    static let endsForeignContent: Set<String> = headings.union([
        "b", "big", "blockquote", "body", "br", "center", "code", "dd", "div", "dl", "dt", "em", "embed", "head", "hr",
        "i", "img", "li", "listing", "menu", "meta", "nobr", "ol", "p", "pre", "ruby", "s", "small", "span", "strong",
        "strike", "sub", "sup", "table", "tt", "u", "ul", "var",
    ])

    // HTML §13.2.4.2 "have a particular element in scope"
    static let scopeBounds: Set<String> = integrationPoints.union([
        "applet", "caption", "html", "table", "td", "th", "marquee", "object", "select", "template",
    ])

    // HTML §13.2.4.2 "Special"
    static let special: Set<String> = scopeBounds.union(headings).union([
        "address", "area", "article", "aside", "base", "basefont", "bgsound", "blockquote", "body", "br", "button",
        "center", "col", "colgroup", "dd", "details", "dir", "div", "dl", "dt", "embed", "fieldset", "figcaption",
        "figure", "footer", "form", "frame", "frameset", "head", "header", "hgroup", "hr", "iframe", "img", "input",
        "keygen", "li", "link", "listing", "main", "menu", "meta", "nav", "noembed", "noframes", "noscript", "ol",
        "p", "param", "plaintext", "pre", "script", "search", "section", "source", "style", "summary", "tbody",
        "textarea", "tfoot", "thead", "tr", "track", "ul", "wbr", "xmp",
    ])

    // HTML §13.2.4.2 "Formatting"
    static let formatting: Set<String> = [
        "a", "b", "big", "code", "em", "font", "i", "nobr", "s", "small", "strike", "strong", "tt", "u",
    ]

    // HTML §13.2.4.3: formatting outside of these does not go on inside, nor the other way round.
    static let boundsFormatting: Set<String> = ["applet", "object", "marquee", "template", "td", "th", "caption"]

    // HTML §13.2.6.4.4, §13.2.6.4.7 and §13.2.6.4.9: before these, formatting that has ended does not start again.
    static let leavesFormatting: Set<String> = closesParagraph.subtracting(["xmp"]).union(closedInTable).union([
        "base", "basefont", "bgsound", "body", "col", "frame", "frameset", "head", "iframe", "link", "meta", "noembed", "noframes",
        "noscript", "param", "rb", "rp", "rt", "rtc", "script", "source", "style", "template", "textarea", "title", "track",
    ])

    // HTML §13.2.6.4.7: the start tags that close a p.
    static let closesParagraph: Set<String> = headings.union([
        "address", "article", "aside", "blockquote", "center", "details", "dialog", "dir", "div", "dl", "fieldset",
        "figcaption", "figure", "footer", "header", "hgroup", "main", "menu", "nav", "ol", "p", "search", "section",
        "summary", "ul", "pre", "listing", "form", "li", "dd", "dt", "plaintext", "hr", "xmp",
    ])

    // HTML §13.2.6.4.7: the end tags that count when their element is in scope.
    static let closedInScope: Set<String> = [
        "address", "article", "aside", "blockquote", "button", "center", "details", "dialog", "dir", "div", "dl",
        "fieldset", "figcaption", "figure", "footer", "header", "hgroup", "listing", "main", "menu", "nav", "ol",
        "pre", "search", "section", "select", "summary", "ul", "dd", "dt", "applet", "marquee", "object",
    ]

    // HTML §13.2.6.4.9 to §13.2.6.4.15: the end tags that count when their element is in table scope.
    static let closedInTable: Set<String> = [
        "table", "caption", "colgroup", "tbody", "tfoot", "thead", "tr", "td", "th",
    ]

    static let sections: Set<String> = ["tbody", "tfoot", "thead"]

    // HTML §13.2.6.1 "foster parenting"
    static let tableStructure: Set<String> = sections.union(["table", "tr"])

    // HTML §13.2.6.4.9 to §13.2.6.4.14: the elements that may hold a part of a table.
    static func holders(of part: String) -> Set<String> {
        switch part {
        case "td", "th": return ["tr"]
        case "tr": return sections
        case "col": return ["colgroup"]
        default: return ["table"]
        }
    }

    // HTML §13.2.6.3 "Closing elements that have implied end tags"
    static let implied: Set<String> = ["dd", "dt", "li", "optgroup", "option", "p", "rb", "rp", "rt", "rtc"]

    // HTML §13.2.6.4.9 to §13.2.6.4.15: what a new part of a table closes.
    static func closedParts(by tag: String) -> Set<String>? {
        switch tag {
        case "col": return ["td", "th", "caption", "tr", "tbody", "tfoot", "thead"]
        case "td", "th": return ["td", "th", "caption", "colgroup"]
        case "tr": return ["td", "th", "caption", "colgroup", "tr"]
        case "tbody", "tfoot", "thead", "caption", "colgroup":
            return ["td", "th", "caption", "colgroup", "tr", "tbody", "tfoot", "thead"]
        default: return nil
        }
    }
}
