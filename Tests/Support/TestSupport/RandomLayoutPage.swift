import Foundation
import Testing

@testable import Engine

// MARK: - RandomLayoutPage

@MainActor
struct RandomLayoutPage {
    let makePage: @MainActor () -> LayoutTestPage
    let ids: [String]
    let changes: [(String, [String])]
    var tolerance: Double = 0

    func change(times: Int, seed start: UInt64) throws {
        let page: LayoutTestPage = makePage()
        var seed: UInt64 = start
        func random(_ count: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(count))
        }
        for step: Int in 0..<times {
            let change: (String, [String]) = changes[random(changes.count)]
            let id: String = ids[random(ids.count)]
            let value: String = change.1[random(change.1.count)]
            let element: ElementRef = try #require(page.firstElement(id: id), "seed \(start), step \(step)")
            setInlineStyle(element, property: change.0, value: value)
            page.frame.setNeedsStyle(element.ref)
            page.frame.render()
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page, within: tolerance)
        }
    }
}

// MARK: - Pages

extension RandomLayoutPage {
    static let sizeLimits: RandomLayoutPage = RandomLayoutPage(
        makePage: {
            BoxPage(
                "<div id=x>some text to break here<div id=y><div id=k></div>loose</div></div><div id=g><p id=h>one</p><p id=t>two</p><img id=i width=60 height=40></div><p>end</p>",
                "#i { display: block; } #g { display: grid; grid-template-columns: 1fr auto; }"
            ).page
        },
        ids: ["c", "x", "y", "g", "h", "t", "i", "k"],
        changes: [
            ("width", ["auto", "70px", "50%", "120%"]), ("height", ["auto", "10px", "70px"]), ("min-width", ["auto", "0", "90px", "60%"]), ("max-width", ["none", "40px", "80%"]), ("min-height", ["auto", "35px", "50%"]), ("max-height", ["none", "15px", "50%"]),
            ("margin-left", ["auto", "auto", "5px"]), ("margin-right", ["auto", "auto", "0"]), ("margin-top", ["auto", "4px"]), ("margin-bottom", ["auto", "0"]), ("box-sizing", ["content-box", "border-box"]), ("padding", ["0", "6px"]),
        ]
    )

    static let percentSpacing: RandomLayoutPage = RandomLayoutPage(
        makePage: { BoxPage.percentSpacing().page },
        ids: ["c", "a", "p", "b", "f", "g", "g1", "g2", "x", "x1", "x2", "t", "t1", "s", "i", "end"],
        changes: [
            ("margin", ["0", "5%", "10% 2%", "-3%", "auto"]), ("margin-left", ["4%", "3px"]), ("margin-bottom", ["6%", "0"]), ("padding", ["0", "3%", "calc(2% + 1px)"]), ("padding-top", ["5%", "0"]), ("width", ["auto", "90px", "50%"]), ("zoom", ["1", "1", "2"]),
            ("display", ["block", "block", "flex", "grid", "inline", "inline-block", "none"]), ("position", ["static", "static", "relative", "absolute"]), ("float", ["none", "none", "left"]), ("box-sizing", ["content-box", "border-box"]), ("align-items", ["normal", "center"]), ("color", ["red", "blue"]),
        ],
        tolerance: 0.000_001
    )

    static let absoluteBoxes: RandomLayoutPage = RandomLayoutPage(
        makePage: { LayoutTestPage.absoluteBoxes() },
        ids: ["a", "b", "c", "d", "e", "x", "y", "z", "g", "w", "intro"],
        changes: [
            ("position", ["static", "relative", "absolute", "absolute"]), ("left", ["auto", "10px", "30%"]), ("right", ["auto", "4px"]), ("top", ["auto", "7px", "40%"]), ("bottom", ["auto", "6px", "20%"]), ("width", ["auto", "90px", "50%"]), ("height", ["auto", "35px", "50%"]), ("transform", ["none", "translate(3px, 4px)"]),
            ("display", ["block", "inline", "none", "grid"]), ("padding", ["0", "8px"]), ("margin-top", ["0", "9px"]), ("float", ["none", "left"]), ("font-size", ["12px", "24px"]), ("overflow", ["visible", "hidden"]),
        ]
    )

    nonisolated static let flexBoxStyles: [String] = [
        "flex-direction: row", "flex-direction: column", "flex-direction: column; height: 300px", "flex-flow: wrap; width: 130px", "flex-flow: column wrap; height: 90px",
    ]

    static func flexBoxes(_ box: String) -> RandomLayoutPage {
        return RandomLayoutPage(
            makePage: { GridPage.flexBoxes(box).page },
            ids: ["a", "b", "c", "e", "f", "in", "q", "e1", "e2", "grid"],
            changes: [
                ("width", ["auto", "40px", "150px", "50%"]), ("height", ["auto", "10px", "70px", "50%"]), ("min-height", ["auto", "0", "30px"]), ("max-height", ["none", "40px"]), ("display", ["block", "flex", "flex", "grid", "none"]), ("flex", ["1", "none", "0 1 auto", "2 3 30px", "1 1 0px"]), ("flex-flow", ["row", "column", "row wrap", "row-reverse wrap-reverse", "column wrap", "column-reverse wrap-reverse"]), ("order", ["0", "1", "-1"]), ("align-content", ["normal", "center", "end"]), ("min-width", ["auto", "0", "60px"]), ("max-width", ["none", "50px"]),
                ("gap", ["0", "7px"]), ("padding-left", ["0", "9px"]), ("margin", ["0", "9px"]), ("justify-content", ["normal", "center", "space-between"]), ("align-items", ["normal", "center", "end"]), ("align-self", ["auto", "stretch", "center"]), ("margin", ["auto", "0 auto", "0"]), ("font-size", ["10px", "25px"]), ("overflow", ["visible", "hidden"]),
            ],
            tolerance: 0.000_001
        )
    }

    static let formattingContexts: [RandomLayoutPage] = [
        RandomLayoutPage(
            makePage: {
                BoxPage(
                    "<div id=f>float me</div><div id=x>some text to break here<div id=y><div id=k></div>loose</div><img id=i width=60 height=40></div><div id=g><p id=h>one</p><p>two</p></div><p id=p>a <img id=j width=30 height=20> <input id=q> <button id=u>Go on</button> b</p>",
                    "#f { float: left; } #i { display: block; } #g { display: grid; grid-template-columns: 1fr auto; } #q { width: 50px; }"
                ).page
            },
            ids: ["c", "x", "y", "f", "g", "h", "i", "j", "q", "k", "u", "p"],
            changes: formattingChanges
        ),
        RandomLayoutPage(
            makePage: {
                BoxPage(
                    "<p id=a>one</p><p id=b>two two</p><div id=x><p id=h>three</p></div>loose<input id=q><img id=i width=30 height=20><button id=u>Go on</button><div id=e><p id=f>x</p><p id=y>y</p></div>",
                    "#c { display: flex; gap: 4px; } #e { display: flex; } #b { flex: 1; } #q { width: 40px; }"
                ).page
            },
            ids: ["c", "a", "b", "x", "h", "q", "i", "u", "e", "f", "y"],
            changes: formattingChanges
        ),
    ]

    private static let formattingChanges: [(String, [String])] = [
        ("width", ["auto", "70px"]), ("height", ["auto", "10px", "70px"]), ("max-height", ["none", "30px"]), ("margin", ["0", "8px", "0 auto"]), ("padding", ["0", "6px"]), ("position", ["static", "relative", "absolute"]), ("inset", ["auto", "0"]), ("display", ["block", "block", "grid", "flex", "none", "inline"]),
        ("float", ["none", "left", "right"]), ("clear", ["none", "both"]), ("zoom", ["1", "2"]), ("overflow", ["visible", "hidden"]), ("direction", ["ltr", "rtl"]), ("font-size", ["10px", "20px"]), ("white-space", ["normal", "nowrap"]),
    ]
}

// MARK: - Pages other tests use too

extension GridPage {
    static func flexBoxes(_ box: String = "") -> GridPage {
        return GridPage(
            "<p id=\"a\">one</p><p id=\"b\">two two</p><div id=\"c\"><p id=\"in\">three</p></div>loose<input id=\"q\"><div id=\"e\"><p id=\"e1\">x</p><p id=\"e2\">y</p></div><p id=\"f\">last</p>",
            css: "#e { display: flex; } #b { flex: 1; } #q { width: 40px; } .wide { width: 200px; }",
            box: "display: flex; gap: 4px; \(box)"
        )
    }
}

extension LayoutTestPage {
    static func absoluteBoxes() -> LayoutTestPage {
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
}
