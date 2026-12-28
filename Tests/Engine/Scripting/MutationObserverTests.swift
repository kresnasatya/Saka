import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MutationObserverTests {
    private static let setUp: String = """
        var box = document.getElementById('box'), a = document.getElementById('a'), b = document.getElementById('b'), text = a.firstChild, log = [], calls = 0;
        function name(node) { return node === null ? '-' : node === document ? 'document' : node.id || (node.nodeType === 3 ? '"' + node.data + '"' : node.nodeType === 11 ? '#fragment' : node.tagName.toLowerCase()); }
        function show(r) {
          if (r.type === 'childList') return name(r.target) + ' +' + Array.from(r.addedNodes, name).join('+') + ' -' + Array.from(r.removedNodes, name).join('-') + ' ' + name(r.previousSibling) + '|' + name(r.nextSibling);
          return r.type + ' ' + name(r.target) + ' ' + r.attributeName + ' ' + r.oldValue;
        }
        var o = new MutationObserver(function (records) { calls++; records.forEach(function (r) { log.push(show(r)); }); });
        function make(id) { var e = document.createElement('i'); e.id = id; return e; }
        function records(node, options, work) { o.observe(node, options); work(); var found = o.takeRecords().map(show); o.disconnect(); return found.join(', '); }
        function nameOf(call) { try { call(); return 'none'; } catch (error) { return error.name; } }
    """

    // MARK: - Children

    @Test(arguments: [
        ("box.appendChild(make('n'))", "box +n - b|-"), ("box.insertBefore(make('n'), b)", "box +n - a|b"), ("box.removeChild(a)", "box + -a -|b"), ("b.remove()", "box + -b a|-"), ("box.appendChild(a)", "box + -a -|b, box +a - b|-"),
        ("box.replaceChild(make('n'), a)", "box +n -a -|b"), ("a.replaceWith(make('n'), 'x')", "box +n+\"x\" -a -|b"), ("a.replaceWith()", "box + -a -|b"), ("box.append(make('n'), 'x')", "box +n+\"x\" - b|-"), ("box.prepend(b)", "box + -b a|-, box +b - -|a"),
        ("a.before(make('n'))", "box +n - -|a"), ("a.after(make('n'))", "box +n - a|b"), ("box.textContent = 'x'", "box +\"x\" -a-b -|-"), ("box.textContent = ''", "box + -a-b -|-"), ("box.innerHTML = '<i id=n></i>y'", "box +n+\"y\" -a-b -|-"),
        ("box.replaceChildren(b)", "box +b -a-b -|-"), ("box.replaceChildren(b, 'x')", "box + -b a|-, box +b+\"x\" -a -|-"), ("box.replaceChildren()", "box + -a-b -|-"), ("a.insertAdjacentHTML('afterend', '<i id=n></i>')", "box +n - a|b"), ("var f = document.createDocumentFragment(); f.append(make('n'), make('m')); box.appendChild(f)", "box +n+m - b|-"),
        ("box.appendChild(document.createDocumentFragment())", ""), ("a.innerHTML = ''", ""), ("nameOf(function () { box.insertBefore(make('n'), text); })", ""), ("nameOf(function () { a.appendChild(box); })", ""), ("nameOf(function () { box.removeChild(text); })", ""),
    ])
    func changesOfTheChildrenAreRecorded(code: String, expected: String) {
        withPage({ js in #expect(js.evaluate("records(box, { childList: true }, function () { \(code); })") == expected) })
    }

    @Test(arguments: [
        ("records(document, { childList: true, subtree: true }, function () { a.textContent = 'x'; })", "a +\"x\" -\"one\" -|-"), ("records(document, { childList: true }, function () { a.textContent = 'x'; })", ""),
        ("records(a, { childList: true }, function () { box.appendChild(make('n')); })", ""), ("records(document, { childList: true, subtree: true }, function () { document.title = 't'; })", "head +title - -|-, title +\"t\" - -|-"),
        ("var f = document.createDocumentFragment(); f.append(make('n'), make('m')); records(f, { childList: true }, function () { box.appendChild(f); })", "#fragment + -n-m -|-"),
        ("records(document.createElement('p'), { childList: true, attributes: true, subtree: true }, function () { a.id = 'q'; })", ""),
    ])
    func theObservedPartDecides(code: String, expected: String) {
        withPage({ js in
            js.run(script: "test", code: "")
            js.engine.setGlobal("__code", .string(code))
            #expect(js.evaluate("(0, eval)(__code)") == expected)
        })
    }

    // MARK: - Attributes and text

    @Test(arguments: [
        ("{ attributes: true }", "a.setAttribute('x', '1'); a.id = 'a'; a.removeAttribute('x'); a.removeAttribute('none')", "attributes a x null, attributes a id null, attributes a x null"),
        ("{ attributeOldValue: true }", "a.className = 'c'; a.classList.add('d'); a.className = 'c d'", "attributes a class null, attributes a class c, attributes a class c d"),
        ("{ attributeFilter: ['class', 'data-n'] }", "a.title = 't'; a.dataset.n = 1; a.className = 'c'", "attributes a data-n null, attributes a class null"),
        ("{ attributeOldValue: true }", "a.style.color = 'red'; a.style.color = 'red'; a.style.cssText = 'top: 0'; a.style.removeProperty('top')", "attributes a style null, attributes a style color: red;, attributes a style top: 0"),
        ("{ attributes: true }", "box.title = 'x'", ""), ("{ childList: true }", "a.title = 'x'", ""),
        ("{ characterDataOldValue: true, subtree: true }", "text.data = 'two'; text.data = 'two'", "characterData \"two\" null one, characterData \"two\" null two"), ("{ characterData: true }", "text.data = 'two'", ""),
    ])
    func changesOfOneElementAreRecorded(options: String, code: String, expected: String) {
        withPage({ js in #expect(js.evaluate("records(a, \(options), function () { \(code); })") == expected) })
    }

    @Test func theValueOfAFieldIsNotAnAttributeChange() {
        withPage({ js in
            #expect(js.evaluate("var i = document.createElement('input'); records(i, { attributeOldValue: true }, function () { i.value = 'x'; i.checked = true; i.setAttribute('value', 'y'); })") == "attributes input value x")
        })
    }

    // MARK: - Calling

    @Test func theCallbackRunsOnceAfterTheScript() {
        withPage({ js in
            js.run(script: "test", code: "o.observe(box, { childList: true, attributes: true }); a.remove(); box.title = 't'; var during = calls;")
            #expect(js.evaluate("[during, calls, log.join(', ')].join('|')") == "0|1|box + -a -|b, attributes box title null")
        })
    }

    @Test func theCallbackGetsTheRecordsAndTheObserver() {
        withPage({ js in
            js.run(script: "test", code: "var got, p = new MutationObserver(function (list, observer) { got = [this === p, observer === p, Array.isArray(list), list[0] instanceof MutationRecord, list[0].addedNodes instanceof NodeList, list[0].addedNodes === list[0].addedNodes, list[0].attributeNamespace].map(String).join(); }); p.observe(box, { childList: true }); box.append('x');")
            #expect(js.evaluate("got") == "true,true,true,true,true,true,null")
        })
    }

    @Test func observersRunInTheOrderTheyWereMadeAndAnErrorStopsNoOther() {
        withPage({ js in
            js.run(script: "test", code: """
                var order = [];
                var first = new MutationObserver(function () { order.push(1); throw new Error('x'); }), second = new MutationObserver(function () { order.push(2); });
                second.observe(a, { attributes: true }); first.observe(a, { attributes: true }); a.title = 't'; Promise.resolve().then(function () { order.push('later'); });
            """)
            #expect(js.evaluate("order.join()") == "1,2,later")
        })
    }

    @Test func aChangeInTheCallbackIsReportedInTheNextCall() {
        withPage({ js in
            js.run(script: "test", code: "var rounds = 0, p = new MutationObserver(function (list) { rounds += list.length; if (rounds < 3) a.title = String(rounds); }); p.observe(a, { attributes: true }); a.title = 'start';")
            #expect(js.evaluate("rounds") == 3)
        })
    }

    @Test(arguments: [
        ("o.observe(box, { childList: true }); a.remove(); o.disconnect(); b.remove()", "0|"), ("o.observe(box, { childList: true }); a.remove(); o.takeRecords(); b.remove()", "1|box + -b -|-"),
        ("o.observe(a, { attributes: true }); o.observe(a, { attributeFilter: ['title'] }); a.lang = 'x'; a.title = 't'", "1|attributes a title null"),
        ("o.observe(box, { attributes: true, subtree: true }); o.observe(a, { attributeOldValue: true }); a.title = 't'", "1|attributes a title null"), ("o.disconnect(); o.observe(a, { attributes: true }); a.title = 't'", "1|attributes a title null"),
    ])
    func observingCanBeChangedAndStopped(code: String, expected: String) {
        withPage({ js in
            js.run(script: "test", code: code)
            #expect(js.evaluate("calls + '|' + log.join(', ')") == expected)
        })
    }

    // DOM §4.3 "transient registered observer"
    @Test func aRemovedPartIsWatchedUntilTheCallback() {
        withPage({ js in
            js.run(script: "test", code: "o.observe(box, { attributes: true, subtree: true }); a.remove(); a.title = 'seen'; setTimeout(function () {}, 0);")
            js.run(script: "test", code: "a.title = 'not seen';")
            #expect(js.evaluate("log.join()") == "attributes a title null")
        })
    }

    @Test func anInlineScriptIsRecordedAfterItsInsertion() {
        withPage({ js in
            #expect(js.evaluate("var s = document.createElement('script'); s.id = 's'; s.textContent = 'a.title = 1'; records(document, { childList: true, attributes: true, subtree: true }, function () { box.appendChild(s); })") == "box +s - b|-, attributes a title null")
        })
    }

    @Test func thePageWorksAsBeforeWhenNothingIsObservedAnyMore() {
        withPage({ js in
            #expect(js.evaluate("o.observe(box, { childList: true }); o.disconnect(); a.title = 't'; a.style.color = 'red'; text.data = 'x'; b.remove(); box.append(make('n')); document.title = 'new'; [box.innerHTML, document.title, o.takeRecords().length].join('|')")
                == #"<p id="a" title="t" style="color: red;">x</p><i id="n"></i>|new|0"#)
        })
    }

    // MARK: - Refusing

    @Test(arguments: [
        "MutationObserver(function () {})", "new MutationObserver()", "new MutationObserver({})", "o.observe(box)", "o.observe(box, {})", "o.observe(box, { subtree: true })", "o.observe({}, { childList: true })", "o.observe(null, { childList: true })", "o.observe({ nodeType: 9, defaultView: {} }, { childList: true })",
        "o.observe(box, { attributeOldValue: true, attributes: false })", "o.observe(box, { attributeFilter: [], attributes: false })", "o.observe(box, { characterDataOldValue: true, characterData: false })", "o.observe(box, 5)",
        "MutationObserver.prototype.observe.call({}, box, { childList: true })", "new MutationRecord()", "MutationRecord.prototype.type",
    ])
    func wrongUseIsATypeError(code: String) {
        withPage({ js in #expect(js.evaluate("nameOf(function () { \(code); })") == "TypeError") })
    }

    // MARK: - Other pages

    @Test func aNodeOfAnotherPageCanBeObserved() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: "var d = w.document, seen = [], o = new MutationObserver(function (list) { list.forEach(function (r) { seen.push(r.type + (r instanceof MutationRecord) + (r.target === d.body)); }); }); o.observe(d, { subtree: true, childList: true, attributes: true });")
            page.inner.run(script: "test", code: "document.body.title = 't'; document.body.append('x');")
            #expect(page.outer.evaluate("seen.join()") == "attributestruetrue,childListtruetrue")
        }
    }

    @Test func movingToAnotherPageIsRecordedAndTheObserverGoesAlong() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: """
                var box = document.getElementById('box'), e = document.createElement('b'), seen = []; box.appendChild(e);
                var o = new MutationObserver(function (list) { list.forEach(function (r) { seen.push(r.type + (r.removedNodes[0] === e) + (r.target === e)); }); });
                o.observe(box, { childList: true }); o.observe(e, { attributes: true }); w.document.body.appendChild(e); e.title = 't';
            """)
            #expect(page.outer.evaluate("seen.join()") == "childListtruefalse,attributesfalsetrue")
        }
    }

    // MARK: - Helpers

    private func withPage(_ check: (JSRuntime) -> Void) {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><head></head><body><div id=\"box\"><p id=\"a\">one</p><p id=\"b\">two</p></div></body></html>", rules: "")
        page.frame.setURL(WebURL("https://site.example/page"))
        withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setJSRuntime(js)
            js.run(script: "setUp", code: Self.setUp)
            check(js)
        })
    }
}
