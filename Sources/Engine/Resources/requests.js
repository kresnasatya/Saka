// MARK: - XMLHttpRequest

var __requests = { __proto__: null };
var __requestCounter = 0;
var __requestStates = new WeakMap();

function __requestState(request) {
  var state = __requestStates.get(request);
  if (!state) throw new TypeError("Not an XMLHttpRequest");
  return state;
}

function XMLHttpRequest() {
  __requestStates.set(this, {
    readyState: 0, id: 0, timer: 0, isAsync: true, isSent: false, method: "", url: "", headers: [],
    responseType: "", response: null, parsed: undefined,
  });
}

__exposeClass(XMLHttpRequest);
Object.setPrototypeOf(XMLHttpRequest.prototype, EventTarget.prototype);

// XMLHttpRequest §3.4
["UNSENT", "OPENED", "HEADERS_RECEIVED", "LOADING", "DONE"].forEach(function (name, value) {
  Object.defineProperty(XMLHttpRequest, name, { value: value, enumerable: true });
  Object.defineProperty(XMLHttpRequest.prototype, name, { value: value, enumerable: true });
});

// XMLHttpRequest §3.3
__defineHandlers(XMLHttpRequest.prototype, ["readystatechange", "loadstart", "progress", "load", "error", "abort", "timeout", "loadend"]);

XMLHttpRequest.prototype.timeout = 0;
XMLHttpRequest.prototype.withCredentials = false;

function __fireRequestEvent(request, type) {
  var response = __requestState(request).response;
  __fire(request, type === "readystatechange" ? new Event(type) : new ProgressEvent(type, { loaded: response ? response.body.length : 0 }));
}

function __setRequestState(request, value) {
  __requestState(request).readyState = value;
  __fireRequestEvent(request, "readystatechange");
}

function __stopRequest(state) {
  if (!state.id) return;
  delete __requests[state.id];
  delete __timers[state.timer];
  _requestCancel(state.id);
  state.id = 0;
  state.isSent = false;
}

// XMLHttpRequest §3.5.6 "request error steps"
function __failRequest(request, type) {
  var state = __requestState(request);
  __stopRequest(state);
  state.response = null;
  __setRequestState(request, 4);
  __fireRequestEvent(request, type);
  __fireRequestEvent(request, "loadend");
}

function __finishRequest(id, response) {
  var request = __requests[id];
  if (!request) return;
  if (typeof request === "function") return request(response);
  if (response.status === undefined) return __failRequest(request, "error");

  var state = __requestState(request);
  state.response = response;
  __setRequestState(request, 2);
  if (state.id !== id) return;
  __setRequestState(request, 3);
  if (state.id !== id) return;
  __fireRequestEvent(request, "progress");
  if (state.id !== id) return;
  __stopRequest(state);
  ["readystatechange", "load", "loadend"].forEach(function (type) {
    if (type === "readystatechange") state.readyState = 4;
    if (state.response === response) __fireRequestEvent(request, type);
  });
}

XMLHttpRequest.prototype.open = function open(method, url, is_async) {
  __needArguments(arguments, 2);
  var state = __requestState(this);
  var checked = _requestMethod(String(method));
  if (checked.error) throw __domException(checked.error, "The method cannot be used.");
  var address = _parseURL(String(url), _baseURL()).href;
  if (address === undefined) throw __domException("SyntaxError", "The address is not valid.");

  __stopRequest(state);
  state.method = checked.method;
  state.url = address;
  state.isAsync = arguments.length < 3 || !!is_async;
  state.headers = [];
  state.response = null;
  state.parsed = undefined;
  if (state.readyState !== 1) __setRequestState(this, 1);
};

XMLHttpRequest.prototype.setRequestHeader = function setRequestHeader(name, value) {
  __needArguments(arguments, 2);
  var state = __requestState(this);
  if (state.readyState !== 1 || state.isSent) throw __domException("InvalidStateError", "The request is not open.");
  name = String(name);
  value = String(value).replace(/^[\t\n\r ]+|[\t\n\r ]+$/g, "");
  if (!_isRequestHeader(name, value)) throw __domException("SyntaxError", "The header is not valid.");
  state.headers.push([name, value]);
};

// Fetch §5.2 "extract a body"
function __requestBody(body) {
  if (__blobs.has(body)) {
    var state = __blobs.check(body);
    return { type: state.type, bytes: state.bytes };
  }
  if (__formData.has(body)) return __multipart.encode(__formData.listOf(body));
  if (__searchParams.has(body)) return { type: "application/x-www-form-urlencoded;charset=UTF-8", text: String(body) };
  if (ArrayBuffer.isView(body) || __structured.isBuffer(body)) return { type: "", bytes: __bytesOf(body) };
  return { type: "text/plain;charset=UTF-8", text: String(body) };
}

function __addRequestBody(id, state, body) {
  var hasType = state.headers.some(function (header) { return header[0].toLowerCase() === "content-type"; });
  if (!hasType && body.type) _requestHeader(id, "Content-Type", body.type);
  if (body.bytes) _requestBytes(id, __structured.bytesText(body.bytes));
  else _requestText(id, body.text);
}

XMLHttpRequest.prototype.send = function send(body) {
  var state = __requestState(this);
  if (state.readyState !== 1 || state.isSent) throw __domException("InvalidStateError", "The request is not open.");
  var isEmpty = body === undefined || body === null || state.method === "GET" || state.method === "HEAD";
  var content = isEmpty ? null : __requestBody(body);
  var id = ++__requestCounter;
  _requestOpen(id, state.method, state.url);
  state.headers.forEach(function (header) { _requestHeader(id, header[0], header[1]); });
  if (content) __addRequestBody(id, state, content);

  if (!state.isAsync) {
    var response = _requestSendSync(id, !!this.withCredentials);
    state.readyState = 4;
    if (response.status === undefined) throw __domException("NetworkError", "The request failed.");
    state.response = response;
    ["readystatechange", "load", "loadend"].forEach(__fireRequestEvent.bind(null, this));
    return;
  }

  state.id = id;
  state.isSent = true;
  __requests[id] = this;
  __fireRequestEvent(this, "loadstart");
  if (state.id !== id) return;
  _requestSend(id, !!this.withCredentials);
  if (this.timeout > 0) {
    var request = this;
    state.timer = __addTimer(function () { __failRequest(request, "timeout"); }, []);
    __setTimeout(state.timer, Number(this.timeout));
  }
};

XMLHttpRequest.prototype.abort = function abort() {
  var state = __requestState(this);
  if (state.isSent) __failRequest(this, "abort");
  if (state.readyState === 4) {
    state.readyState = 0;
    state.response = null;
  }
};

XMLHttpRequest.prototype.getAllResponseHeaders = function getAllResponseHeaders() {
  var response = __requestState(this).response;
  return response ? response.headers : "";
};

XMLHttpRequest.prototype.getResponseHeader = function getResponseHeader(name) {
  var start = String(name).toLowerCase() + ": ";
  var line = this.getAllResponseHeaders().split("\r\n").find(function (line) { return line.startsWith(start); });
  return line === undefined ? null : line.slice(start.length);
};

function __requestGetter(name, read) {
  Object.defineProperty(XMLHttpRequest.prototype, name, {
    configurable: true,
    enumerable: true,
    get: function () { return read(__requestState(this)); },
  });
}

function __requestText(state) {
  return state.response && state.readyState >= 3 ? state.response.body : "";
}

__requestGetter("readyState", function (state) { return state.readyState; });
__requestGetter("status", function (state) { return state.response ? Number(state.response.status) : 0; });
__requestGetter("statusText", function () { return ""; });
__requestGetter("responseURL", function (state) { return state.response ? state.response.url : ""; });
__requestGetter("responseText", function (state) {
  if (state.responseType === "json") throw __domException("InvalidStateError", "The response is not text.");
  return __requestText(state);
});

// XMLHttpRequest §3.6.9: JSON that cannot be read gives null.
__requestGetter("response", function (state) {
  if (state.responseType !== "json") return __requestText(state);
  if (state.readyState !== 4 || !state.response) return null;
  if (state.parsed === undefined) {
    try {
      state.parsed = JSON.parse(state.response.body);
    } catch (error) {
      state.parsed = null;
    }
  }
  return state.parsed;
});

// Web IDL §3.7.6: a value that is not one of the enumeration's is ignored. Saka treats the types
// it cannot give, such as "arraybuffer", the same way, so a page can see they are missing.
Object.defineProperty(XMLHttpRequest.prototype, "responseType", {
  configurable: true,
  enumerable: true,
  get: function () { return __requestState(this).responseType; },
  set: function (value) {
    var state = __requestState(this);
    if (state.readyState >= 3) throw __domException("InvalidStateError", "The response has already started.");
    if (["", "text", "json"].indexOf(String(value)) !== -1) state.responseType = String(value);
  },
});
