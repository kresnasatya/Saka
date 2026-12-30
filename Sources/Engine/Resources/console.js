// MARK: - Console

function __consoleText(value) {
  try {
    return String(value);
  } catch (error) {
    return Object.prototype.toString.call(value);
  }
}

function __stackText(error) {
  try {
    return typeof error.stack === "string" ? error.stack : null;
  } catch (unreadable) {
    return null;
  }
}

// Console Standard §2.3: how a value is printed is up to the browser. Saka does not call its
// getters, its toString or the traps of a proxy for that.
var __printed = (function () {
  var propertyOf = Object.getOwnPropertyDescriptor;
  var parentOf = Object.getPrototypeOf;
  var isArray = Array.isArray;
  var isError = Error.isError || function (value) { return value instanceof Error; };
  var sourceOf = Function.prototype.toString;
  var apply = Reflect.apply;
  var exceptionOf = __domExceptions.stateOf;
  var isProxy = __pageProxies.has;

  function stored(object, name, type) {
    for (; object !== null && !isProxy(object); object = parentOf(object)) {
      var property = propertyOf(object, name);
      if (property && typeof property.value === type) return property.value;
    }
    return undefined;
  }

  function typeOf(object) {
    var maker = stored(parentOf(object), "constructor", "function");
    return "[object " + (maker && stored(maker, "name", "string") || "Object") + "]";
  }

  function errorText(error) {
    var exception = exceptionOf(error);
    var parts = exception ? [exception.name, exception.message] : [stored(error, "name", "string"), stored(error, "message", "string")];
    return parts.filter(Boolean).join(": ");
  }

  function arrayText(list, open) {
    var items = [];
    for (var index = 0; index < list.length; index++) {
      var property = propertyOf(list, index);
      var value = property && property.value;
      items.push(value === null || value === undefined || open.indexOf(value) !== -1 ? "" : text(value, open));
    }
    return items.join(",");
  }

  function text(value, open) {
    if (typeof value === "function") return apply(sourceOf, value, []);
    if (value === null || typeof value !== "object") return String(value);
    if (isProxy(value)) return "[object Proxy]";
    if (isArray(value)) return arrayText(value, open.concat([value]));
    return isError(value) ? errorText(value) : typeOf(value);
  }

  return function (value) { return text(value, []); };
})();

console = (function () {
  var counts = new Map();
  var timers = new Map();
  var depth = 0;

  function print(text) {
    var indent = "  ".repeat(depth);
    _log(indent + text.split("\n").join("\n" + indent));
  }

  function textOf(data) {
    return data.map(__printed).join(" ");
  }

  // Console Standard §2.1: a call without arguments prints nothing.
  function log(prefix, data) {
    if (data.length > 0) print(prefix + textOf(data));
  }

  function openGroup(name, data) {
    print(data.length > 0 ? textOf(data) : "console." + name);
    depth += 1;
  }

  function elapsed(label) {
    if (timers.has(label)) return label + ": " + (_performanceNow() - timers.get(label)).toFixed(1) + " ms";
    print("[warn] There is no timer '" + label + "'");
    return null;
  }

  // Console Standard §1: between console and Object.prototype is an empty object.
  var made = Object.assign(Object.create(Object.create(Object.prototype)), {
    // Console Standard §1.1.1
    assert(condition = false, ...data) {
      if (condition) return;
      if (typeof data[0] === "string") data[0] = "Assertion failed: " + data[0];
      else data.unshift("Assertion failed");
      log("[error] ", data);
    },

    // Console Standard §1.1.2
    clear() { depth = 0; },

    debug(...data) { log("[debug] ", data); },
    error(...data) { log("[error] ", data); },
    info(...data) { log("[info] ", data); },
    log(...data) { log("", data); },

    // Console Standard §1.1.7: what is not shown as a table is printed like any other value.
    table(...data) { log("", data.slice(0, 1)); },

    // Console Standard §1.1.8
    trace(...data) {
      print("[trace] " + textOf(data) + "\n" + String(new Error().stack).split("\n").slice(1).join("\n"));
    },

    warn(...data) { log("[warn] ", data); },
    dir(...data) { print(__printed(data[0])); },
    dirxml(...data) { log("", data); },

    // Console Standard §1.2.1
    count(label = "default") {
      label = `${label}`;
      counts.set(label, (counts.get(label) || 0) + 1);
      print("[info] " + label + ": " + counts.get(label));
    },

    // Console Standard §1.2.2
    countReset(label = "default") {
      label = `${label}`;
      if (counts.has(label)) counts.set(label, 0);
      else print("[warn] There is no count for '" + label + "'");
    },

    // Console Standard §1.3
    group(...data) { openGroup("group", data); },
    groupCollapsed(...data) { openGroup("groupCollapsed", data); },
    groupEnd() { depth = Math.max(0, depth - 1); },

    // Console Standard §1.4.1
    time(label = "default") {
      label = `${label}`;
      if (timers.has(label)) print("[warn] The timer '" + label + "' already runs");
      else timers.set(label, _performanceNow());
    },

    // Console Standard §1.4.2
    timeLog(label = "default", ...data) {
      var text = elapsed(`${label}`);
      if (text !== null) log("", [text].concat(data));
    },

    // Console Standard §1.4.3
    timeEnd(label = "default") {
      var text = elapsed(`${label}`);
      timers.delete(`${label}`);
      if (text !== null) print("[info] " + text);
    },
  });
  Object.defineProperty(made, Symbol.toStringTag, { configurable: true, value: "console" });
  return made;
})();
