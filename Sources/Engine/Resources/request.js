// MARK: - Request states

var __fetchRequests = (function () {
  var states = new WeakMap();

  // Web IDL §3.2.18: a value that is not one of the enumeration's is a TypeError.
  function choice(init, name, values, old) {
    if (init[name] === undefined) return old;
    var value = String(init[name]);
    if (values.indexOf(value) === -1) throw new TypeError("'" + value + "' is not a value for '" + name + "'");
    return value;
  }

  function addressOf(input) {
    input = String(input);
    var address = _parseURL(input, _baseURL()).href;
    if (address === undefined) throw new TypeError("The address '" + input + "' is not valid");
    if (/^\s*[a-z][-+.a-z0-9]*:\/\/[^/?#]*@/i.test(input)) throw new TypeError("The address holds a name or a password");
    return address;
  }

  // Fetch §5.4, "referrer" in the steps of the constructor
  function referrerOf(value) {
    value = String(value);
    if (value === "") return "";
    var address = _parseURL(value, _baseURL()).href;
    if (address === undefined) throw new TypeError("The referrer is not a valid address");
    return address === "about:client" || new __URL(address).origin !== __location.origin ? "about:client" : address;
  }

  function methodOf(name) {
    var checked = _requestMethod(String(name));
    if (checked.error) throw new TypeError("The method '" + name + "' cannot be used");
    return checked.method;
  }

  function stateOf(request) {
    var state = states.get(request);
    if (!state) throw new TypeError("Not a Request");
    return state;
  }

  function first() {
    return {
      method: "GET", mode: "cors", credentials: "same-origin", cache: "default", redirect: "follow", referrer: "about:client", referrerPolicy: "", integrity: "",
      keepalive: false, signal: null,
    };
  }

  function read(state, init) {
    if (Object.keys(init).length > 0) {
      state.referrer = "about:client";
      state.referrerPolicy = "";
    }
    if (init.window !== undefined && init.window !== null) throw new TypeError("The window can only be null");
    if (init.referrer !== undefined) state.referrer = referrerOf(init.referrer);
    state.referrerPolicy = choice(init, "referrerPolicy", ["", "no-referrer", "no-referrer-when-downgrade", "same-origin", "origin", "strict-origin", "origin-when-cross-origin",
      "strict-origin-when-cross-origin", "unsafe-url"], state.referrerPolicy);
    state.mode = choice(init, "mode", ["cors", "no-cors", "same-origin"], state.mode);
    state.credentials = choice(init, "credentials", ["omit", "same-origin", "include"], state.credentials);
    state.cache = choice(init, "cache", ["default", "no-store", "reload", "no-cache", "force-cache", "only-if-cached"], state.cache);
    if (state.cache === "only-if-cached" && state.mode !== "same-origin") throw new TypeError("'only-if-cached' needs the mode 'same-origin'");
    state.redirect = choice(init, "redirect", ["follow", "error", "manual"], state.redirect);
    if (init.integrity !== undefined) state.integrity = String(init.integrity);
    if (init.keepalive !== undefined) state.keepalive = !!init.keepalive;
    if (init.method !== undefined) state.method = methodOf(init.method);
    if (init.signal !== undefined) state.signal = init.signal;
    choice(init, "priority", ["high", "low", "auto"]);
    choice(init, "duplex", ["half"]);
    if (state.mode === "no-cors" && ["GET", "HEAD", "POST"].indexOf(state.method) === -1) throw new TypeError("The mode 'no-cors' does not allow this method");
  }

  function signalOf(signal) {
    if (signal !== null) __aborts.state(signal);
    return __aborts.any(signal === null ? [] : [signal]);
  }

  return {
    stateOf: stateOf,

    // Fetch §5.4, the constructor
    open: function (request, input, init) {
      init = __streams.dictionary(init);
      var old = Object(input) === input ? states.get(input) : undefined;
      var state = Object.assign(first(), old || { url: addressOf(input) });
      read(state, init);
      state.signal = signalOf(state.signal);
      var guard = state.mode === "no-cors" ? "request-no-cors" : "request";
      state.headers = __headerLists.make(guard, init.headers !== undefined ? init.headers : old ? old.headers : undefined);

      var hasBody = init.body !== undefined && init.body !== null;
      if ((hasBody || old && __bodies.bodyOf(input) !== null) && (state.method === "GET" || state.method === "HEAD")) throw new TypeError("A " + state.method + " request has no body");
      var content = hasBody ? __bodies.extract(init.body) : null;
      if (content && content.body.stream && init.duplex === undefined) throw new TypeError("A stream needs the option 'duplex'");
      if (content && content.type && !state.headers.has("Content-Type")) state.headers.append("Content-Type", content.type);
      var body = content ? content.body : old ? __bodies.take(input) : null;
      states.set(request, state);
      __bodies.open(request, body, state.headers);
    },

    clone: function (request) {
      var state = Object.assign({}, stateOf(request)), body = __bodies.clone(request);
      state.signal = signalOf(state.signal);
      state.headers = __headerLists.make(__headerLists.stateOf(state.headers).guard, state.headers);
      var made = Object.create(Request.prototype);
      states.set(made, state);
      __bodies.open(made, body, state.headers);
      return made;
    },
  };
})();

// MARK: - Request

// Fetch §5.4
__exposeClass(class Request {
  constructor(input, init) {
    __needArguments(arguments, 1);
    __fetchRequests.open(this, input, init);
  }

  get destination() { return __fetchRequests.stateOf(this) && ""; }
  get duplex() { return __fetchRequests.stateOf(this) && "half"; }
  get isReloadNavigation() { return !__fetchRequests.stateOf(this); }
  get isHistoryNavigation() { return !__fetchRequests.stateOf(this); }
  get [Symbol.toStringTag]() { return "Request"; }

  clone() { return __fetchRequests.clone(this); }
});

["method", "url", "headers", "referrer", "referrerPolicy", "mode", "credentials", "cache", "redirect", "integrity", "keepalive", "signal"].forEach(function (name) {
  Object.defineProperty(Request.prototype, name, { configurable: true, enumerable: true, get: function () { return __fetchRequests.stateOf(this)[name]; } });
});

__bodies.mixInto(Request);
