import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TokenListTests {
    // DOM §7.1
    @Test(arguments: [
        ("Array.from(l)", "a,b"), ("[l[0], l[1], String(l[2]), l.item(1), l.item(9) === null, l.length]", "a,b,undefined,b,true,2"), ("var s = []; for (var t of l) s.push(t); s", "a,b"), ("[...l.entries()].join('|')", "0,a|1,b"),
        ("var s = []; l.forEach(function (t, i, all) { s.push(t + i + (all === l)); }); s", "a0true,b1true"), ("[Array.from(l.keys()), Array.from(l.values())]", "0,1,a,b"), ("[l.value, String(l)]", " a  b a , a  b a "),
        ("l.value = 'x y'; [e.className, l[0]]", "x y,x"), ("e.classList = 'z'; [e.className, l.length]", "z,1"), ("e.classList === e.classList", "true"), ("e.className = 'q'; l[0]", "q"),
        ("[0 in l, 5 in l, Object.keys(l)]", "true,false,0,1"), ("l[0] = 'z'; l[0]", "a"), ("[l instanceof DOMTokenList, Object.prototype.toString.call(l)]", "true,[object DOMTokenList]"),
        ("l.add('c', 'd'); l.remove('a'); e.className", "b c d"), ("[l.toggle('a'), l.toggle('n'), l.toggle('n', true), e.className]", "false,true,true,b n"), ("[l.replace('a', 'c'), l.replace('none', 'd'), e.className]", "true,false,c b"),
        ("nameOf(function () { l.supports('a'); })", "TypeError"), ("nameOf(function () { new DOMTokenList(); })", "TypeError"), ("nameOf(function () { l.add(''); })", "SyntaxError"), ("nameOf(function () { l.add('a b'); })", "InvalidCharacterError"),
        ("nameOf(function () { DOMTokenList.prototype.add.call({}, 'a'); })", "TypeError"), ("var n = document.createElement('i'); n.classList.remove('x'); n.hasAttribute('class')", "false"),
    ])
    func aClassListIsAList(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"e\" class=\" a  b a \"></p>", rules: "")
        withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            #expect(js.evaluate("\(IframePage.errorName) var e = document.getElementById('e'), l = e.classList; String((0, eval)(__code))") == expected)
        })
    }
}
