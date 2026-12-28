import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AttributeMapTests {
    private static let html: String = "<p id=p title='a \"b\" &amp; <c>' data-z=1 class=k data-a=2 id=second>x &lt; y</p>"

    @Test(arguments: [
        ("[p.attributes.length, Array.from(p.attributes, function (a) { return a.name; }).join(' ')]", "5,id title data-z class data-a"),
        ("[p.attributes[0].value, p.attributes.item(3).value, p.attributes[9], p.attributes.item(9)]", "p,k,,"), ("[p.attributes.title === p.attributes[1], p.attributes.getNamedItem('CLASS').value, p.attributes.getNamedItem('x')]", "true,k,"),
        ("p.setAttribute('new', 1); p.setAttribute('id', 'q'); p.removeAttribute('title'); p.getAttributeNames()", "id,data-z,class,data-a,new"), ("var a = p.attributes; p.setAttribute('n', 1); [a === p.attributes, a.length]", "true,6"),
        ("var a = p.getAttributeNode('class'); a.value = 'm'; [p.className, a.name, a.localName, a.nodeType, a.nodeName, a.nodeValue, a.ownerElement === p, a.specified, a instanceof Node]", "m,class,class,2,class,m,true,true,true"),
        ("var a = p.getAttributeNode('class'); p.removeAttribute('class'); [a.value, a.ownerElement, p.getAttributeNode('class')]", "k,,"),
        ("var a = document.createAttribute('Lang'); a.value = 'en'; var old = p.setAttributeNode(a); [old, p.getAttribute('lang'), a.ownerElement === p, p.attributes.lang === a]", ",en,true,true"),
        ("var a = p.attributes.removeNamedItem('class'); [a.value, p.hasAttribute('class')]", "k,false"), ("try { p.attributes.removeNamedItem('none'); } catch (e) { [e.name] }", "NotFoundError"),
        ("var a = p.getAttributeNode('class'), q = document.createElement('q'); try { q.setAttributeNode(a); } catch (e) { [e.name] }", "InUseAttributeError"),
        ("[p.toggleAttribute('hidden'), p.hasAttribute('hidden'), p.toggleAttribute('hidden'), p.toggleAttribute('x', false), p.toggleAttribute('class', true), p.hasAttributes(), document.createElement('p').hasAttributes()]", "true,true,false,false,true,true,false"),
        ("p.setAttribute('x', null); [p.getAttribute('x')]", "null"), ("[document.documentElement.attributes.length, String(p.attributes)]", "0,[object NamedNodeMap]"),
    ])
    func attributesKeepTheirOrder(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        ("[p.outerHTML]", #"<p id="p" title="a &quot;b&quot; &amp; &lt;c&gt;" data-z="1" class="k" data-a="2">x &lt; y</p>"#),
        ("p.innerHTML = '<br><img src=a><b>1 &amp; 2</b>'; [p.innerHTML]", #"<br><img src="a"><b>1 &amp; 2</b>"#), ("p.innerHTML = p.outerHTML; [p.firstChild.title]", #"a "b" & <c>"#),
        ("var s = document.createElement('script'); s.type = 'text/template'; s.textContent = 'a < b && c'; p.replaceChildren(s); [p.innerHTML.slice(p.innerHTML.indexOf('>') + 1)]", "a < b && c</script>"),
    ])
    func markupCanBeReadBack(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "setUp", code: "var p = document.getElementById('p'); function check(code) { return (0, eval)(code).join(); }")
        return withExtendedLifetime(page, { js.evaluate("check(`\(code)`)") })
    }
}
