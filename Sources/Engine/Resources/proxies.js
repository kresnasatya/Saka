// MARK: - Proxies of the page

var Proxy = __globalThis.Proxy;

// ECMAScript §28.2: nothing about a proxy tells that it is one. Saka remembers the ones that a page
// makes, and uses the original constructor for its own.
var __pageProxies = (function () {
  var known = new WeakSet(), add = WeakSet.prototype.add, has = WeakSet.prototype.has, apply = Reflect.apply;
  var original = Proxy, revocableOf = Proxy.revocable;

  var make = function Proxy(target, handler) {
    if (new.target === undefined) throw new TypeError("calling Proxy constructor without new is invalid");
    var proxy = new original(target, handler);
    apply(add, known, [proxy]);
    return proxy;
  };

  // ECMAScript §20.2.4.3: a bound function has no prototype property, as the original has none.
  var made = Object.defineProperty(make.bind(), "name", { configurable: true, value: "Proxy" });
  Object.defineProperty(made, "revocable", {
    configurable: true,
    writable: true,
    value: {
      revocable(target, handler) {
        var pair = apply(revocableOf, original, [target, handler]);
        apply(add, known, [pair.proxy]);
        return pair;
      },
    }.revocable,
  });
  __exposeClass(made);

  return { has: function (value) { return apply(has, known, [value]); } };
})();
