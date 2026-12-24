import Testing

@testable import Engine

@Suite struct AtRuleRecoveryTests {
    private func rules(_ css: String) -> [(media: MediaQuery?, body: [String: String])] {
        CSSParser(css).parse().rules.filter({ !$0.2.isEmpty }).map({ (media: $0.0, body: $0.2) })
    }

    // CSS Syntax 3 §5.5.2: an at-rule ends at its semicolon or after its block.
    @Test(arguments: [
        #"@import "a.css";"#, "@import url(a.css);", #"@charset "utf-8";"#, "@layer base, theme;", "@namespace svg url(http://a/);",
        "@import url(https://fonts.example/css2?family=Inter:wght@400;700&display=swap);", #"@import url("a;b{c}.css") screen;"#,
        #"@import "a;{b}.css";"#, #"@import 'it\';s.css';"#, "@import /* ; { */ 'a.css';", "@import url(a.css) supports(display: grid) (width > 1px);",
        "@import 'a.css';@import 'b.css';", " @import 'a.css' ;\n", "@unknown;", "@;", "@import url(a\\);b.css);",
        "@font-face { font-family: a; src: url(a.woff) }", "@supports (display: grid) { p { color: blue } }", "@container (width > 1px) { p { color: blue } }", "@media print { p { color: blue } }",
        "@page { margin: 1px }", "@keyframes a { nonsense { color: blue } p { color: blue } }",
    ])
    func theNextRuleSurvives(atRule: String) {
        let parsed: [(media: MediaQuery?, body: [String: String])] = rules("\(atRule)p{color:red}i{color:green}")

        #expect(parsed.map({ $0.body }) == [["color": "red"], ["color": "green"]])
        #expect(parsed.allSatisfy({ $0.media == nil }))
    }

    @Test(arguments: ["@layer a;", "@import 'a.css';", "@supports (a: b) { p { color: blue } }", "@broken"])
    func anAtRuleInsideMediaStaysInside(atRule: String) {
        let parsed: [(media: MediaQuery?, body: [String: String])] = rules(
            "@media (max-width: 9px){i{color:green}\(atRule)}p{color:red}"
        )

        #expect(parsed.map({ $0.body }) == [["color": "green"], ["color": "red"]])
        #expect(parsed.map({ $0.media }) == [MediaQuery.parse("(max-width: 9px)"), nil])
    }

    @Test func rulesAfterAnAtRuleInsideMediaKeepTheMedia() {
        let parsed: [(media: MediaQuery?, body: [String: String])] = rules("@media (max-width: 9px){@layer a;p{color:red}}")

        #expect(parsed.map({ $0.media }) == [MediaQuery.parse("(max-width: 9px)")])
    }

    @Test(arguments: ["@import", "@import 'a.css'", "@import 'a.css", "@import url(a.css", "@media print {", "@", "@import 'a\\"])
    func anUnfinishedAtRuleEndsTheSheet(atRule: String) {
        #expect(rules("p{color:red}\(atRule)").map({ $0.body }) == [["color": "red"]])
    }
}
