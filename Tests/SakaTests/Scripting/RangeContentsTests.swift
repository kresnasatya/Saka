import Testing

@testable import Engine
@testable import TestSupport

// DOM §5.6
@Suite(.serialized)
@MainActor
struct RangeContentsTests {
    nonisolated private static let whole: String = "<p id=\"p\">abcdef<b id=\"b\">bold</b>tail</p><!--note--><p id=\"q\">second</p>"

    // Each row: the range, what is taken, what is left, and where the range is afterwards.
    nonisolated private static let cases: [(String, String, String, String)] = [
        ("make(t, 1, t, 4)", "bcd", "<p id=\"p\">aef<b id=\"b\">bold</b>tail</p><!--note--><p id=\"q\">second</p>", "t,1-t,1"),
        ("make(p, 1, p, 2)", "<b id=\"b\">bold</b>", "<p id=\"p\">abcdeftail</p><!--note--><p id=\"q\">second</p>", "p,1-p,1"),
        ("make(t, 4, tail, 2)", "ef<b id=\"b\">bold</b>ta", "<p id=\"p\">abcdil</p><!--note--><p id=\"q\">second</p>", "p,1-p,1"),
        ("make(t, 4, bold, 2)", "ef<b id=\"b\">bo</b>", "<p id=\"p\">abcd<b id=\"b\">ld</b>tail</p><!--note--><p id=\"q\">second</p>", "p,1-p,1"),
        ("make(bold, 2, second, 3)", "<p id=\"p\"><b id=\"b\">ld</b>tail</p><!--note--><p id=\"q\">sec</p>", "<p id=\"p\">abcdef<b id=\"b\">bo</b></p><p id=\"q\">ond</p>", "box,1-box,1"),
        ("make(p, 2, q, 1)", "<p id=\"p\">tail</p><!--note--><p id=\"q\">second</p>", "<p id=\"p\">abcdef<b id=\"b\">bold</b></p><p id=\"q\"></p>", "box,1-box,1"),
        ("make(p, 1, bold, 2)", "<b id=\"b\">bo</b>", "<p id=\"p\">abcdef<b id=\"b\">ld</b>tail</p><!--note--><p id=\"q\">second</p>", "p,1-p,1"),
        ("make(bold, 2, p, 3)", "<b id=\"b\">ld</b>tail", "<p id=\"p\">abcdef<b id=\"b\">bo</b></p><!--note--><p id=\"q\">second</p>", "p,2-p,2"),
        ("make(note, 1, note, 3)", "<!--ot-->", "<p id=\"p\">abcdef<b id=\"b\">bold</b>tail</p><!--ne--><p id=\"q\">second</p>", "note,1-note,1"),
        ("make(box, 0, box, 3)", whole, "", "box,0-box,0"), ("make(t, 3, t, 3)", "", whole, "t,3-t,3"),
    ]

    @Test(arguments: cases)
    func contentsAreExtracted(range: String, taken: String, left: String, place: String) {
        #expect(RangePage.value("var r = \(range), f = r.extractContents(); [f instanceof DocumentFragment, html(f), box.innerHTML, show(r)].join('|')") == "true|\(taken)|\(left)|\(place)")
    }

    @Test(arguments: cases)
    func contentsAreDeleted(range: String, taken: String, left: String, place: String) {
        #expect(RangePage.value("var r = \(range), x = r.deleteContents(); [x, box.innerHTML, show(r)].join('|')") == "|\(left)|\(place)")
    }

    @Test(arguments: cases)
    func contentsAreCopied(range: String, taken: String, left: String, place: String) {
        #expect(RangePage.value("var r = \(range), was = show(r), f = r.cloneContents(); [html(f), box.innerHTML, show(r) === was].join('|')") == "\(taken)|\(Self.whole)|true")
    }

    @Test func extractingMovesTheNodesThemselves() {
        #expect(RangePage.value("var f = make(p, 1, q, 0).extractContents(); [f.firstChild === p, f.firstChild.firstChild === b, f.childNodes[1] === note].join()") == "false,true,true")
    }

    @Test func aDoctypeCannotBeTaken() {
        #expect(RangePage.value("var o = new DOMParser().parseFromString('<!DOCTYPE html><p>x', 'text/html'), r = o.createRange(); r.selectNodeContents(o); [caught(function () { r.extractContents(); }), caught(function () { r.cloneContents(); }), o.childNodes.length].join()") == "HierarchyRequestError,HierarchyRequestError,2")
    }

    // MARK: - Inserting

    @Test(arguments: [
        ("make(t, 2, t, 2)", "document.createElement('u')", "ab<u></u>cdef<b id=\"b\">bold</b>tail", "t,2-p,2"), ("make(t, 2, t, 4)", "document.createElement('u')", "ab<u></u>cdef<b id=\"b\">bold</b>tail", "t,2-#text,2"), ("make(p, 1, p, 1)", "new Text('new')", "abcdefnew<b id=\"b\">bold</b>tail", "p,1-p,2"),
        ("make(p, 3, p, 3)", "tail", "abcdef<b id=\"b\">bold</b>tail", "p,2-p,3"), ("make(p, 1, p, 2)", "b", "abcdef<b id=\"b\">bold</b>tail", "p,1-p,2"), ("make(p, 0, p, 0)", "(function () { var f = document.createDocumentFragment(); f.append('1', '2'); return f; })()", "12abcdef<b id=\"b\">bold</b>tail", "p,0-p,2"),
    ])
    func aNodeIsInserted(range: String, node: String, expected: String, place: String) {
        #expect(RangePage.value("var r = \(range); r.insertNode(\(node)); [p.innerHTML, show(r)].join('|')") == "\(expected)|\(place)")
    }

    @Test(arguments: [
        ("make(note, 1, note, 1).insertNode(far)", "HierarchyRequestError"), ("make(t, 1, t, 1).insertNode(t)", "HierarchyRequestError"), ("make(t, 1, t, 1).insertNode(p)", "HierarchyRequestError"), ("make(t, 1, t, 1).insertNode(document)", "HierarchyRequestError"),
        ("var loose = new Text('ab'); make(loose, 1, loose, 1).insertNode(far)", "HierarchyRequestError"), ("make(t, 1, t, 1).insertNode({})", "TypeError"), ("make(t, 1, bold, 1).surroundContents(document.createElement('u'))", "InvalidStateError"),
        ("make(t, 1, t, 2).surroundContents(document)", "InvalidNodeTypeError"), ("make(t, 1, t, 2).surroundContents(document.createDocumentFragment())", "InvalidNodeTypeError"),
    ])
    func whatIsRefusedChangesNothing(code: String, expected: String) {
        #expect(RangePage.value("[caught(function () { \(code); }), box.innerHTML].join('|')") == "\(expected)|\(Self.whole)")
    }

    @Test(arguments: [
        ("make(t, 1, t, 4)", "a<u>bcd</u>ef<b id=\"b\">bold</b>tail", "p,1-p,2"), ("make(t, 4, tail, 2)", "abcd<u>ef<b id=\"b\">bold</b>ta</u>il", "p,1-p,2"), ("make(p, 1, p, 2)", "abcdef<u><b id=\"b\">bold</b></u>tail", "p,1-p,2"), ("make(t, 2, t, 2)", "ab<u></u>cdef<b id=\"b\">bold</b>tail", "p,1-p,2"),
    ])
    func contentsAreSurrounded(range: String, expected: String, place: String) {
        #expect(RangePage.value("var r = \(range), u = document.createElement('u'); u.append('old'); r.surroundContents(u); [p.innerHTML, show(r)].join('|')") == "\(expected)|\(place)")
    }

    // MARK: - Markup

    // HTML §8.5.8
    @Test(arguments: [
        ("var f = make(p, 0, p, 0).createContextualFragment('<i>1</i>2'); [f instanceof DocumentFragment, html(f), box.contains(f)].join()", "true,<i>1</i>2,false"), ("html(make(t, 0, t, 0).createContextualFragment('<i>1'))", "<i>1</i>"), ("html(new Range().createContextualFragment('<p>1</p>'))", "<p>1</p>"),
        ("var s = document.createElement('style'); html(make(s, 0, s, 0).createContextualFragment('<i>1'))", "&lt;i&gt;1"), ("caught(function () { new Range().createContextualFragment(); })", "TypeError"),
        ("window.ran = 0; var f = make(p, 0, p, 0).createContextualFragment('<script>ran++<\\/script>'), before = ran; p.append(f); [before, ran].join()", "0,1"),
    ])
    func markupBecomesAFragment(code: String, expected: String) {
        #expect(RangePage.value(code) == expected)
    }

    @Test func aDeepTreeIsCopied() {
        #expect(RangePage.value("var root = document.createElement('u'), at = root; for (var i = 0; i < 300; i++) at = at.appendChild(document.createElement('u')); at.append('xy'); var f = make(at.firstChild, 1, root, 1).cloneContents(), n = 0; for (at = f.firstChild; at; at = at.firstChild) n++; [n, f.textContent].join()") == "301,y")
    }
}
