import Testing

@testable import Engine
@testable import TestSupport

// DOM §5
@Suite(.serialized)
@MainActor
struct RangeTests {
    // MARK: - Making

    @Test(arguments: [
        ("var r = document.createRange(); [r instanceof Range, r instanceof AbstractRange, r.startContainer === document, r.startOffset, r.endContainer === document, r.endOffset, r.collapsed, r.commonAncestorContainer === document, String(r) === ''].join()", "true,true,true,0,true,0,true,true,true"),
        ("var r = new Range(); [r.startContainer === document, Object.prototype.toString.call(r)].join()", "true,[object Range]"), ("caught(function () { new AbstractRange(); })", "TypeError"), ("caught(function () { Range.prototype.setStart.call({}, p, 0); })", "TypeError"),
        ("var o = document.implementation.createHTMLDocument('x'), r = o.createRange(); [r.startContainer === o, r.endOffset].join()", "true,0"),
        ("var r = make(t, 1, t, 3), c = r.cloneRange(); c.setEnd(t, 5); [show(r), show(c), c instanceof Range, r.detach()].join()", "t,1-t,3,t,1-t,5,true,"),
        ("[Range.START_TO_START, Range.START_TO_END, Range.END_TO_END, new Range().END_TO_START].join()", "0,1,2,3"),
        ("var s = new StaticRange({ startContainer: t, startOffset: 9, endContainer: b, endOffset: 1 }); t.data = ''; [show(s), s.collapsed, s instanceof AbstractRange, s instanceof Range].join()", "t,9-b,1,false,true,false"),
        ("[caught(function () { new StaticRange(); }), caught(function () { new StaticRange({ startContainer: t, startOffset: 0, endContainer: t }); }), caught(function () { new StaticRange({ startContainer: document.doctype || document.implementation.createDocumentType('a', '', ''), startOffset: 0, endContainer: t, endOffset: 0 }); })].join()", "TypeError,TypeError,InvalidNodeTypeError"),
    ])
    func aRangeIsMade(code: String, expected: String) {
        #expect(RangePage.value(code) == expected)
    }

    // MARK: - Boundary points

    // DOM §5.6 "set the start or end"
    @Test(arguments: [
        ("show(make(t, 1, bold, 2))", "t,1-bold,2"), ("var r = make(t, 1, t, 4); r.setStart(bold, 1); show(r)", "bold,1-bold,1"), ("var r = make(bold, 1, tail, 2); r.setEnd(t, 3); show(r)", "t,3-t,3"), ("var r = make(t, 2, t, 4); r.setStart(t, 4); show(r) + r.collapsed", "t,4-t,4true"),
        ("var r = make(t, 1, t, 4), d = document.createElement('u'); d.append('xy'); r.setEnd(d, 1); show(r)", "U,1-U,1"), ("var r = make(p, 1, p, 2); show(r)", "p,1-p,2"), ("var r = make(p, 1, bold, 2); show(r)", "p,1-bold,2"), ("var r = make(p, 2, bold, 2); show(r)", "bold,2-bold,2"),
        ("var r = new Range(); r.setStartBefore(b); r.setEndAfter(b); show(r)", "p,1-p,2"), ("var r = new Range(); r.setStartAfter(t); r.setEndBefore(tail); show(r)", "p,1-p,2"), ("var r = new Range(); r.selectNode(b); show(r)", "p,1-p,2"),
        ("var r = new Range(); r.selectNodeContents(p); show(r)", "p,0-p,3"), ("var r = new Range(); r.selectNodeContents(t); show(r)", "t,0-t,6"), ("var r = new Range(); r.selectNodeContents(document); [r.startContainer === document, r.endOffset].join()", "true,1"),
        ("var r = make(t, 1, tail, 2); r.collapse(); show(r)", "tail,2-tail,2"), ("var r = make(t, 1, tail, 2); r.collapse(true); show(r)", "t,1-t,1"), ("var r = new Range(); r.selectNode(document.documentElement); [r.startContainer === document, r.startOffset, r.endOffset].join()", "true,0,1"),
        ("make(t, 1, tail, 2).commonAncestorContainer.id", "p"), ("make(t, 1, second, 2).commonAncestorContainer.id", "box"), ("make(p, 0, bold, 2).commonAncestorContainer.id", "p"), ("name(make(t, 1, t, 2).commonAncestorContainer)", "t"),
        ("var r = make(t, '1', t, 4294967298); show(r)", "t,1-t,2"),
    ])
    func boundariesAreSet(code: String, expected: String) {
        #expect(RangePage.value(code) == expected)
    }

    @Test(arguments: [
        ("r.setStart(t, 7)", "IndexSizeError"), ("r.setEnd(p, 4)", "IndexSizeError"), ("r.setStart(t, -1)", "IndexSizeError"), ("r.setStart(type, 0)", "InvalidNodeTypeError"), ("r.selectNodeContents(type)", "InvalidNodeTypeError"), ("r.setStart(null, 0)", "TypeError"),
        ("r.setStart(t)", "TypeError"), ("r.setStart({}, 0)", "TypeError"), ("r.selectNode(document)", "InvalidNodeTypeError"), ("r.selectNode(document.createElement('u'))", "InvalidNodeTypeError"), ("r.setEndAfter(new Text('x'))", "InvalidNodeTypeError"), ("r.selectNode()", "TypeError"),
    ])
    func aWrongBoundaryChangesNothing(code: String, expected: String) {
        #expect(RangePage.value("var r = make(t, 1, t, 4), type = document.implementation.createDocumentType('a', '', ''); caught(function () { \(code); }) + ',' + show(r)") == "\(expected),t,1-t,4")
    }

    // MARK: - Comparing

    @Test(arguments: [
        ("[0, 1, 2, 3].map(function (how) { return make(t, 1, t, 4).compareBoundaryPoints(how, make(t, 2, t, 4)); }).join()", "-1,1,0,-1"), ("make(t, 1, t, 2).compareBoundaryPoints(3, make(bold, 0, bold, 1))", "-1"), ("make(p, 1, p, 2).compareBoundaryPoints(0, make(bold, 0, bold, 1))", "-1"),
        ("make(p, 2, p, 2).compareBoundaryPoints(0, make(bold, 0, bold, 4))", "1"), ("make(t, 0, t, 0).compareBoundaryPoints(65536, make(t, 0, t, 0))", "0"), ("caught(function () { make(t, 0, t, 0).compareBoundaryPoints(4, make(t, 0, t, 0)); })", "NotSupportedError"),
        ("var loose = new Text('x'); caught(function () { make(t, 0, t, 0).compareBoundaryPoints(0, make(loose, 0, loose, 0)); })", "WrongDocumentError"),
        ("var r = make(t, 2, bold, 2); [r.comparePoint(t, 1), r.comparePoint(t, 2), r.comparePoint(p, 1), r.comparePoint(bold, 2), r.comparePoint(bold, 3), r.comparePoint(q, 0)].join()", "-1,0,0,0,1,1"),
        ("var r = make(t, 2, bold, 2); [r.isPointInRange(t, 1), r.isPointInRange(t, 2), r.isPointInRange(p, 1), r.isPointInRange(p, 2), r.isPointInRange(new Text('x'), 0)].join()", "false,true,true,false,false"),
        ("var r = make(t, 2, bold, 2); [t, b, bold, tail, p, q, document, document.documentElement, new Text('x')].map(function (n) { return r.intersectsNode(n); }).join()", "true,true,true,false,true,false,true,true,false"),
        ("var r = make(t, 1, t, 2); [caught(function () { r.comparePoint(new Text('x'), 0); }), caught(function () { r.comparePoint(t, 9); }), caught(function () { r.isPointInRange(t, 9); })].join()", "WrongDocumentError,IndexSizeError,IndexSizeError"),
    ])
    func positionsAreCompared(code: String, expected: String) {
        #expect(RangePage.value(code) == expected)
    }

    // MARK: - Text

    @Test(arguments: [
        ("make(t, 1, t, 4)", "bcd"), ("make(t, 4, tail, 2)", "efboldta"), ("make(p, 1, p, 2)", "bold"), ("make(t, 6, second, 3)", "boldtailsec"), ("make(note, 1, note, 3)", ""), ("make(box, 0, box, 3)", "abcdefboldtailsecond"), ("make(p, 3, q, 0)", ""), ("make(t, 3, t, 3)", ""),
        ("var r = new Range(); r.selectNodeContents(document.body); r", "abcdefboldtailsecondfar"),
    ])
    func theTextIsJoined(code: String, expected: String) {
        #expect(RangePage.value("String((0, eval)(`\(code)`))") == expected)
    }

    @Test func itWorksInAShadowTree() {
        #expect(RangePage.value("var s = q.attachShadow({ mode: 'open' }); s.innerHTML = '<u>one</u><u>two</u>'; var r = make(s, 0, s.lastChild.firstChild, 2); [String(r), r.commonAncestorContainer === s, r.intersectsNode(q)].join()") == "onetw,true,false")
    }
}
