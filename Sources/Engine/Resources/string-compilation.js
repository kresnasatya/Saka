// MARK: - String compilation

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
  __globalThis.eval = function eval(code) {
    if (typeof code !== "string") return code;
    check();
    return nativeEval(code);
  };
}
