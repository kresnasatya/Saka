var __startCallLog = (function () {
  var textLimit = 80;
  var global = this;
  var standardNames = _webAPINames().window.split(" ");
  var builtIns = new Set(globalNames());
  var define = Object.defineProperty;
  var depth = 0;
  var pending = null;
  var isInside = false;
  var tracedClasses = new Map();
  var itemLimit = 6, callerLimit = 4;

  Object.defineProperty = function (object, name, property) {
    return define(object, name, "configurable" in property ? property : Object.assign({}, property, { configurable: true }));
  };

  function globalNames() {
    var names = standardNames.filter(function (name) { return Object.getOwnPropertyDescriptor(global, name) !== undefined; });
    return Array.from(new Set(Object.getOwnPropertyNames(global).concat(names)));
  }

  function show(value) {
    if (typeof value === "string") {
      return value.length > textLimit ? JSON.stringify(value.slice(0, textLimit)).slice(0, -1) + "…\" " + value.length : JSON.stringify(value);
    }
    if (typeof value === "function") return "function";
    if (value === global) return "window";
    if (value === document) return "document";
    if (Object(value) !== value) return String(value);
    if (Array.isArray(value)) return "Array(" + value.length + ")";
    if (value instanceof NodeList || value instanceof HTMLCollection) return listText(value);
    if (value instanceof Node && Object.prototype.hasOwnProperty.call(value, "handle")) {
      var tag = _tagName(value.handle);
      return tag ? "<" + tag + ">" : _nodeKind(value.handle);
    }
    return "object";
  }

  function listText(list) {
    try {
      return Object.prototype.toString.call(list).slice(8, -1) + "(" + __nodeLists.stateOf(list).length() + ")";
    } catch (error) {
      return "object";
    }
  }

  function list(count, item) {
    var shown = [];
    for (var index = 0; index < Math.min(count, itemLimit); index++) shown.push(item(index));
    if (count > itemLimit) shown.push("… " + (count - itemLimit) + " more");
    return shown.join(", ");
  }

  function showItem(object, name) {
    var property = Object.getOwnPropertyDescriptor(object, name);
    return !property ? "undefined" : "value" in property ? show(property.value) : "getter";
  }

  function showGiven(value) {
    if (typeof value === "function") return ("function " + showName(value)).trim();
    if (Array.isArray(value)) return "[" + list(value.length, function (index) { return showItem(value, index); }) + "]";
    if (Object(value) !== value || Object.getPrototypeOf(value) !== Object.prototype) return show(value);
    var names = Object.keys(value);
    return "{" + list(names.length, function (index) { return names[index] + ": " + showItem(value, names[index]); }) + "}";
  }

  function showName(body) {
    var name = Object.getOwnPropertyDescriptor(body, "name");
    return name && typeof name.value === "string" ? name.value : "";
  }

  function readGiven(body) {
    try { return body.arguments; } catch (error) { return null; }
  }

  function noteGiven(body) {
    for (var count = 0; body && count < callerLimit; count++) {
      var given = readGiven(body);
      if (!given) return;
      if (given.length) _noteCall("  ".repeat(depth + 1) + (showName(body) || "function") + " was given (" + Array.prototype.map.call(given, showGiven).join(", ") + ")");
      body = body.caller;
    }
  }

  function openPending() {
    if (pending === null) return;
    var opening = pending;
    pending = null;
    _noteCall("  ".repeat(depth - 1) + opening + " {");
  }

  function run(name, body, isPageCode) {
    openPending();
    pending = name;
    depth += 1;
    var ending, wasInside = isInside;
    isInside = !isPageCode;
    try {
      var result = body();
      ending = name.indexOf(" = ") === -1 ? " → " + show(result) : "";
      return result;
    } catch (error) {
      ending = " threw " + (Object(error) === error ? error.name + ": " + error.message : show(error));
      throw error;
    } finally {
      isInside = wasInside;
      depth -= 1;
      var start = pending === null ? "}" : name;
      pending = null;
      _noteCall("  ".repeat(depth) + start + ending);
    }
  }

  function traced(name, body, receiver) {
    function shown(self, args) {
      return (receiver ? receiver(self) + "." : "") + name + "(" + args.map(show).join(", ") + ")";
    }
    return new Proxy(body, {
      apply: function (body, self, args) {
        return run(shown(self, args), function () { return Reflect.apply(body, self, args); });
      },
      construct: function (body, args, target) {
        return run("new " + shown(null, args), function () { return Reflect.construct(body, args, target); });
      },
      getPrototypeOf: function (body) {
        var parent = Reflect.getPrototypeOf(body);
        return tracedClasses.get(parent) || parent;
      },
    });
  }

  function watchProperty(object, name, receiver) {
    var property = Object.getOwnPropertyDescriptor(object, name);
    if (typeof property.value === "function" && property.writable) {
      object[name] = traced(name, property.value, receiver);
    } else if (property.configurable && property.get) {
      var get = property.get, set = property.set;
      property.get = function () {
        var self = this;
        return run(receiver(self) + "." + name, function () { return get.call(self); });
      };
      property.set = set && function (value) {
        var self = this;
        run(receiver(self) + "." + name + " = " + show(value), function () { set.call(self, value); });
      };
      define(property.get, "name", { value: get.name });
      if (set) define(property.set, "name", { value: set.name });
      define(object, name, property);
    }
  }

  // Web IDL §3.7.9: some functions are shared, with Array.prototype or with Symbol.iterator, and stay shared.
  function watch(object, receiver) {
    var names = Object.getOwnPropertyNames(object).filter(function (name) {
      var property = Object.getOwnPropertyDescriptor(object, name);
      return name[0] !== "_" && name !== "constructor" && !(property.value && property.value === Array.prototype[name]);
    });
    var iterator = object[Symbol.iterator], shared = names.find(function (name) { return iterator && Object.getOwnPropertyDescriptor(object, name).value === iterator; });
    names.forEach(function (name) { watchProperty(object, name, receiver); });
    if (shared) object[Symbol.iterator] = object[shared];
  }

  // Web IDL §3.7.3: the prototype of a class points back at the class.
  function traceClass(name) {
    var original = global[name], prototype = original.prototype;
    watchProperty(global, name, null);
    if (global[name] === original || !prototype) return;
    tracedClasses.set(original, global[name]);
    var link = Object.getOwnPropertyDescriptor(prototype, "constructor");
    if (link && link.value === original && link.configurable) define(prototype, "constructor", Object.assign(link, { value: global[name] }));
  }

  function watchStack(error, stack) {
    define(error, "stack", {
      configurable: true, enumerable: false,
      get: function () {
        if (!isInside) {
          openPending();
          _noteCall("  ".repeat(depth) + "error.stack → " + show(stack));
        }
        return stack;
      },
      set: function (value) { define(this, "stack", { configurable: true, writable: true, enumerable: false, value: value }); },
    });
  }

  function traceError(name) {
    var original = global[name];
    var traced = new Proxy(original, {
      construct: function construct(body, args, target) {
        var error = Reflect.construct(body, args, target);
        var calls = String(error.stack).split("\n");
        while (calls.length > 1 && /^construct@|@\[native code\]$/.test(calls[0])) calls.shift();
        watchStack(error, calls.join("\n"));
        if (!isInside) {
          openPending();
          _noteCall("  ".repeat(depth) + "new " + name + "(" + args.map(show).join(", ") + ") at " + calls[0]);
          isInside = true;
          try { noteGiven(construct.caller); } finally { isInside = false; }
        }
        return error;
      },
      getPrototypeOf: function (body) {
        var parent = Reflect.getPrototypeOf(body);
        return tracedClasses.get(parent) || parent;
      },
    });
    tracedClasses.set(original, traced);
    define(global, name, Object.assign(Object.getOwnPropertyDescriptor(global, name), { value: traced }));
    define(original.prototype, "constructor", Object.assign(Object.getOwnPropertyDescriptor(original.prototype, "constructor"), { value: traced }));
  }

  function traceStyles() {
    var make = __styles.make;
    __styles.make = function (own) {
      return make(Object.assign({}, own, {
        read: function (name) { return run("style." + name, function () { return own.read(name); }); },
        write: function (name, value, priority) { run("style." + name + " = " + show(value), function () { own.write(name, value, priority); }); },
      }));
    };
  }

  function named(name) {
    return function () { return name; };
  }

  return function () {
    Object.defineProperty = define;

    var fire = __fire;
    __fire = function (target, event, shownTarget) {
      return run("event " + __eventState(event).type + " on " + show(target), function () { return fire(target, event, shownTarget); }, true);
    };
    var callTimer = __callTimer;
    __callTimer = function (timer) {
      return run("timer", function () { return callTimer(timer); }, true);
    };

    var stackText = __stackText;
    __stackText = function (error) {
      var wasInside = isInside;
      isInside = true;
      try { return stackText(error); } finally { isInside = wasInside; }
    };

    var reportException = _reportException;
    _reportException = function (script, message, stack) {
      openPending();
      String(stack || "").split("\n").forEach(function (call, index) {
        _noteCall("  ".repeat(depth) + (index === 0 ? script + " crashed: " + message + (call && " at " + call) : "  at " + call));
      });
      reportException(script, message, stack);
    };

    watch(Document.prototype, named("document"));
    watch(__location, named("location"));
    watch(History.prototype, named("history"));
    [["event", Event], ["request", XMLHttpRequest], ["headers", Headers], ["fetchRequest", Request], ["response", Response], ["formData", FormData], ["file", File], ["resizeObserver", ResizeObserver], ["resizeEntry", ResizeObserverEntry], ["intersectionObserver", IntersectionObserver],
      ["intersectionEntry", IntersectionObserverEntry], ["mutationObserver", MutationObserver], ["mutation", MutationRecord], ["performance", Performance], ["crypto", Crypto], ["navigator", Navigator], ["screen", Screen], ["storage", Storage], ["port", MessagePort],
      ["canvas", CanvasRenderingContext2D], ["encoder", TextEncoder], ["decoder", TextDecoder], ["classList", DOMTokenList], ["blob", Blob], ["url", URL], ["params", URLSearchParams],
      ["worker", Worker], ["stream", ReadableStream], ["reader", ReadableStreamDefaultReader],
      ["writable", WritableStream], ["writer", WritableStreamDefaultWriter], ["controller", AbortController], ["signal", AbortSignal],
      ["performanceObserver", PerformanceObserver], ["observedEntries", PerformanceObserverEntryList], ["rect", DOMRectReadOnly], ["style", CSSStyleDeclaration], ["attributes", NamedNodeMap], ["iterator", NodeIterator], ["walker", TreeWalker], ["sheet", CSSStyleSheet],
      ["list", NodeList], ["collection", HTMLCollection], ["trustedTypes", TrustedTypePolicyFactory], ["policy", TrustedTypePolicy]].forEach(function (pair) {
      watch(pair[1].prototype, named(pair[0]));
    });
    watch(URL, named("URL"));
    watch(AbortSignal, named("AbortSignal"));
    watch(Response, named("Response"));
    watch(PerformanceObserver, named("PerformanceObserver"));
    watch(WebAssembly, named("WebAssembly"));
    watch(console, named("console"));
    watchProperty(Function.prototype, "toString", function (body) { return typeof body === "function" && body.name || "function"; });
    traceStyles();
    ["Error", "TypeError", "RangeError", "SyntaxError", "ReferenceError", "EvalError", "URIError"].forEach(traceError);
    watch(EventTarget.prototype, show);
    __nodeInterfaces.forEach(function (constructor) {
      if (constructor !== Document) watch(constructor.prototype, show);
    });

    globalNames().forEach(function (name) {
      var property = Object.getOwnPropertyDescriptor(global, name);
      if (typeof property.value === "function" && property.value.prototype instanceof Event) watch(property.value.prototype, named("event"));
    });
    globalNames().forEach(function (name) {
      if (builtIns.has(name) || name[0] === "_") return;
      var property = Object.getOwnPropertyDescriptor(global, name);
      if (typeof property.value === "function") traceClass(name);
      else watchProperty(global, name, named("window"));
    });
  };
}).call(this);
