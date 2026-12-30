import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GlobalAttributeTests {
    private static let markup: String = """
        <div id=outer><p id=inner></p></div><a id=link href=/x></a><a id=bare></a><img id=image><object id=object></object><svg id=drawing><g></g></svg>
        """

    // MARK: - Inherited settings

    // HTML §3.2.6.3
    @Test(arguments: [
        ("[outer.translate, inner.translate]", "true,true"), ("outer.setAttribute('translate', 'no'); [outer.translate, inner.translate]", "false,false"),
        ("outer.translate = false; inner.translate = true; [outer.getAttribute('translate'), inner.getAttribute('translate'), inner.translate]", "no,yes,true"),
        ("outer.setAttribute('translate', 'NO'); inner.setAttribute('translate', ''); [outer.translate, inner.translate]", "false,true"),
        ("outer.translate = 0; inner.setAttribute('translate', 'false'); inner.translate", "false"),
        ("outer.translate = false; document.documentElement.append(inner); inner.translate", "true"),
    ])
    func translateComesFromTheParent(code: String, expected: String) {
        expect(code, expected)
    }

    // HTML §6.8.5
    @Test(arguments: [
        ("[outer.spellcheck, inner.spellcheck]", "true,true"), ("outer.spellcheck = false; [outer.getAttribute('spellcheck'), inner.spellcheck]", "false,false"),
        ("outer.spellcheck = false; inner.spellcheck = 1; [inner.getAttribute('spellcheck'), inner.spellcheck]", "true,true"),
        ("outer.setAttribute('spellcheck', 'FALSE'); inner.setAttribute('spellcheck', ''); [outer.spellcheck, inner.spellcheck]", "false,true"),
        ("outer.spellcheck = false; inner.setAttribute('spellcheck', ' true'); inner.spellcheck", "false"),
    ])
    func spellcheckComesFromTheParent(code: String, expected: String) {
        expect(code, expected)
    }

    // An element of another language has neither property, but what is inside of it still inherits.
    @Test func anElementOfAnotherLanguagePassesTheSettingOn() {
        expect("outer.translate = outer.spellcheck = false; outer.append(drawing); drawing.append(inner); ['translate' in drawing, 'spellcheck' in drawing, inner.translate, inner.spellcheck]", "false,false,false,false")
    }

    // MARK: - draggable

    // HTML §6.11.7
    @Test(arguments: [
        ("[outer, link, bare, image, object].map(function (e) { return e.draggable; })", "false,true,false,true,false"),
        ("outer.draggable = true; [outer.getAttribute('draggable'), outer.draggable, inner.draggable]", "true,true,false"),
        ("image.draggable = 0; [image.getAttribute('draggable'), image.draggable]", "false,false"),
        ("link.setAttribute('draggable', 'FALSE'); image.setAttribute('draggable', 'auto'); outer.setAttribute('draggable', ''); [link.draggable, image.draggable, outer.draggable]", "false,true,false"),
    ])
    func linksAndImagesCanBeDragged(code: String, expected: String) {
        expect(code, expected)
    }

    @Test(arguments: ["translate", "spellcheck", "draggable"])
    func otherObjectsAreRefused(name: String) {
        expect("var name = 'none'; try { HTMLElement.prototype.\(name); } catch (error) { name = error.name; } name", "TypeError")
    }

    private func expect(_ code: String, _ expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: Self.markup, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.engine.setGlobal("__code", .string(code))
        let result: String? = js.evaluate("(function () { try { Array.from(document.querySelectorAll('[id]')).forEach(function (e) { window[e.id] = e; }); return String((0, eval)(__code)); } catch (error) { return String(error); } })()")
        #expect(result == expected)
    }
}
