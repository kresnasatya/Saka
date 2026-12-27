// MARK: - Header lists

var __headerLists = (function () {
  var states = new WeakMap();

  function stateOf(headers) {
    var state = states.get(headers);
    if (!state) throw new TypeError("Not a Headers object");
    return state;
  }

  // Web IDL §3.2.11 "ByteString"
  function bytes(value) {
    value = String(value);
    if (/[^\u0000-\u00ff]/.test(value)) throw new TypeError("A header cannot hold '" + value + "'");
    return value;
  }

  // Fetch §2.2.2 "normalize"
  function normalized(value) {
    return bytes(value).replace(/^[\t\n\r ]+|[\t\n\r ]+$/g, "");
  }

  function isNamed(name) {
    name = name.toLowerCase();
    return function (header) { return header[0].toLowerCase() === name; };
  }

  function valueOf(state, name) {
    var found = state.list.filter(isNamed(name));
    return found.length === 0 ? null : found.map(function (header) { return header[1]; }).join(", ");
  }

  function checkedName(name) {
    name = bytes(name);
    if (!_isRequestHeader(name, "")) throw new TypeError("'" + name + "' cannot be the name of a header");
    return name;
  }

  // Fetch §5.1 "validate"
  function mayChange(state, name, value) {
    if (!_isRequestHeader(name, value)) throw new TypeError("The header '" + name + "' is not valid");
    if (state.guard === "immutable") throw new TypeError("These headers cannot be changed");
    if (state.guard === "request" || state.guard === "request-no-cors") return !_isForbiddenHeader(name, value);
    return state.guard !== "response" || !/^set-cookie2?$/i.test(name);
  }

  // Fetch §5.1 "append"
  function append(state, name, value) {
    name = bytes(name);
    value = normalized(value);
    if (!mayChange(state, name, value)) return;
    var old = valueOf(state, name);
    if (state.guard === "request-no-cors" && !_isSafelistedHeader(name, old === null ? value : old + ", " + value)) return;
    state.list.push([name, value]);
  }

  // Fetch §5.1 "fill"
  function fill(state, init) {
    if (Object(init) !== init) throw new TypeError("The headers are not an object");
    if (typeof init[Symbol.iterator] === "function") {
      return Array.from(init, function (pair) {
        pair = Object(pair) === pair ? Array.from(pair) : [];
        if (pair.length !== 2) throw new TypeError("Each header needs a name and a value");
        return pair;
      }).forEach(function (pair) { append(state, pair[0], pair[1]); });
    }
    Reflect.ownKeys(init).forEach(function (name) {
      if (Object.prototype.propertyIsEnumerable.call(init, name)) append(state, name, init[name]);
    });
  }

  // Fetch §2.2.2 "sort and combine"
  function sorted(headers) {
    var state = stateOf(headers);
    var names = Array.from(new Set(state.list.map(function (header) { return header[0].toLowerCase(); }))).sort();
    return names.flatMap(function (name) {
      if (name !== "set-cookie") return [[name, valueOf(state, name)]];
      return state.list.filter(isNamed(name)).map(function (header) { return [name, header[1]]; });
    });
  }

  return {
    stateOf: stateOf, valueOf: valueOf, checkedName: checkedName, normalized: normalized, bytes: bytes, isNamed: isNamed, mayChange: mayChange, append: append, sorted: sorted,
    walk: __makePairIterators("Headers", sorted),

    open: function (headers, guard, init) {
      var state = { guard: guard, list: [] };
      states.set(headers, state);
      if (init !== undefined) fill(state, init);
      return headers;
    },

    make: function (guard, init) {
      return this.open(Object.create(Headers.prototype), guard, init);
    },
  };
})();

// MARK: - Headers

// Fetch §5.1
__exposeClass(class Headers {
  constructor(init) {
    __headerLists.open(this, "none", init);
  }

  get [Symbol.toStringTag]() { return "Headers"; }

  append(name, value) {
    var state = __headerLists.stateOf(this);
    __needArguments(arguments, 2);
    __headerLists.append(state, name, value);
  }

  delete(name) {
    var state = __headerLists.stateOf(this);
    __needArguments(arguments, 1);
    name = __headerLists.checkedName(name);
    if (!__headerLists.mayChange(state, name, "")) return;
    if (state.guard === "request-no-cors" && !/^(accept|accept-language|content-language|content-type)$/i.test(name)) return;
    var matches = __headerLists.isNamed(name);
    state.list = state.list.filter(function (header) { return !matches(header); });
  }

  get(name) {
    var state = __headerLists.stateOf(this);
    __needArguments(arguments, 1);
    return __headerLists.valueOf(state, __headerLists.checkedName(name));
  }

  getSetCookie() {
    return __headerLists.stateOf(this).list.filter(__headerLists.isNamed("set-cookie")).map(function (header) { return header[1]; });
  }

  has(name) {
    var state = __headerLists.stateOf(this);
    __needArguments(arguments, 1);
    return state.list.some(__headerLists.isNamed(__headerLists.checkedName(name)));
  }

  set(name, value) {
    var state = __headerLists.stateOf(this);
    __needArguments(arguments, 2);
    name = __headerLists.bytes(name);
    value = __headerLists.normalized(value);
    if (!__headerLists.mayChange(state, name, value)) return;
    if (state.guard === "request-no-cors" && !_isSafelistedHeader(name, value)) return;
    var matches = __headerLists.isNamed(name), first = state.list.find(matches);
    if (!first) return void state.list.push([name, value]);
    state.list = state.list.filter(function (header) { return header === first || !matches(header); });
    first[1] = value;
  }

  forEach(callback, self) {
    __needArguments(arguments, 1);
    if (typeof callback !== "function") throw new TypeError("The callback is not a function");
    for (var pair of this.entries()) callback.call(self, pair[1], pair[0], this);
  }

  entries() { return __headerLists.walk(this, function (pair) { return [pair[0], pair[1]]; }); }
  keys() { return __headerLists.walk(this, function (pair) { return pair[0]; }); }
  values() { return __headerLists.walk(this, function (pair) { return pair[1]; }); }
});

Object.defineProperty(Headers.prototype, Symbol.iterator, { value: Headers.prototype.entries, writable: true, configurable: true });
