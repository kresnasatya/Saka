// MARK: - PropertyValue

// CSS 2.1 §4.2: a declaration with an illegal value is ignored, and so is one that Saka cannot read.
// A value that Saka knows but treats like the initial one is kept, so that it still replaces an older one.
enum PropertyValue {
    private typealias Reader = @Sendable (String) -> Bool

    private static let units: RelativeLengths = RelativeLengths(font: TextStyle.initial.font, document: .initial)

    private static let lists: Set<String> = [
        "overflow", "background-image", "background-size", "transform", "filter", "cursor",
        "border-radius", "border-top-left-radius", "border-top-right-radius", "border-bottom-right-radius", "border-bottom-left-radius",
    ]

    // MARK: - Reading

    static func holdsOneWord(_ name: String) -> Bool {
        return readers[name] != nil && !lists.contains(name)
    }

    static func normalized(_ value: String, for name: String) -> String? {
        guard let reads: Reader = readers[name], WideKeyword(value) == nil, !CustomProperties.containsVar(value) else { return value }
        let text: String = GridValueScanner.normalized(value)
        guard reads(text) else { return nil }
        return name == "background-image" ? value : text
    }

    static func normalized(_ longhands: [String: String]) -> [String: String]? {
        var found: [String: String] = longhands
        for (name, value): (String, String) in longhands {
            guard let text: String = normalized(value, for: name) else { return nil }
            found[name] = text
        }
        return found
    }

    // MARK: - Properties

    private static let readers: [String: Reader] = {
        var readers: [String: Reader] = [
            "display": { isDisplay($0) },
            "position": keywords("static", "relative", "absolute", "fixed", "sticky"),
            "float": keywords("none", "left", "right", "inline-start", "inline-end"),
            "clear": keywords("none", "left", "right", "both", "inline-start", "inline-end"),
            "overflow": keywords("visible", "hidden", "clip", "scroll", "auto"),
            "content-visibility": keywords("visible", "hidden", "auto"),
            "z-index": { $0 == "auto" || Int($0) != nil },
            "box-sizing": keywords("content-box", "border-box"),
            "aspect-ratio": { $0 == "auto" || AspectRatio(css: $0) != nil },
            "zoom": { $0 == "normal" || isPositiveNumber($0) || isPercentage($0) },
            "visibility": { TextStyle.Visibility(rawValue: $0) != nil },
            "font-size": { FontDeclaration.isSize($0) },
            "font-style": keywords("normal", "italic", "oblique"),
            "font-weight": { $0 == "normal" || FontDeclaration.isWeight($0) },
            "white-space": keywords("normal", "nowrap", "pre", "pre-wrap", "pre-line"),
            "direction": keywords("ltr", "rtl"),
            "text-align": { TextAlign(rawValue: $0) != nil },
            "background-image": { $0 == "none" || $0.hasPrefix("url(") || $0.contains("gradient(") },
            "background-size": { ["auto", "cover", "contain"].contains($0) || isPositiveLength($0) },
            "image-rendering": keywords("auto", "high-quality", "crisp-edges", "pixelated", "smooth"),
            "object-fit": keywords("fill", "contain", "cover", "none", "scale-down"),
            "opacity": { Double($0)?.isFinite == true || isPercentage($0) },
            "mix-blend-mode": { blendModes.contains($0) },
            "transform": { $0 == "none" || isCall($0, of: transforms) },
            "filter": { $0 == "none" || isCall($0, of: filters) },
            "cursor": { cursors.contains($0) },
            "pointer-events": { pointerEvents.contains($0) },
        ]
        for name: String in ["width", "height"] {
            readers[name] = { ["auto", "min-content", "max-content", "fit-content"].contains($0) || isPositiveLength($0) }
        }
        for side: String in ["top", "right", "bottom", "left"] {
            readers["margin-\(side)"] = { $0 == "auto" || isLength($0) }
            readers["padding-\(side)"] = { isPositiveLength($0) }
        }
        for edge: String in ["border-top", "border-right", "border-bottom", "border-left", "outline"] {
            readers["\(edge)-width"] = { ["thin", "medium", "thick"].contains($0) || !isPercentage($0) && isPositiveLength($0) }
            readers["\(edge)-style"] = { lineStyles.contains($0) }
            readers["\(edge)-color"] = { isColor($0) }
        }
        for name: String in lists where name.hasSuffix("radius") { readers[name] = { isPositiveLength($0) } }
        for name: String in ["color", "background-color"] { readers[name] = { isColor($0) } }
        return readers
    }()

    // MARK: - Keywords

    private static func keywords(_ words: String...) -> Reader {
        let known: Set<String> = Set(words)
        return { known.contains($0) }
    }

    private static let displays: Set<String> = ["block", "inline", "list-item", "flow-root", "flex", "grid", "table", "none", "contents"]
    private static let lineStyles: Set<String> = ["none", "hidden", "solid", "dashed", "dotted", "double", "groove", "ridge", "inset", "outset"]
    private static let transforms: Set<String> = [
        "matrix", "matrix3d", "perspective", "translate", "translatex", "translatey", "translatez", "translate3d", "scale", "scalex", "scaley", "scalez", "scale3d",
        "rotate", "rotatex", "rotatey", "rotatez", "rotate3d", "skew", "skewx", "skewy",
    ]
    private static let filters: Set<String> = [
        "url", "blur", "brightness", "contrast", "drop-shadow", "grayscale", "hue-rotate", "invert", "opacity", "saturate", "sepia",
    ]
    private static let blendModes: Set<String> = [
        "normal", "multiply", "screen", "overlay", "darken", "lighten", "color-dodge", "color-burn", "hard-light", "soft-light", "difference", "exclusion",
        "hue", "saturation", "color", "luminosity", "plus-lighter", "destination-in",
    ]
    private static let cursors: Set<String> = [
        "auto", "default", "none", "context-menu", "help", "pointer", "progress", "wait", "cell", "crosshair", "text", "vertical-text", "alias", "copy", "move",
        "no-drop", "not-allowed", "grab", "grabbing", "e-resize", "n-resize", "ne-resize", "nw-resize", "s-resize", "se-resize", "sw-resize", "w-resize",
        "ew-resize", "ns-resize", "nesw-resize", "nwse-resize", "col-resize", "row-resize", "all-scroll", "zoom-in", "zoom-out",
    ]
    private static let pointerEvents: Set<String> = [
        "auto", "none", "visiblepainted", "visiblefill", "visiblestroke", "visible", "painted", "fill", "stroke", "bounding-box", "all",
    ]

    private static func isDisplay(_ value: String) -> Bool {
        return displays.contains(value) || LayoutStyle.Inside(rawValue: value) != nil || LayoutStyle.TablePart(rawValue: value) != nil
    }

    private static func isCall(_ value: String, of names: Set<String>) -> Bool {
        return value.firstIndex(of: "(").map({ names.contains(String(value[..<$0])) }) ?? false
    }

    // MARK: - Numbers and colors

    private static func isColor(_ value: String) -> Bool {
        return value == "currentcolor" || BrowserColor.parse(value) != nil
    }

    private static func isLength(_ value: String) -> Bool {
        return units.signedLength(value) != nil || FontDeclaration.isAbsoluteLength(value.first == "-" ? String(value.dropFirst()) : value)
    }

    private static func isPositiveLength(_ value: String) -> Bool {
        return units.positiveLength(value) != nil || FontDeclaration.isAbsoluteLength(value)
    }

    private static func isPositiveNumber(_ value: String) -> Bool {
        return Double(value).map({ $0.isFinite && $0 >= 0 }) ?? false
    }

    private static func isPercentage(_ value: String) -> Bool {
        return value.hasSuffix("%") && isPositiveNumber(String(value.dropLast()))
    }
}
