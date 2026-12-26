// MARK: - URL state

var __urls = (function () {
  var states = new WeakMap();

  // URL Standard §1.3: the characters each part of an address cannot hold. Everything outside of
  // printable ASCII is encoded too.
  var unsafe = {
    path: /[^\x21-\x7e]|["#<>?^`{}]/gu, opaquePath: /[^\x20-\x7e]/gu, query: /[^\x21-\x7e]|["#<>']/gu, fragment: /[^\x21-\x7e]|["<>`]/gu,
  };

  function encode(text, part) {
    return __forms.text(text).replace(/[\t\n\r]/g, "").replace(unsafe[part], __forms.percentEncode);
  }

  function cut(text, mark) {
    var at = text.indexOf(mark);
    return at === -1 ? [text, null] : [text.slice(0, at), text.slice(at + 1)];
  }

  function parse(address, base) {
    var parts = _parseURL(String(address), base === undefined ? "" : String(base));
    if (parts.href === undefined) return null;
    var isOpaque = !/^(https?|file):$/.test(parts.protocol);
    var beforeFragment = cut(parts.href, "#"), beforeQuery = cut(beforeFragment[0], "?");
    var path = beforeQuery[0].slice(parts.protocol.length + (isOpaque ? 0 : 2 + parts.host.length));
    return {
      protocol: parts.protocol, host: parts.host, hostname: parts.hostname, port: parts.port, origin: parts.origin, isOpaque: isOpaque,
      pathname: encode(path, isOpaque ? "opaquePath" : "path"),
      query: beforeQuery[1] === null ? null : encode(beforeQuery[1], "query"),
      fragment: beforeFragment[1] === null ? null : encode(beforeFragment[1], "fragment"),
    };
  }

  function serialize(state) {
    return state.protocol + (state.isOpaque ? "" : "//" + state.host) + state.pathname + (state.query === null ? "" : "?" + state.query)
      + (state.fragment === null ? "" : "#" + state.fragment);
  }

  function stateOf(url) {
    var state = states.get(url);
    if (!state) throw new TypeError("Not a URL");
    return state;
  }

  function refreshParams(state) {
    if (state.params) __searchParams.stateOf(state.params).list = __forms.parse(state.query || "");
  }

  // Only a web address has a host that can be changed.
  function changeHost(state, protocol, hostname, port) {
    if (!/^https?:$/.test(state.protocol)) return;
    var changed = parse(protocol + "//" + hostname + (port === "" ? "" : ":" + port) + "/");
    if (!changed) return;
    ["protocol", "host", "hostname", "port", "origin"].forEach(function (name) { state[name] = changed[name]; });
  }

  // URL Standard §4.4 "host state"
  function setHost(state, value, takesPort) {
    var found = /^(\[[^\]]*\]|[^:\/?#\\]*)(?::(\d*))?/.exec(String(value).replace(/[\t\n\r]/g, ""));
    var hasPort = found[2] !== undefined;
    if (found[1] === "" || /[\s%<>@^|]/.test(found[1]) || (hasPort && !takesPort) || Number(found[2]) > 65535) return;
    changeHost(state, state.protocol, found[1], found[2] || state.port);
  }

  return {
    parse: parse,
    serialize: serialize,
    stateOf: stateOf,
    open: function (url, state) { states.set(url, state); },

    setHref: function (state, value) {
      var parsed = parse(value);
      if (!parsed) throw new TypeError("Invalid URL: " + value);
      Object.assign(state, parsed);
      refreshParams(state);
    },

    // URL Standard §6.1 "protocol": a web address stays one.
    setProtocol: function (state, value) {
      var protocol = cut(String(value), ":")[0].toLowerCase() + ":";
      if (/^https?:$/.test(protocol)) changeHost(state, protocol, state.hostname, state.port);
    },

    setHost: setHost,

    setPort: function (state, value) {
      value = String(value);
      var digits = /^\d*/.exec(value)[0];
      if ((digits === "" && value !== "") || Number(digits) > 65535) return;
      changeHost(state, state.protocol, state.hostname, digits);
    },

    setPathname: function (state, value) {
      if (!state.isOpaque) state.pathname = encode(String(value).replace(/^[\/\\]?/, "/"), "path");
    },

    setSearch: function (state, value) {
      value = String(value);
      state.query = value === "" ? null : encode(value.replace(/^\?/, ""), "query");
      refreshParams(state);
    },

    setHash: function (state, value) {
      value = String(value);
      state.fragment = value === "" ? null : encode(value.replace(/^#/, ""), "fragment");
    },

    params: function (state) {
      if (!state.params) {
        state.params = new __URLSearchParams(state.query === null ? undefined : "?" + state.query);
        __searchParams.stateOf(state.params).onChange = function (text) { state.query = text === "" ? null : text; };
      }
      return state.params;
    },
  };
})();

// MARK: - URL

// URL Standard §6.1
__exposeClass(class URL {
  constructor(url, base) {
    __needArguments(arguments, 1);
    var state = __urls.parse(url, base);
    if (!state) throw new TypeError("Invalid URL: " + url);
    __urls.open(this, state);
  }

  static canParse(url, base) {
    __needArguments(arguments, 1);
    return __urls.parse(url, base) !== null;
  }

  static parse(url, base) {
    __needArguments(arguments, 1);
    return __urls.parse(url, base) && new __URL(url, base);
  }

  toString() { return this.href; }
  toJSON() { return this.href; }
  get [Symbol.toStringTag]() { return "URL"; }
});

var __URL = URL;

(function () {
  function define(name, get, set) {
    Object.defineProperty(URL.prototype, name, {
      configurable: true,
      enumerable: true,
      get: function () { return get(__urls.stateOf(this)); },
      set: set && function (value) { set(__urls.stateOf(this), value); },
    });
  }

  function part(name) {
    return function (state) { return state[name]; };
  }

  define("href", __urls.serialize, __urls.setHref);
  define("origin", part("origin"));
  define("protocol", part("protocol"), __urls.setProtocol);
  define("host", part("host"), function (state, value) { __urls.setHost(state, value, true); });
  define("hostname", part("hostname"), function (state, value) { __urls.setHost(state, value, false); });
  define("port", part("port"), __urls.setPort);
  define("pathname", part("pathname"), __urls.setPathname);
  define("search", function (state) { return state.query ? "?" + state.query : ""; }, __urls.setSearch);
  define("searchParams", __urls.params);
  define("hash", function (state) { return state.fragment ? "#" + state.fragment : ""; }, __urls.setHash);
})();
