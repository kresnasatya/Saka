import Foundation

@testable import Engine

// MARK: - GridPage

@MainActor
struct GridPage {
    let page: LayoutTestPage

    init(_ content: String, css: String, box: String = "") {
        self.page = LayoutTestPage(
            html: "<html><body><div id=\"grid\">\(content)</div></body></html>",
            rules: "html, body, div, p, li { display: block; } #grid { display: grid; width: 300px; \(box) } \(css)"
        )
    }

    var tree: LayoutTree { page.tree }

    func element(_ id: String) -> ElementRef {
        guard let element: ElementRef = page.firstElement(id: id) else { preconditionFailure("no element \(id)") }
        return element
    }

    func box(_ id: String) -> LayoutID {
        guard let box: LayoutID = element(id).ref.layoutID else { preconditionFailure("no box for \(id)") }
        return box
    }

    // MARK: - Rectangles

    // "x y width height" of the border box, from the content edge of the grid.
    func rect(_ id: String, in container: String = "grid") -> String {
        let origin: Rect = tree.contentRect(box(container))
        let rect: Rect = tree.selfRect(box(id))
        return [rect.left - origin.left, rect.top - origin.top, rect.right - rect.left, rect.bottom - rect.top]
            .map({ (value: CGFloat) -> String in (value * 100).rounded().truncatingRemainder(dividingBy: 100) == 0 ? String(Int(value.rounded())) : String(format: "%.2f", Double(value)) })
            .joined(separator: " ")
    }

    func rects(_ ids: String) -> [String] {
        return ids.split(separator: " ").map({ rect(String($0)) })
    }

    // MARK: - Changes

    func setStyle(_ id: String, _ property: String, _ value: String) {
        let element: ElementRef = element(id)
        setInlineStyle(element, property: property, value: value)
        page.frame.setNeedsStyle(element.ref)
        page.frame.render()
    }

    func run(_ code: String) {
        page.frame.js.run(script: "change", code: "function $(id) { return document.getElementById(id); } \(code)")
        page.frame.render()
    }

    func enableScripts() {
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
    }
}
