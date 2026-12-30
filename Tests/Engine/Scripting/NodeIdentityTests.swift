import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NodeIdentityTests {
    // MARK: - One object per node

    @Test(arguments: [
        "document.body === document.body",
        "document.documentElement === document.documentElement && document.head === document.head",
        "box === document.querySelector('#box') && box === document.querySelectorAll('div')[0]",
        "p.parentNode === box && box.firstChild === p && box.children[0] === p && box.childNodes[0] === p",
        "p.nextSibling === last && last.previousSibling === p && box.firstElementChild === p",
        "document.getElementsByTagName('p')[0] === p && box.getElementsByTagName('p')[0] === p",
        "box.removeChild(p) === p && box.appendChild(p) === p",
        "p.firstChild === p.firstChild",
        "var seen; box.addEventListener('x', function (e) { seen = e.target === p && e.currentTarget === box && this === box; }); p.dispatchEvent(new Event('x', { bubbles: true })); seen",
    ])
    func everyWayToReachANodeGivesTheSameObject(code: String) async throws {
        try await open { js in
            #expect(js.evaluate("var box = document.getElementById('box'), p = document.getElementById('p'), last = document.getElementById('last'); \(code)") == true)
        }
    }

    @Test func aNodeCannotBeMadeOrRenumberedByAPage() async throws {
        try await open { js in
            #expect(js.evaluate("""
                var name = 'none', body = document.body, tag = body.innerHTML;
                try { new Node(1); } catch (error) { name = error.name; }
                body.handle = 99999;
                name + (document.body.innerHTML === tag)
            """) == "TypeErrortrue")
        }
    }

    @Test func aNodeDoesNotShowItsNumber() async throws {
        try await open { js in
            #expect(js.evaluate("""
                var made = [document.body, document.createElement('p'), document.createTextNode('x'), document.createDocumentFragment(), document.implementation.createHTMLDocument('x')];
                made.map(function (node) { return Reflect.ownKeys(node).join() + typeof node.handle + ('handle' in node); }).join() + ('handle' in Node.prototype)
            """) == Array(repeating: "undefinedfalse,", count: 4).joined() + "locationundefinedfalsefalse")
        }
    }

    @Test func aClosedShadowRootCannotBeGuessed() async throws {
        try await open { js in
            #expect(js.evaluate("""
                document.body.attachShadow({ mode: 'closed' }).innerHTML = '<b>hidden</b>';
                var found = 0, wrong = 0, text = Object.getOwnPropertyDescriptor(ShadowRoot.prototype, 'innerHTML').get;
                for (var i = 0; i < 200; i++) {
                  try { if (text.call(Object.create(ShadowRoot.prototype, { handle: { value: i } })) === '<b>hidden</b>') found++; } catch (error) { if (error.name !== 'TypeError') wrong++; }
                }
                [found, wrong].join()
            """) == "0,0")
        }
    }

    @Test func aPageThatReplacesBuiltInsSeesNoNumbers() async throws {
        try await open { js in
            #expect(js.evaluate("""
                var seen = 0, get = WeakMap.prototype.get, has = WeakMap.prototype.has, own = Object.prototype.hasOwnProperty;
                WeakMap.prototype.get = function (key) { var value = get.call(this, key); if (typeof value === 'number') seen++; return value; };
                Object.prototype.hasOwnProperty = function (name) { if (name === 'handle') seen++; return own.call(this, name); };
                document.body.getAttribute('id'); document.body.append(document.createElement('i')); document.body.contains(document.body.lastChild);
                WeakMap.prototype.get = get; Object.prototype.hasOwnProperty = own; seen
            """) == 0)
        }
    }

    @Test func aNodeThatMovedAwayNoLongerWorksWithTheOldPage() async throws {
        try await IframePage.open(.sameOrigin) { page in
            #expect(page.outer.evaluate("""
                var other = document.getElementById('f').contentDocument, node = document.createElement('p'), name = 'none', get = Element.prototype.getAttribute;
                node.setAttribute('title', 'mine'); other.body.append(node);
                try { get.call(node, 'title'); } catch (error) { name = error.name; }
                var moved = node.getAttribute('title');
                document.body.append(node);
                [name, moved, get.call(node, 'title')].join()
            """) == "NotFoundError,mine,mine")
        }
    }

    @Test func removingANodeThatIsNotAChildIsRefused() async throws {
        try await open { js in
            #expect(js.evaluate("""
                try { document.body.removeChild(document.getElementById('p')); 'removed'; } catch (error) { error.name; }
            """) == "NotFoundError")
        }
    }

    // MARK: - Ids as global names

    @Test func anIdIsAGlobalNameThatFollowsThePage() async throws {
        try await open { js in
            #expect(js.evaluate("""
                var found = p === document.getElementById('p');
                p.remove();
                var gone = typeof p;
                document.body.innerHTML = '<i id="p"></i><i id="document"></i>';
                [found, gone, p === document.body.children[0], typeof document.querySelector].join()
            """) == "true,undefined,true,function")
        }
    }

    @Test func aPageVariableWinsOverAnId() async throws {
        try await open { js in
            js.run(script: "test", code: "var box = 'mine'; document.body.innerHTML = '<i id=\"box\"></i>'")
            #expect(js.evaluate("box") == "mine")
        }
    }

    // MARK: - What is kept

    @Test func dataOnANodeInThePageIsNeverLost() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var secret = new WeakMap(), clicks = 0;
                (function () {
                    var p = document.getElementById('p');
                    p.extra = { n: 7 };
                    secret.set(p, 'kept');
                    p.addEventListener('click', function () { clicks += 1; });
                })();
            """)
            await collect(js)
            #expect(js.evaluate("""
                var again = document.getElementById('p');
                again.dispatchEvent(new Event('click'));
                [again.extra && again.extra.n, secret.get(again), clicks].join()
            """) == "7,kept,1")
        }
    }

    @Test func oneHeldNodeKeepsTheDataOfItsWholeRemovedTree() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var held;
                (function () {
                    var outer = document.createElement('div'), middle = document.createElement('div');
                    held = document.createElement('p');
                    outer.appendChild(middle); middle.appendChild(held);
                    outer.extra = 'outer'; middle.extra = 'middle';
                })();
            """)
            await collect(js)
            #expect(js.evaluate("held.parentNode.extra + held.parentNode.parentNode.extra") == "middleouter")
        }
    }

    @Test func aTreePutBackInThePageKeepsItsDataWithoutBeingHeld() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var held = document.createElement('div');
                held.id = 'back';
                held.appendChild(document.createElement('p')).extra = 'child';
                held.extra = 'parent';
            """)
            await collect(js)
            js.run(script: "test", code: "document.body.appendChild(held); held = null;")
            await collect(js)
            #expect(js.evaluate("var back = document.getElementById('back'); back.extra + back.children[0].extra") == "parentchild")
        }
    }

    @Test func twoTreesJoinedOutsideThePageKeepEachOther() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var one = document.createElement('div'), two = document.createElement('div');
                one.extra = 'one';
                two.appendChild(document.createElement('p')).extra = 'deep';
            """)
            await collect(js)
            js.run(script: "test", code: "one.appendChild(two); var held = two; one = two = null;")
            await collect(js)
            #expect(js.evaluate("held.parentNode.extra + held.children[0].extra") == "onedeep")
        }
    }

    // MARK: - What is let go

    @Test func nodesNothingCanReachAreLetGo() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var watched = [];
                for (var i = 0; i < 500; i++) {
                    var row = document.createElement('div');
                    row.appendChild(document.createElement('p')).extra = new Array(100);
                    document.body.appendChild(row);
                    row.remove();
                    watched.push(new WeakRef(row));
                }
                row = null;
            """)
            await collect(js)
            let left: Int = try #require(js.evaluate("watched.filter(function (ref) { return ref.deref(); }).length"))
            #expect(left < 100)
        }
    }

    // MARK: - Helpers

    private func collect(_ js: JSRuntime) async {
        for _ in 0..<4 {
            js.run(script: "garbage", code: "for (var i = 0; i < 600; i++) document.createElement('i');")
            collectGarbage(js)
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func open(_ check: (JSRuntime) async throws -> Void) async throws {
        let page: String = #"<html><head></head><body><div id="box"><p id="p">text</p><b id="last"></b></div></body></html>"#
        try await ScriptedSite(files: ["/": page]).open { tab in try await check(tab.rootFrame.js) }
    }
}
