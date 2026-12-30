import Foundation

// MARK: - DeclarationSupport

enum DeclarationSupport {
    private static let lineStyles: Set<String> = [
        "none", "hidden", "solid", "dashed", "dotted", "double", "groove", "ridge", "inset", "outset",
    ]
    private static let animated: Set<String> = ["transition", "animation"]
    private static let unreadable: String = "?"

    // CSS Conditional 3 §6.1: a declaration is supported when it is accepted and works to a
    // usable level.
    static func supports(_ name: String, _ value: String) -> Bool {
        if CustomProperties.isCustom(name) { return true }
        let property: String = name.lowercased()
        guard !value.isEmpty else { return false }
        // CSS Cascading 4 §7.3: every property takes these keywords.
        if property != "all", WideKeyword(value) != nil { return StyleText.isKnown(property) }
        if animated.contains(property) { return true }
        if FlexDeclaration.names.contains(property) { return FlexDeclaration.longhands(of: property, value: value) != nil }
        if GridDeclaration.names.contains(property) { return GridDeclaration.longhands(of: property, value: value) != nil }
        if InsetDeclaration.names.contains(property) { return InsetDeclaration.longhands(of: property, value: value) != nil }
        if ListDeclaration.names.contains(property) { return ListDeclaration.supports(property, value) }
        if TableDeclaration.names.contains(property) { return TableDeclaration.supports(property, value) }
        if SizeLimitDeclaration.names.contains(property) { return SizeLimitDeclaration.longhands(of: property, value: value) != nil }
        if let longhands: [String: String] = CSSParser.longhands(of: property, value: value) {
            return !longhands.isEmpty && longhands.allSatisfy({ supports($0.key, $0.value) })
        }
        if property == FontDeclaration.lineHeight { return FontDeclaration.longhands(of: property, value: value) != nil }
        guard let known: StyleProperty = StyleProperty(cssName: property) else { return false }
        return accepts(value.lowercased(), for: known, named: property)
    }

    private static func accepts(_ value: String, for property: StyleProperty, named name: String) -> Bool {
        switch property {
        case .display: return ["inline", "block", "list-item", "flex", "grid", "table", "none"].contains(value) || LayoutStyle.TablePart(rawValue: value) != nil || LayoutStyle.Inside(rawValue: value) != nil
        case .position: return ["static", "relative", "absolute"].contains(value)
        case .overflow: return ["visible", "hidden", "clip", "scroll", "auto"].contains(value)
        case .borderStyle, .outlineStyle: return lineStyles.contains(value)
        case .color, .backgroundColor, .borderColor, .outlineColor: return BrowserColor.parse(value) != nil
        case .fontFamily: return true
        case .textAlign: return value != TextAlign.justify.rawValue && TextAlign(rawValue: value) != nil
        default: return initialValues(of: property).contains(value) || changesStyle(value, named: name)
        }
    }

    private static func changesStyle(_ value: String, named name: String) -> Bool {
        return style(name, value) != style(name, unreadable)
    }

    private static func style(_ name: String, _ value: String) -> ComputedStyle {
        return ComputedStyleParser.parse([name: value], parent: nil, document: .initial).style
    }

    private static func initialValues(of property: StyleProperty) -> Set<String> {
        switch property {
        case .marginTop, .marginRight, .marginBottom, .marginLeft, .paddingTop, .paddingRight, .paddingBottom, .paddingLeft:
            return ["0", "0px"]
        case .opacity: return ["1"]
        case .objectFit: return ["fill"]
        case .visibility, .contentVisibility: return ["visible"]
        case .boxSizing: return ["content-box"]
        case .direction: return ["ltr"]
        case .fontStyle, .fontWeight, .whiteSpace, .mixBlendMode, .zoom: return ["normal"]
        case .width, .height, .aspectRatio, .zIndex, .backgroundSize, .imageRendering: return ["auto"]
        case .float, .clear, .backgroundImage, .transform, .filter: return ["none"]
        default: return []
        }
    }
}
