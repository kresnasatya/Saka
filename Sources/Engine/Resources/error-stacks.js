// MARK: - Stacks of errors

(function () {
  var construct = Reflect.construct, apply = Reflect.apply, define = Object.defineProperty, setPrototype = Object.setPrototypeOf, propertyOf = Object.getOwnPropertyDescriptor;
  var indexOf = String.prototype.indexOf, slice = String.prototype.slice, exec = RegExp.prototype.exec;
  var native = "@[native code]", own = native + ":";
  var place = /^[^@]*@(?!\[native code\])(.+):(\d+):(\d+)$/;
  var main = Error, capture = Error.captureStackTrace, toObject = Object;

  function change(object, name, value) { define(object, name, { __proto__: null, value: value }); }

  function find(text, part) { return apply(indexOf, text, [part]); }

  function eachCall(stack, visit) {
    while (stack !== "") {
      var end = find(stack, "\n"), call = end === -1 ? stack : apply(slice, stack, [0, end]);
      stack = end === -1 ? "" : apply(slice, stack, [end + 1]);
      if (visit(call, stack)) return;
    }
  }

  function afterWrapper(stack) {
    var rest = stack;
    eachCall(stack, function (call, left) {
      rest = left;
      return find(call, own) !== -1;
    });
    return rest;
  }

  function cleaned(stack) {
    if (find(stack, own) === -1) return stack;
    var text = "", waiting = "", entry = null;
    function add(call) { text += (text === "" ? "" : "\n") + call; }
    eachCall(stack, function (call) {
      var at = find(call, own);
      if (at !== -1) {
        entry = apply(slice, call, [0, at]) + native;
        waiting = "";
      } else if (apply(slice, call, [-native.length]) === native) {
        waiting += (waiting === "" ? "" : "\n") + call;
      } else {
        if (entry !== null) add(entry);
        if (waiting !== "") add(waiting);
        entry = null;
        waiting = "";
        add(call);
      }
    });
    if (entry === null && waiting !== "") add(waiting);
    return text;
  }

  function clean(error, stack, isWrapped) {
    if (typeof stack !== "string") return;
    var text = cleaned(isWrapped ? afterWrapper(stack) : stack), found = null;
    change(error, "stack", text);
    var line = propertyOf(error, "line");
    if (!line || typeof line.value !== "number") return;
    eachCall(text, function (call) { return (found = apply(exec, place, [call])) !== null; });
    if (found === null) {
      delete error.line;
      delete error.column;
      delete error.sourceURL;
      return;
    }
    change(error, "line", +found[2]);
    change(error, "column", +found[3]);
    change(error, "sourceURL", found[1]);
  }

  function raiseLimit() {
    var limit = main.stackTraceLimit;
    if (typeof limit === "number" && limit > 0) main.stackTraceLimit = limit + 2;
    return limit;
  }

  function stackOf(error) {
    var property = propertyOf(error, "stack");
    return property ? property.value : undefined;
  }

  // ECMAScript §10.1.14: a prototype that is not an object is not used.
  function adopt(error, prototype) {
    if (toObject(prototype) === prototype) setPrototype(error, prototype);
  }

  function wrap(holder, name, parent) {
    var original = holder[name];
    if (typeof original !== "function") return null;
    var wrapper = ({ [name]: function () {
      var error, target = new.target, limit = raiseLimit();
      try { error = construct(original, arguments); } finally { main.stackTraceLimit = limit; }
      if (target !== undefined && target !== wrapper) adopt(error, target.prototype);
      clean(error, stackOf(error), true);
      return error;
    } })[name];
    define(wrapper, "length", { __proto__: null, value: original.length, configurable: true });
    define(wrapper, "prototype", { __proto__: null, value: original.prototype, writable: false, configurable: false });
    if (parent) setPrototype(wrapper, parent);
    define(original.prototype, "constructor", { __proto__: null, value: wrapper, writable: true, enumerable: false, configurable: true });
    define(holder, name, { __proto__: null, value: wrapper, writable: true, enumerable: false, configurable: true });
    return wrapper;
  }

  var wrapped = wrap(__globalThis, "Error", null);
  define(wrapped, "stackTraceLimit", {
    __proto__: null, enumerable: true, configurable: true,
    get: function () { return main.stackTraceLimit; },
    set: function (value) { main.stackTraceLimit = value; },
  });
  if (main.isError) define(wrapped, "isError", propertyOf(main, "isError"));
  define(wrapped, "captureStackTrace", {
    __proto__: null, writable: true, enumerable: true, configurable: true,
    value: {
      captureStackTrace(object, start) {
        var limit = raiseLimit();
        try { apply(capture, main, start === undefined ? [object] : [object, start]); } finally { main.stackTraceLimit = limit; }
        clean(object, stackOf(object), start === undefined);
      },
    }.captureStackTrace,
  });
  ["TypeError", "RangeError", "SyntaxError", "ReferenceError", "EvalError", "URIError", "AggregateError", "SuppressedError"].forEach(function (name) { wrap(__globalThis, name, wrapped); });
  ["CompileError", "LinkError", "RuntimeError"].forEach(function (name) { if (typeof WebAssembly === "object") wrap(WebAssembly, name, wrapped); });
})();
