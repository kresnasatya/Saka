import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS 2.1 §9.4.1: an absolutely positioned box keeps its floats inside and the others outside.
@Suite(.serialized)
@MainActor
struct AbsoluteFloatTests {
    nonisolated static let sequences: [String] = [
        "c.float=left; intro.float=left; b.position=absolute",
        "d.float=left; a.position=absolute; g.float=left; d.width=50%",
        "e.padding=8px; x.position=relative; x.float=left; d.position=absolute; e.float=left; c.padding=8px",
        "z.float=left; intro.float=left; c.position=absolute; c.display=grid; z.position=static; d.height=35px",
        "w.position=static; g.display=block; a.position=absolute; e.float=left; w.float=left; d.display=none",
        "c.float=left; a.position=absolute; b.display=inline; g.float=left; b.display=grid",
        "w.position=static; g.display=block; a.position=absolute; e.float=left; w.float=left; b.display=none",
        "d.float=left; d.height=35px; e.left=10px",
        "intro.float=left; b.position=absolute; b.position=static",
        "intro.float=left; b.position=absolute; b.position=static; b.position=absolute; b.position=relative",
        "d.float=left; c.position=absolute; c.position=static",
        "x.position=static; y.position=static; z.position=static; c.float=left; b.position=absolute; b.position=static",
    ]

    private func makePage() -> LayoutTestPage {
        return LayoutTestPage(
            html: """
                <html><body><p id="before">before</p>
                <div id="a"><p id="intro">intro</p><div id="b"><div id="c">text <b id="d">bold <span id="x">badge</span></b> more<p id="e">block</p><div id="y"><div id="z">deep</div></div></div></div><p>end</p></div>
                <div id="g"><div id="g1">one</div><div id="w"></div><div id="g2">two</div></div><p>after</p></body></html>
                """,
            rules: """
                html, body, div, p { display: block; } #a { position: relative; width: 400px; } #g { display: grid; grid-template-columns: 1fr 1fr; }
                #x { position: absolute; right: 5px; } #y { position: absolute; left: 10px; top: 50%; padding: 4px; } #z { position: absolute; left: 50%; top: 3px; } #w { position: absolute; right: 0; top: 2px; width: 9px; height: 9px; }
                """
        )
    }

    @Test(arguments: sequences)
    func floatsStayOnTheirSide(sequence: String) throws {
        let page: LayoutTestPage = makePage()
        for step: String in sequence.components(separatedBy: "; ") {
            let parts: [String] = step.components(separatedBy: CharacterSet(charactersIn: ".="))
            let element: ElementRef = try #require(page.firstElement(id: parts[0]))
            setInlineStyle(element, property: parts[1], value: parts[2])
            page.frame.setNeedsStyle(element.ref)
            page.frame.render()
            let dirty: [LayoutID] = treeToList(page.tree, page.tree.rootID).filter({ (id: LayoutID) -> Bool in
                LayoutField.allCases.contains(where: { page.tree.isUsed($0, at: id) && page.tree.isDirty($0, at: id) })
            })
            try #require(dirty.isEmpty, "after \(step)")
            expectIncrementalMatchesFull(page)
        }
    }
}
