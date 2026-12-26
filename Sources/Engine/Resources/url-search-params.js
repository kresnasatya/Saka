// MARK: - Form encoding

var __forms = (function () {
  // Web IDL §3.2.12 "USVString": half of a surrogate pair becomes U+FFFD.
  function text(value) {
    return String(value).replace(/[\ud800-\udfff]/gu, "\ufffd");
  }

  function percentEncode(character) {
    return Array.from(__utf8Bytes(character), function (byte) { return "%" + byte.toString(16).toUpperCase().padStart(2, "0"); }).join("");
  }

  // URL Standard §1.3 "percent-decode": a "%" without two hexadecimal digits stays as it is.
  function percentDecode(input) {
    if (input.indexOf("%") === -1) return input;
    var bytes = __utf8Bytes(input), written = 0;
    for (var i = 0; i < bytes.length; i++) {
      var digits = bytes[i] === 37 ? String.fromCharCode(bytes[i + 1], bytes[i + 2]) : "";
      var isEscape = /^[0-9a-f]{2}$/i.test(digits);
      bytes[written++] = isEscape ? parseInt(digits, 16) : bytes[i];
      if (isEscape) i += 2;
    }
    return new __TextDecoder("utf-8", { ignoreBOM: true }).decode(bytes.subarray(0, written));
  }

  function encode(value) {
    return value.replace(/[^A-Za-z0-9*._-]/gu, function (character) { return character === " " ? "+" : percentEncode(character); });
  }

  return {
    text: text,
    percentEncode: percentEncode,

    // URL Standard §5.1
    parse: function (input) {
      return input.split("&").filter(function (part) { return part !== ""; }).map(function (part) {
        var equals = part.indexOf("=");
        var pair = equals === -1 ? [part, ""] : [part.slice(0, equals), part.slice(equals + 1)];
        return pair.map(function (side) { return percentDecode(side.replace(/\+/g, " ")); });
      });
    },

    // URL Standard §5.2
    serialize: function (list) {
      return list.map(function (pair) { return encode(pair[0]) + "=" + encode(pair[1]); }).join("&");
    },
  };
})();

// MARK: - State

var __searchParams = (function () {
  var states = new WeakMap();
  var walks = new WeakMap();

  function isObject(value) {
    return Object(value) === value;
  }

  function pairOf(item) {
    var pair = isObject(item) && typeof item[Symbol.iterator] === "function" ? Array.from(item, __forms.text) : [];
    if (pair.length !== 2) throw new TypeError("Each item needs a name and a value");
    return pair;
  }

  function pairsOfRecord(record) {
    var pairs = new Map();
    Reflect.ownKeys(record).forEach(function (key) {
      if (!Object.prototype.propertyIsEnumerable.call(record, key)) return;
      if (typeof key === "symbol") throw new TypeError("A name cannot be a symbol");
      pairs.set(__forms.text(key), __forms.text(record[key]));
    });
    return Array.from(pairs);
  }

  // URL Standard §6.2 "initialize"
  function listOf(init) {
    if (init === undefined) return [];
    if (!isObject(init)) return __forms.parse(__forms.text(init).replace(/^\?/, ""));
    return typeof init[Symbol.iterator] === "function" ? Array.from(init, pairOf) : pairsOfRecord(init);
  }

  // Web IDL §3.7.10.2: what is added on the way is visited too.
  var iteratorPrototype = Object.create(Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]())), {
    next: {
      configurable: true, enumerable: true, writable: true,
      value: function next() {
        var walk = walks.get(this);
        if (!walk) throw new TypeError("Not a URLSearchParams Iterator");
        var pair = walk.state.list[walk.index++];
        return { value: pair && walk.pick(pair), done: !pair };
      },
    },
  });
  Object.defineProperty(iteratorPrototype, Symbol.toStringTag, { configurable: true, value: "URLSearchParams Iterator" });

  function stateOf(params) {
    var state = states.get(params);
    if (!state) throw new TypeError("Not a URLSearchParams");
    return state;
  }

  return {
    has: function (value) { return states.has(value); },
    stateOf: stateOf,
    open: function (params, init) { states.set(params, { list: listOf(init), onChange: null }); },

    change: function (params, list) {
      var state = stateOf(params);
      state.list = list;
      if (state.onChange) state.onChange(__forms.serialize(list));
    },

    walk: function (params, pick) {
      var iterator = Object.create(iteratorPrototype);
      walks.set(iterator, { state: stateOf(params), index: 0, pick: pick });
      return iterator;
    },
  };
})();

// MARK: - URLSearchParams

// URL Standard §6.2
__exposeClass(class URLSearchParams {
  constructor(init) {
    __searchParams.open(this, init);
  }

  get size() { return __searchParams.stateOf(this).list.length; }
  get [Symbol.toStringTag]() { return "URLSearchParams"; }

  append(name, value) {
    var list = __searchParams.stateOf(this).list;
    __needArguments(arguments, 2);
    __searchParams.change(this, list.concat([[__forms.text(name), __forms.text(value)]]));
  }

  delete(name, value) {
    var list = __searchParams.stateOf(this).list;
    __needArguments(arguments, 1);
    var matches = __matchesPair(name, value);
    __searchParams.change(this, list.filter(function (pair) { return !matches(pair); }));
  }

  get(name) {
    var list = __searchParams.stateOf(this).list;
    __needArguments(arguments, 1);
    var found = list.find(__matchesPair(name));
    return found ? found[1] : null;
  }

  getAll(name) {
    var list = __searchParams.stateOf(this).list;
    __needArguments(arguments, 1);
    return list.filter(__matchesPair(name)).map(function (pair) { return pair[1]; });
  }

  has(name, value) {
    var list = __searchParams.stateOf(this).list;
    __needArguments(arguments, 1);
    return list.some(__matchesPair(name, value));
  }

  set(name, value) {
    var list = __searchParams.stateOf(this).list;
    __needArguments(arguments, 2);
    var matches = __matchesPair(name), pair = [__forms.text(name), __forms.text(value)];
    var first = list.findIndex(matches);
    if (first === -1) return __searchParams.change(this, list.concat([pair]));
    __searchParams.change(this, list.map(function (old, index) { return index === first ? pair : old; }).filter(function (item) {
      return item === pair || !matches(item);
    }));
  }

  sort() {
    var list = __searchParams.stateOf(this).list;
    __searchParams.change(this, list.slice().sort(function (a, b) { return a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0; }));
  }

  forEach(callback, self) {
    var state = __searchParams.stateOf(this);
    if (typeof callback !== "function") throw new TypeError("The callback is not a function");
    for (var i = 0; i < state.list.length; i++) callback.call(self, state.list[i][1], state.list[i][0], this);
  }

  entries() { return __searchParams.walk(this, function (pair) { return pair.slice(); }); }
  keys() { return __searchParams.walk(this, function (pair) { return pair[0]; }); }
  values() { return __searchParams.walk(this, function (pair) { return pair[1]; }); }
  toString() { return __forms.serialize(__searchParams.stateOf(this).list); }
});

var __URLSearchParams = URLSearchParams;

Object.defineProperty(URLSearchParams.prototype, Symbol.iterator, { configurable: true, writable: true, value: URLSearchParams.prototype.entries });

function __matchesPair(name, value) {
  name = __forms.text(name);
  if (value !== undefined) value = __forms.text(value);
  return function (pair) { return pair[0] === name && (value === undefined || pair[1] === value); };
}
