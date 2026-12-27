// MARK: - Response states

var __fetchResponses = (function () {
  var states = new WeakMap();
  var withoutBody = [101, 103, 204, 205, 304];

  function stateOf(response) {
    var state = states.get(response);
    if (!state) throw new TypeError("Not a Response");
    return state;
  }

  function hold(response, state, body) {
    states.set(response, state);
    __bodies.open(response, body, state.headers);
    return response;
  }

  function make(state, body) {
    return hold(Object.create(Response.prototype), state, body);
  }

  // Fetch §5.5 "initialize a response"
  function open(response, content, init) {
    init = __streams.dictionary(init);
    var status = init.status === undefined ? 200 : Number(init.status) & 0xffff;
    if (status < 200 || status > 599) throw new RangeError("The status must be between 200 and 599");
    var text = init.statusText === undefined ? "" : String(init.statusText);
    if (!/^[\t\x20-\x7e\x80-\xff]*$/.test(text)) throw new TypeError("The status text is not valid");
    var headers = __headerLists.make("response", init.headers);
    if (content && withoutBody.indexOf(status) !== -1) throw new TypeError("An answer with the status " + status + " has no body");
    if (content && content.type && !headers.has("Content-Type")) headers.append("Content-Type", content.type);
    return hold(response, { type: "default", url: "", redirected: false, status: status, statusText: text, headers: headers }, content && content.body);
  }

  function headersFrom(lines) {
    var headers = __headerLists.make("response", lines.split("\r\n").filter(Boolean).map(function (line) {
      var colon = line.indexOf(": ");
      return [line.slice(0, colon), line.slice(colon + 2)];
    }));
    __headerLists.stateOf(headers).guard = "immutable";
    return headers;
  }

  return {
    stateOf: stateOf, open: open,

    error: function () {
      return make({ type: "error", url: "", redirected: false, status: 0, statusText: "", headers: headersFrom("") }, null);
    },

    // Fetch §4.1 "main fetch": the answer to a HEAD request and some statuses have no body.
    arrived: function (answer, method) {
      var status = Number(answer.status), isHidden = answer.type === "opaque" || answer.type === "opaqueredirect";
      var hasNoBody = isHidden || method === "HEAD" || withoutBody.indexOf(status) !== -1;
      return make({
        type: answer.type, url: answer.type === "opaque" ? "" : answer.url, redirected: !isHidden && answer.redirected !== "", status: status, statusText: "", headers: headersFrom(answer.headers),
      }, hasNoBody ? null : __bodies.ofBytes(__structured.textBytes(answer.bytes)));
    },

    clone: function (response) {
      var old = stateOf(response), body = __bodies.clone(response);
      var headers = __headerLists.make("none", old.headers);
      __headerLists.stateOf(headers).guard = __headerLists.stateOf(old.headers).guard;
      return make(Object.assign({}, old, { headers: headers }), body);
    },
  };
})();

// MARK: - Response

// Fetch §5.5
__exposeClass(class Response {
  constructor(body, init) {
    __fetchResponses.open(this, body === undefined || body === null ? null : __bodies.extract(body), init);
  }

  static error() { return __fetchResponses.error(); }

  static redirect(address, status) {
    __needArguments(arguments, 1);
    var target = _parseURL(String(address), _baseURL()).href;
    if (target === undefined) throw new TypeError("The address '" + address + "' is not valid");
    status = status === undefined ? 302 : Number(status);
    if ([301, 302, 303, 307, 308].indexOf(status) === -1) throw new RangeError(status + " is not the status of a redirect");
    var response = new Response(null, { status: status, headers: { Location: target } });
    __headerLists.stateOf(response.headers).guard = "immutable";
    return response;
  }

  static json(data, init) {
    __needArguments(arguments, 1);
    var text = JSON.stringify(data);
    if (text === undefined) throw new TypeError("The value cannot be written as JSON");
    return __fetchResponses.open(Object.create(Response.prototype), { body: __bodies.ofBytes(__utf8Bytes(text)), type: "application/json" }, init);
  }

  get ok() {
    var status = __fetchResponses.stateOf(this).status;
    return status >= 200 && status <= 299;
  }

  get [Symbol.toStringTag]() { return "Response"; }

  clone() { return __fetchResponses.clone(this); }
});

["type", "url", "redirected", "status", "statusText", "headers"].forEach(function (name) {
  Object.defineProperty(Response.prototype, name, { configurable: true, enumerable: true, get: function () { return __fetchResponses.stateOf(this)[name]; } });
});

__bodies.mixInto(Response);
