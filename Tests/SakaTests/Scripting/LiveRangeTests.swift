import Testing

@testable import Engine
@testable import TestSupport

// DOM §5.6: a range follows the changes of its tree.
@Suite(.serialized)
@MainActor
struct LiveRangeTests {
    // DOM §5.6 "live range pre-remove steps"
    @Test(arguments: [
        ("make(t, 2, tail, 2)", "b.remove()", "t,2-tail,2"), ("make(p, 1, p, 3)", "b.remove()", "p,1-p,2"), ("make(bold, 1, tail, 2)", "b.remove()", "p,1-tail,2"), ("make(bold, 1, bold, 3)", "p.removeChild(b)", "p,1-p,1"), ("make(t, 2, bold, 3)", "p.remove()", "box,0-box,0"),
        ("make(p, 2, p, 3)", "t.remove()", "p,1-p,2"), ("make(p, 0, p, 1)", "tail.remove()", "p,0-p,1"), ("make(box, 1, second, 3)", "note.remove()", "box,1-second,3"), ("make(t, 1, second, 2)", "box.innerHTML = '<u></u><u></u>'", "box,0-box,0"), ("make(p, 3, p, 3)", "p.textContent = 'x'", "p,0-p,0"),
        ("make(p, 1, p, 3)", "p.replaceChildren(b)", "p,0-p,0"), ("make(bold, 1, bold, 2)", "document.adoptNode(b)", "p,1-p,1"), ("make(bold, 1, bold, 2)", "b.replaceWith('x', 'y')", "p,1-p,1"), ("make(p, 2, p, 3)", "p.replaceChild(q, b)", "p,1-p,3"),
        ("make(bold, 1, bold, 2)", "far.append(b)", "p,1-p,1"), ("make(p, 1, p, 2)", "p.append(b)", "p,1-p,1"), ("make(p, 0, p, 3)", "p.prepend(tail)", "p,0-p,3"),
    ])
    func aRemovalMovesIt(range: String, change: String, expected: String) {
        #expect(RangePage.value("var r = \(range); \(change); show(r)") == expected)
    }

    // DOM §4.2.3 "insert"
    @Test(arguments: [
        ("make(p, 1, p, 2)", "p.prepend('x')", "p,2-p,3"), ("make(p, 1, p, 2)", "p.insertBefore(new Text('x'), b)", "p,1-p,3"), ("make(p, 1, p, 2)", "b.after('x')", "p,1-p,2"), ("make(p, 1, p, 3)", "p.append('x')", "p,1-p,3"), ("make(p, 0, p, 0)", "p.prepend('x', 'y')", "p,0-p,0"),
        ("make(p, 2, p, 3)", "var f = document.createDocumentFragment(); f.append('x', 'y', 'z'); p.insertBefore(f, b)", "p,5-p,6"), ("make(p, 2, p, 3)", "p.insertAdjacentHTML('afterbegin', '<u></u><u></u>')", "p,4-p,5"), ("make(p, 3, p, 3)", "p.insertBefore(tail, t)", "p,3-p,3"),
        ("make(p, 1, p, 2)", "caught(function () { b.append(p); })", "p,1-p,2"), ("make(p, 1, p, 2)", "caught(function () { p.insertBefore(far, second); })", "p,1-p,2"),
    ])
    func anInsertionMovesIt(range: String, change: String, expected: String) {
        #expect(RangePage.value("var r = \(range); \(change); show(r)") == expected)
    }

    // DOM §4.10 "replace data"
    @Test(arguments: [
        ("make(t, 2, t, 5)", "t.insertData(1, 'xy')", "t,4-t,7"), ("make(t, 2, t, 5)", "t.insertData(2, 'xy')", "t,2-t,7"), ("make(t, 2, t, 5)", "t.deleteData(1, 2)", "t,1-t,3"), ("make(t, 2, t, 5)", "t.replaceData(1, 3, 'xyz1')", "t,1-t,6"), ("make(t, 2, t, 5)", "t.data = 'other text'", "t,0-t,0"),
        ("make(t, 2, t, 5)", "t.nodeValue = ''", "t,0-t,0"), ("make(t, 2, t, 5)", "t.textContent = 'x'", "t,0-t,0"), ("make(t, 2, t, 6)", "t.appendData('gh')", "t,2-t,6"), ("make(t, 2, t, 5)", "t.deleteData(3, 99)", "t,2-t,3"), ("make(note, 1, note, 3)", "note.data = 'x'", "note,0-note,0"),
        ("make(t, 2, t, 5)", "caught(function () { t.deleteData(9, 1); })", "t,2-t,5"),
    ])
    func aChangedTextMovesIt(range: String, change: String, expected: String) {
        #expect(RangePage.value("var r = \(range); \(change); show(r)") == expected)
    }

    // DOM §4.11 "split"
    @Test(arguments: [
        ("make(t, 2, t, 5)", "t,2-new,2"), ("make(t, 4, t, 5)", "new,1-new,2"), ("make(t, 1, t, 3)", "t,1-t,3"), ("make(p, 0, p, 1)", "p,0-p,2"), ("make(p, 1, p, 3)", "p,2-p,4"), ("make(t, 5, bold, 2)", "new,2-bold,2"),
    ])
    func aSplitTextMovesIt(range: String, expected: String) {
        #expect(RangePage.value("var r = \(range), n = t.splitText(3); show(r).replace(/#text/g, 'new')") == expected)
        #expect(RangePage.value("var loose = new Text('abcdef'), r = make(loose, 2, loose, 5); loose.splitText(3); [r.startContainer === loose, r.startOffset, r.endContainer === loose, r.endOffset].join()") == "true,2,true,3")
    }

    @Test func aLooseTreeMovesItToo() {
        #expect(RangePage.value("var u = document.createElement('u'); u.innerHTML = '<s>1</s><s>2</s>'; var r = make(u, 1, u.lastChild, 1); u.firstChild.remove(); [r.startContainer === u, r.startOffset, r.endContainer === u.lastChild, r.endOffset].join()") == "true,0,true,1")
    }

    @Test func manyRangesAndNodesStayFast() {
        #expect(RangePage.value("""
            var ranges = []; for (var i = 0; i < 50; i++) ranges.push(make(q, 0, q, 1));
            for (var i = 0; i < 2000; i++) box.append(document.createElement('u'));
            var last = make(box, 1000, box, 2000), began = Date.now(); box.innerHTML = ''; [show(last), show(ranges[0]), Date.now() - began < 3000].join()
        """) == "box,0-box,0,box,0-box,0,true")
    }

    @Test func itStillWorksWhileChangesAreObserved() {
        #expect(RangePage.value("new MutationObserver(function () {}).observe(document, { childList: true, subtree: true, characterData: true }); var r = make(t, 2, p, 3); t.deleteData(0, 1); b.remove(); p.prepend('x'); show(r)") == "t,1-p,3")
    }
}
