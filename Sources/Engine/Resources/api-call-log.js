var __startCallLog = (function () {
  var textLimit = 80;
  var global = this;
  var standardNames = _webAPINames().window.split(" ");
  var builtIns = new Set(globalNames());
  var define = Object.defineProperty;
  var depth = 0;
  var pending = null;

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
    if (value instanceof Node && Object.prototype.hasOwnProperty.call(value, "handle")) {
      var tag = _tagName(value.handle);
      return tag ? "<" + tag + ">" : _nodeKind(value.handle);
    }
    return "object";
  }

  function run(name, body) {
    if (pending !== null) {
      var opening = pending;
      pending = null;
      _noteCall("  ".repeat(depth - 1) + opening + " {");
    }
    pending = name;
    depth += 1;
    var ending;
    try {
      var result = body();
      ending = name.indexOf(" = ") === -1 ? " → " + show(result) : "";
      return result;
    } catch (error) {
      ending = " threw " + (Object(error) === error ? error.name + ": " + error.message : show(error));
      throw error;
    } finally {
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
      define(object, name, property);
    }
  }

  function watch(object, receiver) {
    Object.getOwnPropertyNames(object).forEach(function (name) {
      if (name[0] !== "_" && name !== "constructor") watchProperty(object, name, receiver);
    });
  }

  function named(name) {
    return function () { return name; };
  }

  return function () {
    Object.defineProperty = define;

    var fire = __fire;
    __fire = function (target, event, shownTarget) {
      return run("event " + __eventState(event).type + " on " + show(target), function () { return fire(target, event, shownTarget); });
    };
    var callTimer = __callTimer;
    __callTimer = function (timer) {
      return run("timer", function () { return callTimer(timer); });
    };

    watch(Document.prototype, named("document"));
    watch(__location, named("location"));
    watch(history, named("history"));
    [["event", Event], ["request", XMLHttpRequest], ["performance", Performance], ["crypto", Crypto], ["navigator", Navigator], ["storage", Storage], ["port", MessagePort],
      ["canvas", CanvasRenderingContext2D], ["encoder", TextEncoder], ["decoder", TextDecoder], ["classList", DOMTokenList], ["blob", Blob], ["url", URL], ["params", URLSearchParams],
      ["worker", Worker], ["stream", ReadableStream], ["reader", ReadableStreamDefaultReader],
      ["writable", WritableStream], ["writer", WritableStreamDefaultWriter], ["controller", AbortController], ["signal", AbortSignal],
      ["performanceObserver", PerformanceObserver], ["observedEntries", PerformanceObserverEntryList], ["rect", DOMRectReadOnly], ["style", CSSStyleDeclaration], ["attributes", NamedNodeMap], ["iterator", NodeIterator], ["walker", TreeWalker], ["sheet", CSSStyleSheet]].forEach(function (pair) {
      watch(pair[1].prototype, named(pair[0]));
    });
    watch(URL, named("URL"));
    watch(AbortSignal, named("AbortSignal"));
    watch(PerformanceObserver, named("PerformanceObserver"));
    watch(EventTarget.prototype, show);
    __nodeInterfaces.forEach(function (constructor) {
      if (constructor !== Document) watch(constructor.prototype, show);
    });

    globalNames().forEach(function (name) {
      if (builtIns.has(name) || name[0] === "_") return;
      var property = Object.getOwnPropertyDescriptor(global, name);
      watchProperty(global, name, typeof property.value === "function" ? null : named("window"));
    });
  };
}).call(this);
