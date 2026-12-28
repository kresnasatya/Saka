import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TrustedTypesTests {
    private static let policy: String = "var p = trustedTypes.createPolicy('p', { createHTML: function (s) { return s + '!'; }, createScript: function (s) { return s; }, createScriptURL: function (s, more) { return s + more; } });"

    // MARK: - Policies

    @Test(arguments: [
        ("[p.name, p instanceof TrustedTypePolicy, trustedTypes instanceof TrustedTypePolicyFactory, trustedTypes === trustedTypes].join()", "p,true,true,true"),
        ("var h = p.createHTML('a'); [String(h), h.toJSON(), JSON.stringify({ h: h }), h instanceof TrustedHTML, Object.prototype.toString.call(h)].join()", #"a!,a!,{"h":"a!"},true,[object TrustedHTML]"#),
        ("var u = p.createScriptURL('a', 'b'); [String(u), u instanceof TrustedScriptURL].join()", "ab,true"),
        ("String(p.createScript(5)) + (p.createScript(5) instanceof TrustedScript)", "5true"),
        ("[null, undefined].map(function (value) { return '<' + trustedTypes.createPolicy('q', { createHTML: function () { return value; } }).createHTML('a') + '>'; }).join()", "<>,<>"),
        ("var seen; trustedTypes.createPolicy('q', { createHTML: function () { 'use strict'; seen = this; } }).createHTML('a'); String(seen)", "undefined"),
        ("var options = { createHTML: function () { return 'old'; } }, q = trustedTypes.createPolicy('q', options); options.createHTML = function () { return 'new'; }; String(q.createHTML(''))", "old"),
    ])
    func aPolicyMakesTrustedValues(code: String, expected: String) {
        #expect(Self.value(of: Self.policy + code) == expected)
    }

    @Test(arguments: [
        ("trustedTypes.createPolicy()", "TypeError"), ("trustedTypes.createPolicy('q', 5)", "TypeError"), ("trustedTypes.createPolicy('q', { createHTML: 5 })", "TypeError"),
        ("trustedTypes.createPolicy('q').createHTML('a')", "TypeError"), ("trustedTypes.createPolicy('q', {}).createScript('a')", "TypeError"), ("p.createHTML()", "TypeError"),
        ("p.createHTML.call({}, 'a')", "TypeError"), ("new TrustedHTML()", "TypeError"), ("new TrustedTypePolicy()", "TypeError"), ("new TrustedTypePolicyFactory()", "TypeError"),
        ("String(Object.create(TrustedHTML.prototype))", "TypeError"), ("TrustedHTML.prototype.toString.call(p.createScript('a'))", "TypeError"),
        ("trustedTypes.createPolicy('q', { createHTML: function () { throw new RangeError(); } }).createHTML('a')", "RangeError"),
        ("trustedTypes.createPolicy('default'); trustedTypes.createPolicy('default')", "TypeError"),
        ("structuredClone(p.createHTML('a'))", "DataCloneError"), ("structuredClone(p)", "DataCloneError"),
    ])
    func whatIsRefused(code: String, expected: String) {
        #expect(Self.value(of: Self.policy + "var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    // MARK: - The factory

    @Test(arguments: [
        ("[trustedTypes.isHTML(p.createHTML('')), trustedTypes.isScript(p.createScript('')), trustedTypes.isScriptURL(p.createScriptURL('', ''))].join()", "true,true,true"),
        ("[Object.create(TrustedHTML.prototype), p.createScript(''), 'a', null, undefined].map(function (value) { return trustedTypes.isHTML(value); }).join()", "false,false,false,false,false"),
        ("[trustedTypes.isHTML(trustedTypes.emptyHTML), trustedTypes.isScript(trustedTypes.emptyScript), trustedTypes.emptyHTML === trustedTypes.emptyHTML, '<' + trustedTypes.emptyHTML + '>'].join()", "true,true,true,<>"),
        ("var before = trustedTypes.defaultPolicy, d = trustedTypes.createPolicy('default'); [before === null, trustedTypes.defaultPolicy === d].join()", "true,true"),
        ("[['IFRAME', 'srcDoc'], ['script', 'src'], ['div', 'onclick'], ['div', 'src'], ['script', 'src', '', 'x'], ['script', 'href', 'http://www.w3.org/2000/svg'], ['script', 'href', 'http://www.w3.org/2000/svg', 'http://www.w3.org/1999/xlink'], ['script', 'src', 'http://www.w3.org/2000/svg']].map(function (a) { return String(trustedTypes.getAttributeType.apply(trustedTypes, a)); }).join()",
            "TrustedHTML,TrustedScriptURL,TrustedScript,null,null,TrustedScriptURL,TrustedScriptURL,null"),
        ("[['div', 'innerHTML'], ['x', 'outerHTML'], ['iframe', 'srcdoc'], ['SCRIPT', 'src'], ['script', 'text'], ['script', 'textContent'], ['script', 'innerText'], ['div', 'textContent'], ['script', 'SRC'], ['script', 'text', 'http://www.w3.org/2000/svg']].map(function (a) { return String(trustedTypes.getPropertyType.apply(trustedTypes, a)); }).join()",
            "TrustedHTML,TrustedHTML,TrustedHTML,TrustedScriptURL,TrustedScript,TrustedScript,TrustedScript,null,null,null"),
    ])
    func theFactoryKnowsItsValues(code: String, expected: String) {
        #expect(Self.value(of: Self.policy + code) == expected)
    }

    // MARK: - Using the values

    @Test(arguments: [
        ("String(eval(p.createScript('1 + 1')))", "2"), ("String((0, eval)(p.createScript('1 + 1')))", "2"), ("String(eval('1 + 1'))", "2"), ("String(eval(5)) + eval()", "5undefined"),
        ("typeof eval({ toString: function () { return '1'; } })", "object"), ("typeof eval(p.createHTML('1'))", "object"),
        ("String(new Function(p.createScript('return 7'))())", "7"), ("eval.name", "eval"),
        ("var e = document.createElement('div'); e.innerHTML = p.createHTML('<b>x</b>'); e.innerHTML", "<b>x</b>!"),
        ("var s = document.createElement('script'); s.src = p.createScriptURL('/a', '.js'); s.getAttribute('src')", "/a.js"),
    ])
    func theyWorkWhereTextWorks(code: String, expected: String) {
        #expect(Self.value(of: Self.policy + code) == expected)
    }

    @Test(arguments: [
        ("var e = document.createElement('div'); e.innerHTML = p.createHTML('x'); e.innerHTML", "x!"), ("JSON.stringify([p.createHTML('a'), p.createScript('b'), p.createScriptURL('c', 'd')])", #"["a!","b","cd"]"#),
        ("String(eval(p.createScript('1 + 1')))", "2"), ("[trustedTypes.isHTML(p.createHTML('')), trustedTypes.isScript(trustedTypes.emptyScript), trustedTypes.isScriptURL(p.createScriptURL('', ''))].join()", "true,true,true"),
        ("'<' + trustedTypes.emptyHTML + trustedTypes.emptyScript + '>'", "<>"), ("[p instanceof TrustedTypePolicy, p.createHTML('') instanceof TrustedHTML].join()", "true,true"),
    ])
    func theyWorkTheSameWhileThePageIsLogged(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<body></body>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame, missingAPIs: MissingAPILog(output: { _ in }), calls: APICallLog(output: { _ in }))
        #expect(js.evaluate(Self.policy + code) == expected)
    }

    @Test func aPageThatReplacesTheClassesDoesNotBreakThem() {
        #expect(Self.value(of: "TrustedHTML = TrustedScript = TrustedTypePolicy = undefined;" + Self.policy + "[p.createHTML('a'), eval(p.createScript('1 + 1')), trustedTypes.isHTML(p.createHTML(''))].join()") == "a!,2,true")
    }

    @Test func evalStillLooksBuiltIn() {
        let look: String = "[eval.toString(), Function.prototype.toString.call(eval), eval.name, eval.length, 'prototype' in eval, Object.getOwnPropertyNames(eval).sort()].join('|')"
        #expect(Self.value(of: "var before = \(look);" + Self.policy + "String(before === \(look)) + /\\[native code\\]/.test(before)") == "truetrue")
    }

    @Test(arguments: ["", "trustedTypes.createPolicy('q', { createHTML: String });"])
    func evalStillSeesLocalNamesWithoutAScriptPolicy(before: String) {
        #expect(Self.value(of: before + "(function () { var here = 'seen'; return eval('here'); })()") == "seen")
    }

    // MARK: - Content Security Policy

    @Test(arguments: [
        ("trusted-types a b", "a", "ok,TypeError"), ("trusted-types a 'allow-duplicates'", "a", "ok,ok"), ("trusted-types a", "c", "TypeError,TypeError"), ("img-src *", "c", "ok,ok"),
    ])
    func thePolicyOfThePageDecides(header: String, name: String, expected: String) async throws {
        try await ScriptedSite(files: ["/": "<p>x</p>"], pageHeaders: ["content-security-policy": header]).open { tab in
            #expect(tab.rootFrame.js.evaluate("[1, 2].map(function () { try { trustedTypes.createPolicy('\(name)'); return 'ok'; } catch (error) { return error.name; } }).join()") == expected)
        }
    }

    @Test func aRefusedPolicyDoesNotBecomeTheDefault() async throws {
        try await ScriptedSite(files: ["/": "<p>x</p>"], pageHeaders: ["content-security-policy": "trusted-types a"]).open { tab in
            #expect(tab.rootFrame.js.evaluate("try { trustedTypes.createPolicy('default'); } catch (error) {} String(trustedTypes.defaultPolicy)") == "null")
        }
    }

    @Test func aTrustedScriptIsStillRefusedWithoutUnsafeEval() async throws {
        try await ScriptedSite(files: ["/": "<p>x</p>"], pageHeaders: ["content-security-policy": "script-src 'self'"]).open { tab in
            #expect(tab.rootFrame.js.evaluate(Self.policy + "var name = 'none'; try { eval(p.createScript('1')); } catch (error) { name = error.name; } name") == "EvalError")
        }
    }

    // MARK: - Helpers

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<body></body>", rules: "")
        return withExtendedLifetime(page, { JSRuntime(frame: page.frame).evaluate(code) })
    }
}
