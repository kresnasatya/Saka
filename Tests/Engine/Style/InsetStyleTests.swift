import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InsetStyleTests {
    private static let edges: [String] = ["top", "right", "bottom", "left"]

    private func page(css: String) -> LayoutTestPage {
        return LayoutTestPage(
            html: #"<html><body><div id="x">a</div></body></html>"#,
            rules: "html, body { display: block; } #x { font-size: 20px; \(css) }"
        )
    }

    private func computed(_ name: String, css: String) -> String {
        return page(css: css).style(name)
    }

    private func edges(css: String) -> String {
        let page: LayoutTestPage = page(css: css)
        return Self.edges.map({ page.style($0) }).joined(separator: ",")
    }

    private func onEveryEdge(_ value: String) -> String {
        return Self.edges.map({ "\($0): \(value);" }).joined(separator: " ")
    }

    // MARK: - Values

    // CSS Position 3 §3.1
    @Test(arguments: [
        ("auto", "auto"), ("0", "0px"), ("5px", "5px"), ("-9999px", "-9999px"), ("50%", "50%"), ("-10%", "-10%"), ("2em", "40px"), ("AUTO", "auto"), ("7PX", "7px"),
        ("calc(100% - 5px)", "calc(100% - 5px)"), ("calc(5px - 20px)", "-15px"), ("5px /* a */", "5px"), ("initial", "auto"), ("unset", "auto"),
    ])
    func everyEdgeIsRead(value: String, expected: String) {
        #expect(edges(css: onEveryEdge(value)) == Array(repeating: expected, count: 4).joined(separator: ","))
    }

    @Test(arguments: ["nonsense", "5", "5zz", "5px 6px", "infpx", "nan%", "5px)", "5px / 6px", "none", "\"5px\""])
    func aWrongValueKeepsTheOneBefore(value: String) {
        #expect(edges(css: onEveryEdge("3px") + onEveryEdge(value)) == "3px,3px,3px,3px")
    }

    // CSS Position 3 §3.2
    @Test(arguments: [
        ("0", "0px 0px 0px 0px"), ("1px 2%", "1px 2% 1px 2%"), ("1px auto 3px", "1px auto 3px auto"), ("1px 2px 3px 4px", "1px 2px 3px 4px"), ("calc(1px + 1px)-5px", "2px -5px 2px -5px"),
        ("1px; left: 9px", "1px 1px 1px 9px"), ("1px !important; inset: 2px", "1px 1px 1px 1px"),
    ])
    func insetSetsAllEdges(value: String, expected: String) {
        #expect(edges(css: "inset: \(value)") == expected.replacingOccurrences(of: " ", with: ","))
    }

    @Test(arguments: ["1px 2px 3px 4px 5px", "1px red", "", "1px, 2px", "1px 2px 3px nonsense"])
    func aWrongInsetKeepsTheOneBefore(value: String) {
        #expect(edges(css: "inset: 8px; inset: \(value)") == "8px,8px,8px,8px")
    }

    @Test(arguments: [("inset: 1px", "1px"), ("inset: 1px 2px", "1px 2px"), ("top: 1px", "1px auto auto"), ("", "auto")])
    func insetIsGivenBack(css: String, expected: String) {
        #expect(computed("inset", css: css) == expected)
    }

    @Test func variablesAreFilledIn() {
        #expect(computed("bottom", css: "--a: 4px; bottom: var(--a)") == "4px")
        #expect(computed("bottom", css: "--a: 4px 6px; inset: var(--a) 5px") == "5px")
        #expect(computed("right", css: "--a: nonsense; right: var(--a)") == "auto")
    }
}
