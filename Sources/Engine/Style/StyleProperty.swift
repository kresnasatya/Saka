import Foundation

// MARK: - StyleProperty

enum StyleProperty: UInt8, CaseIterable {
    case display, position, float, clear, overflow, zIndex, contentVisibility
    case gridTemplateColumns, rowGap, columnGap
    case gridColumnStart, gridColumnEnd, gridRowStart, gridRowEnd
    case alignItems, justifyItems, alignSelf, justifySelf
    case flexDirection, flexWrap, justifyContent, alignContent, flexGrow, flexShrink, flexBasis, order
    case borderSpacing, borderCollapse, tableLayout, verticalAlign
    case width, height, boxSizing, minWidth, minHeight, maxWidth, maxHeight, aspectRatio
    case marginTop, marginRight, marginBottom, marginLeft
    case paddingTop, paddingRight, paddingBottom, paddingLeft
    case top, right, bottom, left, zoom
    case borderWidth, borderStyle, borderColor, borderRadius
    case outlineWidth, outlineStyle, outlineColor
    case color, visibility, fontFamily, fontSize, fontStyle, fontWeight, whiteSpace, direction, textAlign, lineHeight, listStyleType, listStylePosition
    case backgroundColor, backgroundImage, backgroundSize, imageRendering, objectFit
    case opacity, mixBlendMode, transform, filter

    init?(cssName: String) {
        switch cssName {
        case "display": self = .display
        case "position": self = .position
        case "float": self = .float
        case "clear": self = .clear
        case "overflow": self = .overflow
        case "z-index": self = .zIndex
        case "content-visibility": self = .contentVisibility
        case "grid-template-columns": self = .gridTemplateColumns
        case "row-gap": self = .rowGap
        case "column-gap": self = .columnGap
        case "grid-column-start": self = .gridColumnStart
        case "grid-column-end": self = .gridColumnEnd
        case "grid-row-start": self = .gridRowStart
        case "grid-row-end": self = .gridRowEnd
        case "align-items": self = .alignItems
        case "justify-items": self = .justifyItems
        case "align-self": self = .alignSelf
        case "justify-self": self = .justifySelf
        case "flex-direction": self = .flexDirection
        case "flex-wrap": self = .flexWrap
        case "flex-grow": self = .flexGrow
        case "flex-shrink": self = .flexShrink
        case "flex-basis": self = .flexBasis
        case "justify-content": self = .justifyContent
        case "align-content": self = .alignContent
        case "order": self = .order
        case "border-spacing": self = .borderSpacing
        case "border-collapse": self = .borderCollapse
        case "table-layout": self = .tableLayout
        case "vertical-align": self = .verticalAlign
        case "width": self = .width
        case "height": self = .height
        case "box-sizing": self = .boxSizing
        case "min-width": self = .minWidth
        case "min-height": self = .minHeight
        case "max-width": self = .maxWidth
        case "max-height": self = .maxHeight
        case "aspect-ratio": self = .aspectRatio
        case "margin-top": self = .marginTop
        case "margin-right": self = .marginRight
        case "margin-bottom": self = .marginBottom
        case "margin-left": self = .marginLeft
        case "padding-top": self = .paddingTop
        case "padding-right": self = .paddingRight
        case "padding-bottom": self = .paddingBottom
        case "padding-left": self = .paddingLeft
        case "top": self = .top
        case "right": self = .right
        case "bottom": self = .bottom
        case "left": self = .left
        case "zoom": self = .zoom
        case "border-width", "border-top-width", "border-right-width",
            "border-bottom-width", "border-left-width":
            self = .borderWidth
        case "border-style", "border-top-style", "border-right-style",
            "border-bottom-style", "border-left-style":
            self = .borderStyle
        case "border-color", "border-top-color", "border-right-color",
            "border-bottom-color", "border-left-color":
            self = .borderColor
        case "border-radius", "border-top-left-radius", "border-top-right-radius",
            "border-bottom-right-radius", "border-bottom-left-radius":
            self = .borderRadius
        case "outline-width": self = .outlineWidth
        case "outline-style": self = .outlineStyle
        case "outline-color": self = .outlineColor
        case "color": self = .color
        case "visibility": self = .visibility
        case "font-family": self = .fontFamily
        case "font-size": self = .fontSize
        case "font-style": self = .fontStyle
        case "font-weight": self = .fontWeight
        case "white-space": self = .whiteSpace
        case "direction": self = .direction
        case "text-align": self = .textAlign
        case "line-height": self = .lineHeight
        case "list-style-type": self = .listStyleType
        case "list-style-position": self = .listStylePosition
        case "background-color": self = .backgroundColor
        case "background-image": self = .backgroundImage
        case "background-size": self = .backgroundSize
        case "image-rendering": self = .imageRendering
        case "object-fit": self = .objectFit
        case "opacity": self = .opacity
        case "mix-blend-mode": self = .mixBlendMode
        case "transform": self = .transform
        case "filter": self = .filter
        default: return nil
        }
    }

    var cssName: String {
        switch self {
        case .display: return "display"
        case .position: return "position"
        case .float: return "float"
        case .clear: return "clear"
        case .overflow: return "overflow"
        case .zIndex: return "z-index"
        case .contentVisibility: return "content-visibility"
        case .gridTemplateColumns: return "grid-template-columns"
        case .rowGap: return "row-gap"
        case .columnGap: return "column-gap"
        case .gridColumnStart: return "grid-column-start"
        case .gridColumnEnd: return "grid-column-end"
        case .gridRowStart: return "grid-row-start"
        case .gridRowEnd: return "grid-row-end"
        case .alignItems: return "align-items"
        case .justifyItems: return "justify-items"
        case .alignSelf: return "align-self"
        case .justifySelf: return "justify-self"
        case .flexDirection: return "flex-direction"
        case .flexWrap: return "flex-wrap"
        case .flexGrow: return "flex-grow"
        case .flexShrink: return "flex-shrink"
        case .flexBasis: return "flex-basis"
        case .justifyContent: return "justify-content"
        case .alignContent: return "align-content"
        case .order: return "order"
        case .borderSpacing: return "border-spacing"
        case .borderCollapse: return "border-collapse"
        case .tableLayout: return "table-layout"
        case .verticalAlign: return "vertical-align"
        case .width: return "width"
        case .height: return "height"
        case .boxSizing: return "box-sizing"
        case .minWidth: return "min-width"
        case .minHeight: return "min-height"
        case .maxWidth: return "max-width"
        case .maxHeight: return "max-height"
        case .aspectRatio: return "aspect-ratio"
        case .marginTop: return "margin-top"
        case .marginRight: return "margin-right"
        case .marginBottom: return "margin-bottom"
        case .marginLeft: return "margin-left"
        case .paddingTop: return "padding-top"
        case .paddingRight: return "padding-right"
        case .paddingBottom: return "padding-bottom"
        case .paddingLeft: return "padding-left"
        case .top: return "top"
        case .right: return "right"
        case .bottom: return "bottom"
        case .left: return "left"
        case .zoom: return "zoom"
        case .borderWidth: return "border-width"
        case .borderStyle: return "border-style"
        case .borderColor: return "border-color"
        case .borderRadius: return "border-radius"
        case .outlineWidth: return "outline-width"
        case .outlineStyle: return "outline-style"
        case .outlineColor: return "outline-color"
        case .color: return "color"
        case .visibility: return "visibility"
        case .fontFamily: return "font-family"
        case .fontSize: return "font-size"
        case .fontStyle: return "font-style"
        case .fontWeight: return "font-weight"
        case .whiteSpace: return "white-space"
        case .direction: return "direction"
        case .textAlign: return "text-align"
        case .lineHeight: return "line-height"
        case .listStyleType: return "list-style-type"
        case .listStylePosition: return "list-style-position"
        case .backgroundColor: return "background-color"
        case .backgroundImage: return "background-image"
        case .backgroundSize: return "background-size"
        case .imageRendering: return "image-rendering"
        case .objectFit: return "object-fit"
        case .opacity: return "opacity"
        case .mixBlendMode: return "mix-blend-mode"
        case .transform: return "transform"
        case .filter: return "filter"
        }
    }
}

// MARK: - Property sets

extension StyleProperty {
    static let paintOnly: StylePropertySet = [
        .color, .visibility, .backgroundColor, .backgroundImage, .backgroundSize,
        .borderColor, .borderRadius,
        .outlineColor, .outlineStyle, .outlineWidth,
        .filter, .mixBlendMode, .opacity, .transform, .zIndex,
        .imageRendering, .objectFit, .listStyleType, .listStylePosition,
    ]

    static let paintStyle: StylePropertySet = [
        .backgroundColor, .backgroundImage, .backgroundSize,
        .borderColor, .borderStyle, .borderWidth, .borderRadius,
        .color, .visibility, .filter, .imageRendering, .mixBlendMode,
        .objectFit, .opacity,
        .outlineColor, .outlineStyle, .outlineWidth,
        .transform, .zIndex, .listStyleType, .listStylePosition, .contentVisibility,
    ]

    static let all: StylePropertySet = StylePropertySet(allCases)

    static let inherited: StylePropertySet = [
        .color, .visibility, .fontFamily, .fontSize, .fontStyle, .fontWeight, .whiteSpace, .direction, .textAlign, .lineHeight, .listStyleType, .listStylePosition,
    ]

    var affectsLayout: Bool {
        return !StyleProperty.paintOnly.contains(self)
    }
}
