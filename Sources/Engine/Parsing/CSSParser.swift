import Foundation

// MARK: - CSSParseError
enum CSSParseError: Error {
    case parseError
}

// MARK: - Keyframe
struct Keyframe {
    let offset: Double
    let body: [String: String]
}

// MARK: - CSSParser
class CSSParser {
    private let chars: [Character]
    private let origin: CascadeOrigin
    private let media: MediaQuery?
    private var i: Int = 0
    private static let borderStyleKeywords: Set<String> = [
        "none", "hidden", "solid", "dashed", "dotted",
        "double", "groove", "ridge", "inset", "outset",
    ]
    private static let borderWidthKeywords: Set<String> = ["thin", "medium", "thick"]

    init(_ s: String, origin: CascadeOrigin = .author, media: MediaQuery? = nil) {
        self.chars = Array(s)
        self.origin = origin
        self.media = media?.isAlways == true ? nil : media
    }

    private func ruleSelector(_ selector: any CSSSelector, isImportant: Bool, layer: CascadeLayer?) -> any CSSSelector {
        if origin == .author, !isImportant, layer == nil { return selector }
        return OriginSelector(base: selector, origin: origin, isImportant: isImportant, layer: layer)
    }

    private func skipWhitespace() {
        while i < chars.count {
            if chars[i].isWhitespace {
                i += 1
            } else if i + 1 < chars.count && chars[i] == "/" && chars[i + 1] == "*" {
                i += 2
                while i < chars.count {
                    if i + 1 < chars.count && chars[i] == "*" && chars[i + 1] == "/" {
                        i += 2
                        break
                    }
                    i += 1
                }
            } else {
                break
            }
        }
    }

    private func word() throws -> String {
        let start: Int = i
        while i < chars.count {
            let c: Character = chars[i]
            if c.isLetter || c.isNumber || "#-.%_".contains(c) {
                i += 1
            } else {
                break
            }
        }
        guard i > start else {
            throw CSSParseError.parseError
        }
        return String(chars[start..<i])
    }

    private func literal(_ c: Character) throws {
        guard i < chars.count && chars[i] == c else {
            throw CSSParseError.parseError
        }
        i += 1
    }

    private func ignoreUntil(_ targets: Set<Character>) -> Character? {
        while i < chars.count {
            if targets.contains(chars[i]) {
                return chars[i]
            }
            i += 1
        }
        return nil
    }

    private func pair() throws -> (String, String) {
        skipWhitespace()
        let prop: String = try word()
        skipWhitespace()
        try literal(":")
        skipWhitespace()
        if CustomProperties.isCustom(prop) {
            return (prop, rawValue())
        }
        let name: String = prop.lowercased()
        if name == "font-family" || GridDeclaration.names.contains(name) || FlexDeclaration.names.contains(name) || InsetDeclaration.names.contains(name)
            || SizeLimitDeclaration.names.contains(name) || ListDeclaration.names.contains(name) || TableDeclaration.names.contains(name)
            || FontDeclaration.names.contains(name) || name == ContentVisibilityDeclaration.name
        {
            let list: String = rawValue()
            guard !list.isEmpty else { throw CSSParseError.parseError }
            return (name, list)
        }
        var val: String = try word()
        if i < chars.count && chars[i] == "(" {
            val += consumeParentheses()
        }
        if name == "aspect-ratio" {
            val = aspectRatioValue(val)
        }
        return (name, val)
    }

    private func rawValue() -> String {
        let start: Int = i
        var depth: Int = 0
        var quote: Character? = nil
        while i < chars.count {
            let c: Character = chars[i]
            if let open = quote {
                if c == "\\" {
                    i = min(i + 2, chars.count)
                    continue
                }
                if c == open {
                    quote = nil
                }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == "(" || c == "[" || c == "{" {
                depth += 1
            } else if c == ")" || c == "]" || c == "}" {
                if depth == 0 && c == "}" { break }
                depth = max(0, depth - 1)
            } else if depth == 0 && (c == ";" || c == "!") {
                break
            }
            i += 1
        }
        return String(chars[start..<i]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func aspectRatioValue(_ first: String) -> String {
        var tokens: [String] = [first]
        skipWhitespace()
        while i < chars.count && chars[i] != ";" && chars[i] != "}" {
            if chars[i] == "/" {
                tokens.append("/")
                i += 1
                skipWhitespace()
                continue
            }
            guard let token = try? word() else { break }
            tokens.append(token)
            skipWhitespace()
        }
        return tokens.joined(separator: " ")
    }

    private func consumeParentheses() -> String {
        let start: Int = i
        var depth: Int = 0
        while i < chars.count {
            if chars[i] == "(" {
                depth += 1
                i += 1
            } else if chars[i] == ")" {
                depth -= 1
                i += 1
                if depth == 0 { break }
            } else {
                i += 1
            }
        }
        return String(chars[start..<i])
    }

    private static let boxSides: [String] = ["top", "right", "bottom", "left"]

    private static func expand(shorthand: String, tokens: [String]) -> [String: String]? {
        // CSS Cascading 4 §3.2: Saka keeps no earlier origin, so it does not take "all: revert", which would wipe the styles of the browser away.
        if shorthand == "all", tokens.count != 1 || !["initial", "inherit", "unset"].contains(tokens[0].lowercased()) { return [:] }
        // CSS Cascading 4 §3: a keyword for all properties goes to every longhand of a shorthand.
        if tokens.count == 1, WideKeyword(tokens[0]) != nil, isShortHand(shorthand) {
            let names: [String] = longhandNames(of: shorthand)
            return Dictionary(uniqueKeysWithValues: (names.isEmpty ? [shorthand] : names).map({ ($0, tokens[0]) }))
        }
        switch shorthand {
        case "background": return expandBackground(tokens)
        case "border": return expandBorder(tokens, into: boxSides.map({ "border-\($0)" }))
        case "border-top", "border-right", "border-bottom", "border-left":
            return expandBorder(tokens, into: [shorthand])
        case "border-width": return expandBox(tokens, prefix: "border", suffix: "-width")
        case "border-style": return expandBox(tokens, prefix: "border", suffix: "-style")
        case "border-color": return expandBox(tokens, prefix: "border", suffix: "-color")
        case "outline": return expandBorder(tokens, into: ["outline"])
        case "margin": return expandBox(tokens, prefix: "margin", suffix: "")
        case "padding": return expandBox(tokens, prefix: "padding", suffix: "")
        default: return nil
        }
    }

    private static func expandBackground(_ tokens: [String]) -> [String: String] {
        var props: [String: String] = [:]
        for token in tokens where token != "," {
            if token.lowercased().hasPrefix("url(") {
                props["background-image"] = token
            } else if cssColorToRGB(token) != nil {
                props["background-color"] = token
            }
        }
        return props
    }

    private static func expandBorder(_ tokens: [String], into prefixes: [String]) -> [String: String] {
        var part: [String: String] = [:]
        for token in tokens {
            // CSS Backgrounds 3 §3.3: a <line-width> is a non-negative length or thin, medium, or
            // thick. Lengths start with a digit or ".", and a bare 0 is a length too; colors never
            // start that way.
            let startsLikeLength: Bool = token.first.map({ $0.isNumber || $0 == "." }) ?? false
            if startsLikeLength || borderWidthKeywords.contains(token) {
                part["width"] = token
            } else if borderStyleKeywords.contains(token) {
                part["style"] = token
            } else {
                part["color"] = token
            }
        }
        var props: [String: String] = [:]
        for prefix in prefixes {
            for (name, value) in part {
                props["\(prefix)-\(name)"] = value
            }
        }
        return props
    }

    /// CSS Backgrounds 3 §3.3: a missing bottom copies top, and a missing
    /// left copies right. Margin and padding are spread the same way here.
    private static func expandBox(_ tokens: [String], prefix: String, suffix: String) -> [String: String] {
        let top: String = tokens[0]
        let right: String = tokens.count > 1 ? tokens[1] : top
        let bottom: String = tokens.count > 2 ? tokens[2] : top
        let left: String = tokens.count > 3 ? tokens[3] : right
        var props: [String: String] = [:]
        for (side, value) in zip(boxSides, [top, right, bottom, left]) {
            props["\(prefix)-\(side)\(suffix)"] = value
        }
        return props
    }

    private static let shorthands: Set<String> = [
        "all", "border", "outline", "margin", "padding", "background", "transition", "animation",
        "border-top", "border-right", "border-bottom", "border-left",
        "border-width", "border-style", "border-color",
    ]

    private static func isShortHand(_ prop: String) -> Bool {
        return shorthands.contains(prop)
    }

    static func longhandNames(of shorthand: String) -> [String] {
        let edges: [String] = ["width", "style", "color"]
        switch shorthand {
        case "all": return StyleText.resetByAll
        case "background": return ["background-color", "background-image"]
        case "border": return boxSides.flatMap({ side in edges.map({ "border-\(side)-\($0)" }) })
        case "border-top", "border-right", "border-bottom", "border-left":
            return edges.map({ "\(shorthand)-\($0)" })
        case "border-width", "border-style", "border-color":
            let edge: Substring = shorthand.dropFirst("border-".count)
            return boxSides.map({ "border-\($0)-\(edge)" })
        case "outline": return edges.map({ "outline-\($0)" })
        case "margin", "padding": return boxSides.map({ "\(shorthand)-\($0)" })
        case InsetDeclaration.shorthand: return InsetDeclaration.edges
        case ListDeclaration.shorthand: return ListDeclaration.longhandNames
        case FontDeclaration.shorthand: return FontDeclaration.longhandNames
        case _ where FlexDeclaration.shorthands.contains(shorthand): return FlexDeclaration.longhandNames(of: shorthand)
        default: return GridDeclaration.longhandNames(of: shorthand)
        }
    }

    static func longhands(of shorthand: String, value: String) -> [String: String]? {
        if GridDeclaration.shorthands.contains(shorthand) { return GridDeclaration.longhands(of: shorthand, value: value) }
        if FlexDeclaration.shorthands.contains(shorthand) { return FlexDeclaration.longhands(of: shorthand, value: value) }
        if shorthand == ListDeclaration.shorthand { return ListDeclaration.longhands(of: shorthand, value: value) }
        if shorthand == FontDeclaration.shorthand { return FontDeclaration.longhands(of: shorthand, value: value) }
        if shorthand == InsetDeclaration.shorthand { return InsetDeclaration.longhands(of: shorthand, value: value) }
        let parser: CSSParser = CSSParser(value)
        let tokens: [String] = parser.shorthandTokens()
        parser.skipWhitespace()
        guard !tokens.isEmpty, parser.i == parser.chars.count else { return nil }
        return expand(shorthand: shorthand, tokens: tokens)
    }

    private func shorthandTokens() -> [String] {
        var tokens: [String] = []
        skipWhitespace()
        while i < chars.count && chars[i] != ";" && chars[i] != "}" {
            if chars[i] == "," {
                tokens.append(",")
                i += 1
                skipWhitespace()
                continue
            }
            guard var t = try? word() else { break }
            if i < chars.count && chars[i] == "(" {
                t += consumeParentheses()
            }
            tokens.append(t)
            skipWhitespace()
        }
        return tokens
    }

    func bodyParts() -> (normal: [String: String], important: [String: String]) {
        var normal: [String: String] = [:]
        var important: [String: String] = [:]

        while i < chars.count && chars[i] != "}" {
            if let (prop, val) = try? pair() {
                var tokens: [String] = [val]
                if CSSParser.isShortHand(prop) {
                    tokens.append(contentsOf: shorthandTokens())
                }

                skipWhitespace()
                var isImportant: Bool = false
                if i < chars.count && chars[i] == "!" {
                    i += 1
                    if let keyword = try? word(), keyword.lowercased() == "important" {
                        isImportant = true
                    }
                }

                let pendingLonghands: [String] = CSSParser.longhandNames(of: prop)
                if !pendingLonghands.isEmpty, tokens.contains(where: CustomProperties.containsVar) {
                    let pending: String = PendingSubstitution(
                        shorthand: prop,
                        value: tokens.joined(separator: " ")
                    ).cascaded
                    for name in pendingLonghands {
                        isImportant ? (important[name] = pending) : (normal[name] = pending)
                    }
                } else if GridDeclaration.names.contains(prop), !CustomProperties.containsVar(val) {
                    for (k, v) in GridDeclaration.longhands(of: prop, value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if FlexDeclaration.names.contains(prop), !CustomProperties.containsVar(val) {
                    for (k, v) in FlexDeclaration.longhands(of: prop, value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if InsetDeclaration.names.contains(prop), !CustomProperties.containsVar(val) {
                    for (k, v) in InsetDeclaration.longhands(of: prop, value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if ListDeclaration.names.contains(prop), !CustomProperties.containsVar(val) {
                    for (k, v) in ListDeclaration.longhands(of: prop, value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if TableDeclaration.names.contains(prop), !CustomProperties.containsVar(val) {
                    for (k, v) in TableDeclaration.longhands(of: prop, value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if FontDeclaration.names.contains(prop), !CustomProperties.containsVar(val) {
                    for (k, v) in FontDeclaration.longhands(of: prop, value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if SizeLimitDeclaration.names.contains(prop), !CustomProperties.containsVar(val) {
                    for (k, v) in SizeLimitDeclaration.longhands(of: prop, value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if prop == ContentVisibilityDeclaration.name, !CustomProperties.containsVar(val) {
                    for (k, v) in ContentVisibilityDeclaration.longhands(value: val) ?? [:] {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else if let expanded = CSSParser.expand(shorthand: prop, tokens: tokens) {
                    for (k, v) in expanded {
                        isImportant ? (important[k] = v) : (normal[k] = v)
                    }
                } else {
                    let fullVal: String = tokens.joined(separator: " ")
                    isImportant ? (important[prop] = fullVal) : (normal[prop] = fullVal)
                }
                skipWhitespace()
                _ = try? literal(";")
                skipWhitespace()
            } else {
                let found: Character? = ignoreUntil([";", "}"])
                if found == ";" {
                    _ = try? literal(";")
                    skipWhitespace()
                } else {
                    break
                }
            }
        }
        return (normal, important)
    }

    func body() -> [String: String] {
        let parts: (normal: [String : String], important: [String : String]) = bodyParts()
        return parts.normal.merging(parts.important) { _, imp in imp }
    }

    // CSS Syntax §4.3.8: a backslash starts an escape unless a newline follows it.
    private func startsEscape(at index: Int) -> Bool {
        return index + 1 < chars.count && chars[index] == "\\" && !chars[index + 1].isNewline
    }

    // CSS Syntax §4.3.7: up to six hex digits name a code point and one whitespace after
    // them ends the escape; any other character after the backslash stands for itself.
    private func escapedCharacter() -> Character {
        i += 1
        var hex: String = ""
        while i < chars.count, hex.count < 6, chars[i].isHexDigit {
            hex.append(chars[i])
            i += 1
        }
        guard !hex.isEmpty else {
            let literal: Character = chars[i]
            i += 1
            return literal
        }
        if i < chars.count, chars[i].isWhitespace { i += 1 }
        guard let value: UInt32 = UInt32(hex, radix: 16), value != 0,
            let scalar: Unicode.Scalar = Unicode.Scalar(value)
        else { return "\u{FFFD}" }
        return Character(scalar)
    }

    // CSS Syntax §4.3.12: an ident is letters, digits, "-", "_", any non-ASCII
    // character, and escapes. Tailwind relies on escapes for names like "md:hidden".
    private func identifier() -> String? {
        var result: String = ""
        while i < chars.count {
            let c: Character = chars[i]
            if c.isLetter || c.isNumber || c == "-" || c == "_" || !c.isASCII {
                result.append(c)
                i += 1
            } else if startsEscape(at: i) {
                result.append(escapedCharacter())
            } else {
                break
            }
        }
        return result.isEmpty ? nil : result
    }

    private func attributeSelector() -> (any CSSSelector)? {
        i += 1
        skipWhitespace()
        guard let name = try? word() else { return nil }
        skipWhitespace()

        var value: String? = nil
        if i < chars.count && chars[i] == "=" {
            i += 1
            skipWhitespace()
            guard let v = quotedOrWord() else { return nil }
            value = v
            skipWhitespace()
        }

        guard (try? literal("]")) != nil else { return nil }
        return AttributeSelector(attribute: name.lowercased(), value: value)
    }

    private func quotedOrWord() -> String? {
        guard i < chars.count else { return nil }
        let quote: Character = chars[i]
        guard quote == "\"" || quote == "'" else { return try? word() }
        i += 1
        let start: Int = i
        while i < chars.count && chars[i] != quote { i += 1 }
        guard i < chars.count else { return nil }
        let text: String = String(chars[start..<i])
        i += 1
        return text
    }

    private func parseCompoundSelector() -> (any CSSSelector)? {
        var parts: [any CSSSelector] = []

        if i < chars.count && chars[i] == "*" {
            i += 1
            parts.append(UniversalSelector())
        } else if let tag = identifier() {
            parts.append(TagSelector(tag: tag.lowercased()))
        }

        while i < chars.count, ".#[:".contains(chars[i]) {
            let marker: Character = chars[i]
            if marker == "[" {
                guard let attr = attributeSelector() else { return TagSelector(tag: "") }
                parts.append(attr)
                continue
            }
            i += 1
            guard marker == ":" else {
                guard let name = identifier() else { return TagSelector(tag: "") }
                parts.append(marker == "." ? ClassSelector(cls: name) : IDSelector(id: name))
                continue
            }
            guard let keyword = try? word() else { break }
            if keyword == "has" {
                guard (try? literal("(")) != nil else { break }
                skipWhitespace()
                let combinator: Combinator = combinator()
                skipWhitespace()
                let inner: any CSSSelector = selector()
                skipWhitespace()
                _ = try? literal(")")
                if combinator != .descendant && inner is ComplexSelector { return TagSelector(tag: "") }
                parts.append(HasSelector(inner: inner, combinator: combinator))
            } else if keyword == "is" || keyword == "where" {
                guard (try? literal("(")) != nil else { return TagSelector(tag: "") }
                skipWhitespace()
                guard let list = try? selectorList(), (try? literal(")")) != nil else {
                    return TagSelector(tag: "")
                }
                parts.append(IsSelector(alternatives: list, keepsSpecificity: keyword == "is"))
            } else if keyword == "not" {
                guard (try? literal("(")) != nil else { return TagSelector(tag: "") }
                skipWhitespace()
                guard let list = try? selectorList(), (try? literal(")")) != nil,
                    let negation: NotSelector = NotSelector(rejecting: list)
                else { return TagSelector(tag: "") }
                parts.append(negation)
            } else if keyword.lowercased() == "scope" {
                parts.append(ScopeSelector())
            } else if keyword == "host" {
                guard (try? literal("(")) != nil else {
                    parts.append(HostSelector(argument: nil))
                    continue
                }
                skipWhitespace()
                guard let argument: any CSSSelector = parseCompoundSelector() else { return TagSelector(tag: "") }
                skipWhitespace()
                guard (try? literal(")")) != nil else { return TagSelector(tag: "") }
                parts.append(HostSelector(argument: argument))
            } else {
                let isKnown: Bool = PseudoclassSelector.supported.contains(keyword.lowercased())
                let base: any CSSSelector =
                    parts.isEmpty
                    ? (isKnown ? UniversalSelector() as any CSSSelector : TagSelector(tag: ""))
                    : (parts.count == 1 ? parts[0] : SelectorSequence(selectors: parts))
                parts = [PseudoclassSelector(pseudoclass: keyword.lowercased(), base: base)]
            }
        }

        guard !parts.isEmpty else { return nil }
        return parts.count == 1 ? parts[0] : SelectorSequence(selectors: parts)
    }

    private func combinator() -> Combinator {
        guard i < chars.count, let combinator: Combinator = Combinator(chars[i]) else { return .descendant }
        i += 1
        return combinator
    }

    func selector() -> any CSSSelector {
        guard let first = parseCompoundSelector() else {
            return TagSelector(tag: "")
        }

        var parts: [any CSSSelector] = [first]
        var combinators: [Combinator] = []
        skipWhitespace()
        while i < chars.count && chars[i] != "{" && chars[i] != ")" {
            let start: Int = i
            let combinator: Combinator = combinator()
            skipWhitespace()
            guard let compound = parseCompoundSelector() else {
                i = start
                if combinator != .descendant { return TagSelector(tag: "") }
                break
            }
            parts.append(compound)
            combinators.append(combinator)
            skipWhitespace()
        }

        return parts.count == 1 ? parts[0] : ComplexSelector(selectors: parts, combinators: combinators)
    }

    func selectorList() throws -> [any CSSSelector] {
        var selectors: [any CSSSelector] = [selector()]
        skipWhitespace()
        while i < chars.count && chars[i] == "," {
            i += 1
            skipWhitespace()
            guard i < chars.count, chars[i] != "{", chars[i] != "}", chars[i] != "," else {
                throw CSSParseError.parseError
            }
            selectors.append(selector())
            skipWhitespace()
        }
        return selectors
    }

    private func parseKeyframeOffset() throws -> Double {
        skipWhitespace()
        let w: String = try word()
        switch w.lowercased() {
        case "from": return 0.0
        case "to": return 1.0
        default:
            guard w.hasSuffix("%"), let pct = Double(w.dropLast()) else {
                throw CSSParseError.parseError
            }
            return pct / 100.0
        }
    }

    private func skipBlock() {
        var depth: Int = 1
        while i < chars.count {
            if chars[i] == "{" {
                depth += 1
            } else if chars[i] == "}" {
                depth -= 1
                if depth == 0 {
                    i += 1
                    return
                }
            }
            i += 1
        }
    }

    // CSS Syntax 3 §5.5.2: an at-rule ends at a semicolon or after its block, and a nested
    // one also before the "}" of the rule around it. Strings and parentheses hide all three.
    private func skipAtRule(isNested: Bool) {
        while i < chars.count {
            let c: Character = chars[i]
            if c == "\"" || c == "'" {
                skipString()
            } else if c == "(" {
                skipParentheses()
            } else if c == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                skipWhitespace()
            } else if c == "}", isNested {
                return
            } else {
                i += 1
                if c == ";" { return }
                if c == "{" {
                    skipBlock()
                    return
                }
            }
        }
    }

    private func skipString() {
        let quote: Character = chars[i]
        i += 1
        while i < chars.count {
            let c: Character = chars[i]
            i = min(i + (c == "\\" ? 2 : 1), chars.count)
            if c == quote { return }
        }
    }

    private func skipParentheses() {
        var depth: Int = 0
        while i < chars.count {
            let c: Character = chars[i]
            if c == "\"" || c == "'" {
                skipString()
                continue
            }
            i = min(i + (c == "\\" ? 2 : 1), chars.count)
            if c == "(" { depth += 1 }
            if c == ")" { depth -= 1 }
            if depth == 0 { return }
        }
    }

    // MARK: - Groups

    private static let deepestGroup: Int = 64

    private struct RuleGroup {
        var media: MediaQuery? = nil
        var layer: CascadeLayer? = nil
    }

    private struct Sheet {
        var rules: [RuleIndex.Rule] = []
        var keyframes: [String: [Keyframe]] = [:]
        var groups: [RuleGroup] = []
    }

    private func readAtRule(in group: RuleGroup, into sheet: inout Sheet) throws {
        i += 1
        skipWhitespace()
        let keyword: String = ((try? word()) ?? "").lowercased()
        var inner: RuleGroup = group
        switch keyword {
        case "media":
            let query: MediaQuery = MediaQuery.parse(prelude())
            guard !query.isNever else { throw CSSParseError.parseError }
            if !query.isAlways { inner.media = query.nested(in: group.media) }
        case "supports":
            guard SupportsCondition.evaluate(prelude()) == true else { throw CSSParseError.parseError }
        case "layer":
            let layers: [CascadeLayer] = try layerNames().map({ $0.nested(in: group.layer) })
            let opensBlock: Bool = i < chars.count && chars[i] == "{"
            guard opensBlock ? layers.count < 2 : !layers.isEmpty else { throw CSSParseError.parseError }
            let declared: [CascadeLayer] = layers.isEmpty ? [CascadeLayer.unnamed().nested(in: group.layer)] : layers
            if !opensBlock { try literal(";") }
            for layer: CascadeLayer in declared {
                let nothing: any CSSSelector = ruleSelector(TagSelector(tag: ""), isImportant: false, layer: layer)
                sheet.rules.append((group.media, nothing, [:]))
            }
            guard opensBlock else { return }
            inner.layer = declared[0]
        case "keyframes":
            try readKeyframes(into: &sheet)
            return
        default:
            throw CSSParseError.parseError
        }
        guard sheet.groups.count < Self.deepestGroup else { throw CSSParseError.parseError }
        try literal("{")
        sheet.groups.append(inner)
    }

    // CSS Cascade 5 §6.4.2: a layer name is identifiers joined by periods.
    private func layerNames() throws -> [CascadeLayer] {
        var layers: [CascadeLayer] = []
        skipWhitespace()
        guard i < chars.count, chars[i] != "{", chars[i] != ";" else { return [] }
        while true {
            var path: [String] = []
            repeat {
                if !path.isEmpty { i += 1 }
                guard let name: String = identifier(), path.count < Self.deepestGroup else { throw CSSParseError.parseError }
                path.append(name)
            } while i < chars.count && chars[i] == "."
            layers.append(CascadeLayer(path: path))
            skipWhitespace()
            guard i < chars.count, chars[i] == "," else { return layers }
            i += 1
            skipWhitespace()
        }
    }

    private func prelude() -> String {
        var text: String = ""
        while i < chars.count, chars[i] != "{", chars[i] != ";" {
            let start: Int = i
            if chars[i] == "(" {
                skipParentheses()
            } else if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                skipWhitespace()
                text += " "
                continue
            } else {
                i += 1
            }
            text += String(chars[start..<i])
        }
        return text
    }

    private func readKeyframes(into sheet: inout Sheet) throws {
        skipWhitespace()
        let name: String = try word()
        skipWhitespace()
        try literal("{")
        var frames: [Keyframe] = []
        while i < chars.count && chars[i] != "}" {
            let offset: Double = try parseKeyframeOffset()
            skipWhitespace()
            try literal("{")
            skipWhitespace()
            let parts: (normal: [String : String], important: [String : String]) = bodyParts()
            try literal("}")
            skipWhitespace()
            frames.append(Keyframe(offset: offset, body: parts.normal))
        }
        try literal("}")
        sheet.keyframes[name] = frames
    }

    private func readStyleRule(in group: RuleGroup, into sheet: inout Sheet) throws {
        let selectors: [any CSSSelector] = try selectorList()
        try literal("{")
        skipWhitespace()
        let parts: (normal: [String : String], important: [String : String]) = bodyParts()
        try literal("}")
        for sel in selectors {
            if !parts.normal.isEmpty {
                sheet.rules.append((group.media, ruleSelector(sel, isImportant: false, layer: group.layer), parts.normal))
            }
            if !parts.important.isEmpty {
                sheet.rules.append((group.media, ruleSelector(sel, isImportant: true, layer: group.layer), parts.important))
            }
        }
    }

    // MARK: - Stylesheet

    func parse() -> (
        rules: [RuleIndex.Rule], keyframes: [String: [Keyframe]]
    ) {
        var sheet: Sheet = Sheet()
        skipWhitespace()
        while i < chars.count {
            let start: Int = i
            let group: RuleGroup = sheet.groups.last ?? RuleGroup(media: media)
            do {
                if chars[i] == "@" {
                    try readAtRule(in: group, into: &sheet)
                } else if chars[i] == "}", !sheet.groups.isEmpty {
                    i += 1
                    sheet.groups.removeLast()
                } else {
                    try readStyleRule(in: group, into: &sheet)
                }
            } catch {
                recover(from: start, isNested: !sheet.groups.isEmpty)
            }
            skipWhitespace()
        }
        return (sheet.rules, sheet.keyframes)
    }

    private func recover(from start: Int, isNested: Bool) {
        if chars[start] == "@" {
            i = start
            skipAtRule(isNested: isNested)
            return
        }
        guard let found: Character = ignoreUntil(["{", "}"]) else { return }
        if found == "}", isNested { return }
        i += 1
        if found == "{" { skipBlock() }
    }
}
