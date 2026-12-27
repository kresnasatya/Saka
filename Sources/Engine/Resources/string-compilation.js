// MARK: - String compilation

function __makeEval(run) {
  var made = ({ eval(code) { return run(code); } }).eval.bind(undefined);
  Object.defineProperty(made, "name", { value: "eval" });
  return made;
}

// Trusted Types §2.3.2: eval runs a TrustedScript. JavaScriptCore gives any object back unread, so Saka
// replaces eval once a page has a policy that can make one.
var __runTrustedScriptsInEval = (function () {
  var isDone = false;
  return function () {
    if (isDone) return;
    isDone = true;
    var before = __globalThis.eval;
    __globalThis.eval = __makeEval(function (code) {
      return before(__trustedTypes.is("TrustedScript", code) ? __trustedTypes.textOf("TrustedScript", code) : code);
    });
  };
})();

function __guardStringCompilation() {
  var isAllowed = __allowsStringCompilation;
  var nativeEval = eval;

  function check() {
    if (!isAllowed()) throw new EvalError("the page's Content Security Policy does not allow 'unsafe-eval'");
  }

  function replaceConstructor(sample, parent) {
    var prototype = Object.getPrototypeOf(sample);
    var original = prototype.constructor;
    var replacement = function (...args) {
      check();
      return Reflect.construct(original, args, new.target || replacement);
    };
    Object.defineProperty(replacement, "name", { value: original.name });
    Object.defineProperty(replacement, "prototype", { value: prototype, writable: false });
    Object.setPrototypeOf(replacement, parent);
    Object.defineProperty(prototype, "constructor", { value: replacement });
    return replacement;
  }

  __globalThis.Function = replaceConstructor(function () {}, Object.getPrototypeOf(Function));
  [async function () {}, function* () {}, async function* () {}].forEach(function (sample) {
    replaceConstructor(sample, __globalThis.Function);
  });
  __globalThis.eval = __makeEval(function (code) {
    if (typeof code !== "string") return code;
    check();
    return nativeEval(code);
  });
}
