var __globalThis = this;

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

// Console Standard §2.1: a call without arguments prints nothing.
function __consoleMethod(prefix) {
  return function () {
    if (arguments.length === 0) return;
    _log(prefix + Array.prototype.map.call(arguments, __consoleText).join(" "));
  };
}

console = {
  log: __consoleMethod(""),
  warn: __consoleMethod("[warn] "),
  error: __consoleMethod("[error] "),
};

document = {
  querySelectorAll: function (s) {
    var handles = _querySelectorAll(s);
    return handles.map(function (h) {
      return __nodes.get(h);
    });
  },
  getElementById: function (id) {
    return __nodeOrNull(_elementByID(String(id)));
  },
  getElementsByTagName: function (name) {
    return _documentElementsByTagName(String(name)).map(function (h) {
      return __nodes.get(h);
    });
  },
  createElement: function (tag) {
    var handle = _createElement(tag);
    return __nodes.get(handle);
  },
};

Object.setPrototypeOf(document, EventTarget.prototype);
__defineHandlers(document, __pageHandlers.concat("readystatechange"));

var __readyState = "loading";

Object.defineProperty(document, "readyState", {
  configurable: true,
  enumerable: true,
  get: function () {
    return __readyState;
  },
});

// HTML §3.1.5 "update the current document readiness"
function __setReadyState(state) {
  __readyState = state;
  __fire(document, new Event("readystatechange"));
}

// HTML §7.3.2.1 "create a new browsing context and document": the first about:blank page is ready
// from the start and sends no events of its own.
function __openBlankDocument() {
  __readyState = "complete";
}

// HTML §13.2.7 "the end": the page is interactive once its scripts have run.
function __finishParsing() {
  __setReadyState("interactive");
  __fire(document, new Event("DOMContentLoaded", { bubbles: true }));
}

// HTML §13.2.7 "the end": the load event is sent to the window but names the document as target.
function __finishLoading() {
  __setReadyState("complete");
  __fire(window, new Event("load"), document);
}

Object.defineProperty(document, "cookie", {
  get: function () {
    return _getCookie();
  },
  set: function (s) {
    _setCookie(s.toString());
  },
});

Object.defineProperty(document, "currentScript", {
  get: function () {
    return __nodeOrNull(_currentScript());
  },
});

Object.defineProperty(document, "scripts", {
  get: function () {
    return document.querySelectorAll("script");
  },
});

Object.defineProperty(document, "documentElement", {
  get: function () {
    return __nodeOrNull(_documentElement());
  },
});

// HTML §3.1.7: the head and body are looked for only among the children of the html element.
Object.defineProperty(document, "head", {
  get: function () {
    return __nodeOrNull(_documentHead());
  },
});

Object.defineProperty(document, "body", {
  get: function () {
    return __nodeOrNull(_documentBody());
  },
});

document.querySelector = function (selectors) {
  return document.querySelectorAll(selectors)[0] || null;
};

// DOM §1.4 "valid element local name"
function __isElementName(name) {
  return /^(?:[A-Za-z][^\t\n\f\r \0\/>]*|[:_\u0080-\uffff][-.:\w\u0080-\uffff]*)$/.test(name);
}

// DOM §4.5 "createElementNS": the prefix and namespace are checked, but Saka's elements only
// keep the local name.
document.createElementNS = function (namespace, qualifiedName) {
  __needArguments(arguments, 2);
  var name = String(qualifiedName);
  var colon = name.indexOf(":");
  var localName = name.slice(colon + 1);
  if (colon === 0 || !__isElementName(localName)) {
    throw __domException("InvalidCharacterError", "The name is not a valid element name.");
  }
  if (colon !== -1 && (namespace === null || namespace === undefined || namespace === "")) {
    throw __domException("NamespaceError", "A prefix needs a namespace.");
  }
  return document.createElement(localName);
};

Object.setPrototypeOf(Node.prototype, EventTarget.prototype);
__defineHandlers(Node.prototype, __pageHandlers);

Node.prototype.getAttribute = function (attr) {
  return _getAttribute(this.handle, attr);
};

// DOM §4.5 "adopt": Saka cannot move a node between documents yet. A number means another node in
// another document, so a node from there is refused.
function __handleOf(node) {
  if (node instanceof Node) return node.handle;
  if (node && typeof node === "object" && "handle" in node) {
    throw __domException("NotSupportedError", "Saka cannot move a node to another document yet.");
  }
  throw new TypeError("The argument is not a Node");
}

Node.prototype.appendChild = function (child) {
  var handle = __handleOf(child);
  __nodes.pin(this);
  __nodes.pin(child);
  _appendChild(this.handle, handle);
  return child;
};

Node.prototype.getElementsByTagName = function (name) {
  return _getElementsByTagName(this.handle, String(name)).map(function (h) {
    return __nodes.get(h);
  });
};

Node.prototype.querySelectorAll = function (selectors) {
  return _querySelectorAllInside(this.handle, String(selectors)).map(function (h) {
    return __nodes.get(h);
  });
};

Node.prototype.querySelector = function (selectors) {
  return this.querySelectorAll(selectors)[0] || null;
};

Node.prototype.insertBefore = function (child, ref) {
  if (ref === null || ref === undefined) return this.appendChild(child);
  var handle = __handleOf(child);
  var next = __handleOf(ref);
  __nodes.pin(this);
  __nodes.pin(child);
  _insertBefore(this.handle, handle, next);
  return child;
};

Node.prototype.removeChild = function (child) {
  // DOM §4.2.3 "pre-remove"
  if (_removeChild(this.handle, __handleOf(child)) === -1) {
    throw __domException("NotFoundError", "The node is not a child of this node.");
  }
  return child;
};

Node.prototype.remove = function () {
  var parent = this.parentNode;
  if (parent) parent.removeChild(this);
};

Node.prototype.replaceChildren = function () {
  var handles = [];
  for (var i = 0; i < arguments.length; i++) {
    handles.push(__handleOf(arguments[i]));
  }

  __nodes.pin(this);
  for (var j = 0; j < arguments.length; j++) __nodes.pin(arguments[j]);
  _replaceChildren(this.handle, handles);
}

Node.prototype.setAttribute = function (attr, value) {
  _setAttribute(this.handle, attr, value.toString());
};

Node.prototype.hasAttribute = function (attr) {
  return _hasAttribute(this.handle, attr);
};

// DOM §4.9 "get an attribute by name": an HTML element looks the name up in lowercase.
Node.prototype.removeAttribute = function (attr) {
  _removeAttribute(this.handle, String(attr).toLowerCase());
};

function DOMStringMap() {
  throw new TypeError("Illegal constructor");
}

function __dataAttribute(name) {
  return "data-" + name.replace(/[A-Z]/g, function (letter) {
    return "-" + letter.toLowerCase();
  });
}

// HTML §3.2.6.6: data-user-id on the element is dataset.userId.
Object.defineProperty(Node.prototype, "dataset", {
  get: function () {
    var element = this;
    if (element.nodeType !== 1) return undefined;
    return __namedProperties(Object.create(DOMStringMap.prototype), {
      hidesBuiltIns: true,
      read: function (name) {
        var attr = __dataAttribute(name);
        return !/-[a-z]/.test(name) && element.hasAttribute(attr) ? element.getAttribute(attr) : null;
      },
      write: function (name, value) {
        if (/-[a-z]/.test(name)) {
          throw __domException("SyntaxError", "'" + name + "' has a hyphen before a lowercase letter.");
        }
        // DOM §1.4 "valid attribute local name"
        if (/[\t\n\f\r \u0000\/=>]/.test(name)) {
          throw __domException("InvalidCharacterError", "'" + name + "' cannot be part of an attribute name.");
        }
        element.setAttribute(__dataAttribute(name), String(value));
      },
      remove: function (name) {
        element.removeAttribute(__dataAttribute(name));
      },
      names: function () {
        var attrs = Object.keys(_attributes(element.handle)).filter(function (attr) {
          return /^data-[^A-Z]*$/.test(attr);
        });
        return attrs.map(function (attr) {
          return attr.slice(5).replace(/-([a-z])/g, function (match, letter) {
            return letter.toUpperCase();
          });
        }).sort();
      },
    });
  },
});

// UI Events §3.3.4: focus and blur do not bubble and cannot be canceled. Saka sends an event on
// text to the element around it.
function __dispatchInput(handle, type) {
  var node = __nodes.get(handle);
  var isFocus = type === "focus" || type === "blur";
  var target = node.nodeType === 1 ? node : node.parentNode;
  return target ? __fire(target, new Event(type, { bubbles: !isFocus, cancelable: !isFocus })) : true;
}

function __dispatchResourceEvent(handle, type) {
  __fire(__nodes.get(handle), new Event(type));
}

Object.defineProperty(Node.prototype, "media", {
  get: function () {
    return this.getAttribute("media");
  },
  set: function (value) {
    this.setAttribute("media", value);
  },
});

Object.defineProperty(Node.prototype, "id", {
  get: function () {
    return _getAttribute(this.handle, "id");
  },
  set: function (value) {
    _setAttribute(this.handle, "id", value.toString());
  },
});

Object.defineProperty(Node.prototype, "innerHTML", {
  get: function () {
    return _serializeInner(this.handle);
  },
  set: function (s) {
    _innerHTML(this.handle, s.toString());
    __defineIDs();
  },
});

Object.defineProperty(Node.prototype, "outerHTML", {
  get: function () {
    return _serializeOuter(this.handle);
  },
});

Object.defineProperty(Node.prototype, "textContent", {
  get: function () {
    return _getTextContent(this.handle);
  },
  set: function (s) {
    _setTextContent(this.handle, s.toString());
  }
});

// HTML §4.12.1 "text"
Object.defineProperty(Node.prototype, "text", {
  configurable: true,
  get: function () {
    return _tagName(this.handle) === "script" ? this.textContent : undefined;
  },
  set: function (value) {
    if (_tagName(this.handle) === "script") this.textContent = value;
    else Object.defineProperty(this, "text", { value: value, writable: true, enumerable: true, configurable: true });
  },
});

Object.defineProperty(Node.prototype, "children", {
  get: function () {
    var handles = _children(this.handle);
    return handles.map(function (h) {
      return __nodes.get(h);
    });
  },
});

Object.defineProperty(Node.prototype, "firstElementChild", {
  get: function () {
    return this.children[0] || null;
  },
});

Object.defineProperty(Node.prototype, "childNodes", {
  get: function () {
    return _childNodes(this.handle).map(function (h) {
      return __nodes.get(h);
    });
  },
});

Object.defineProperty(Node.prototype, "parentNode", {
  get: function () {
    return __nodeOrNull(_getParent(this.handle));
  },
});

Object.defineProperty(Node.prototype, "firstChild", {
  get: function () {
    return __nodeOrNull(_firstChild(this.handle));
  },
});

Object.defineProperty(Node.prototype, "previousSibling", {
  get: function () {
    return __nodeOrNull(_previousSibling(this.handle));
  },
});

Object.defineProperty(Node.prototype, "nextSibling", {
  get: function () {
    return __nodeOrNull(_nextSibling(this.handle));
  },
});

Object.defineProperty(Node.prototype, "nodeType", {
  get: function () {
    return _nodeType(this.handle);
  },
});

Object.defineProperty(Node.prototype, "data", {
  get: function () {
    return _getData(this.handle);
  },
  set: function (value) {
    _setData(this.handle, value.toString());
  },
});

function __domException(name, message) {
  var error = new Error(message);
  error.name = name;
  return error;
}

var __BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

// HTML §8.3 btoa: each character stands for one byte, so none may be above U+00FF.
function btoa(data) {
  if (arguments.length === 0) throw new TypeError("btoa needs an argument");
  data = String(data);
  if (/[^\u0000-\u00ff]/.test(data)) {
    throw __domException("InvalidCharacterError", "The string has a character that does not fit in one byte.");
  }
  var output = "";
  for (var i = 0; i < data.length; i += 3) {
    var left = data.length - i;
    var bits = (data.charCodeAt(i) << 16) | (data.charCodeAt(i + 1) << 8) | data.charCodeAt(i + 2);
    output += __BASE64[bits >> 18] + __BASE64[(bits >> 12) & 63];
    output += left > 1 ? __BASE64[(bits >> 6) & 63] : "=";
    output += left > 2 ? __BASE64[bits & 63] : "=";
  }
  return output;
}

// HTML §8.3 atob, with the forgiving-base64 decode of Infra §7: whitespace and missing
// padding are accepted, and bits left over at the end are dropped.
function atob(data) {
  if (arguments.length === 0) throw new TypeError("atob needs an argument");
  data = String(data).replace(/[\t\n\f\r ]+/g, "");
  if (data.length % 4 === 0) data = data.replace(/={1,2}$/, "");
  if (data.length % 4 === 1 || /[^A-Za-z0-9+\/]/.test(data)) {
    throw __domException("InvalidCharacterError", "The string is not valid base64.");
  }
  var output = "";
  var buffer = 0;
  var bitCount = 0;
  for (var i = 0; i < data.length; i++) {
    buffer = ((buffer << 6) | __BASE64.indexOf(data[i])) & 0xfff;
    bitCount += 6;
    if (bitCount >= 8) {
      bitCount -= 8;
      output += String.fromCharCode((buffer >> bitCount) & 255);
    }
  }
  return output;
}

function __validToken(token) {
  token = String(token);
  if (token === "") throw __domException("SyntaxError", "The token must not be empty.");
  if (/[\t\n\f\r ]/.test(token)) throw __domException("InvalidCharacterError", "The token must not contain whitespace.");
  return token;
}

function DOMTokenList(node) {
  this._node = node;
}

DOMTokenList.prototype._tokens = function () {
  var tokens = [];
  var parts = this._node.getAttribute("class").split(/[\t\n\f\r ]+/);
  for (var i = 0; i < parts.length; i++) {
    if (parts[i] !== "" && tokens.indexOf(parts[i]) === -1) tokens.push(parts[i]);
  }
  return tokens;
};

// DOM §7.1 "update steps": an element with no class attribute and nothing to write
// keeps having no class attribute.
DOMTokenList.prototype._update = function (tokens) {
  if (!this._node.hasAttribute("class") && tokens.length === 0) return;
  this._node.setAttribute("class", tokens.join(" "));
};

Object.defineProperty(DOMTokenList.prototype, "length", {
  get: function () {
    return this._tokens().length;
  },
});

DOMTokenList.prototype.contains = function (token) {
  return this._tokens().indexOf(String(token)) !== -1;
};

DOMTokenList.prototype.add = function () {
  var added = Array.prototype.map.call(arguments, __validToken);
  var tokens = this._tokens();
  for (var i = 0; i < added.length; i++) {
    if (tokens.indexOf(added[i]) === -1) tokens.push(added[i]);
  }
  this._update(tokens);
};

DOMTokenList.prototype.remove = function () {
  var removed = Array.prototype.map.call(arguments, __validToken);
  var tokens = this._tokens().filter(function (token) {
    return removed.indexOf(token) === -1;
  });
  this._update(tokens);
};

DOMTokenList.prototype.toggle = function (token, force) {
  token = __validToken(token);
  var tokens = this._tokens();
  var index = tokens.indexOf(token);
  if (index !== -1) {
    if (force === true) return true;
    tokens.splice(index, 1);
    this._update(tokens);
    return false;
  }
  if (force === false) return false;
  tokens.push(token);
  this._update(tokens);
  return true;
};

Object.defineProperty(Node.prototype, "classList", {
  get: function () {
    return new DOMTokenList(this);
  },
});

// HTML §4.6.4 href getter: no attribute gives "", an address that cannot be parsed
// is returned as written, anything else is resolved against the page.
["href", "src"].forEach(function (name) {
  Object.defineProperty(Node.prototype, name, {
    get: function () {
      if (!this.hasAttribute(name)) return "";
      var raw = this.getAttribute(name);
      return _parseURL(raw, _baseURL()).href || raw;
    },
    set: function (value) {
      this.setAttribute(name, String(value));
    },
  });
});

// HTML §2.5.6: setting nonce leaves the content attribute alone.
Object.defineProperty(Node.prototype, "nonce", {
  get: function () {
    return _getNonce(this.handle);
  },
  set: function (value) {
    _setNonce(this.handle, String(value));
  },
});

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

XMLHttpRequest.prototype.open = function (method, url, is_async) {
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

XMLHttpRequest.prototype.setRequestHeader = function (name, value) {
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
  if (ArrayBuffer.isView(body) || __structured.isBuffer(body)) return { type: "", bytes: __bytesOf(body) };
  return { type: "text/plain;charset=UTF-8", text: String(body) };
}

function __addRequestBody(id, state, body) {
  var hasType = state.headers.some(function (header) { return header[0].toLowerCase() === "content-type"; });
  if (!hasType && body.type) _requestHeader(id, "Content-Type", body.type);
  if (body.bytes) _requestBytes(id, __structured.bytesText(body.bytes));
  else _requestText(id, body.text);
}

XMLHttpRequest.prototype.send = function (body) {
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

XMLHttpRequest.prototype.abort = function () {
  var state = __requestState(this);
  if (state.isSent) __failRequest(this, "abort");
  if (state.readyState === 4) {
    state.readyState = 0;
    state.response = null;
  }
};

XMLHttpRequest.prototype.getAllResponseHeaders = function () {
  var response = __requestState(this).response;
  return response ? response.headers : "";
};

XMLHttpRequest.prototype.getResponseHeader = function (name) {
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

// HTML §7.2.2.3 "named access on the Window object": the name follows the page, and anything a
// script or the browser defined with that name wins.
function __defineIDs() {
  Object.keys(_getIDs()).forEach(function (id) {
    if (id in __globalThis) return;
    Object.defineProperty(__globalThis, id, {
      configurable: true,
      get: function () {
        return document.getElementById(id) || undefined;
      },
      set: function (value) {
        Object.defineProperty(__globalThis, id, { value: value, writable: true, enumerable: true, configurable: true });
      },
    });
  });
}

Object.defineProperty(Node.prototype, "style", {
  get: function () {
    var handle = this.handle;
    return new Proxy(
      {},
      {
        set: function (target, attr, value) {
          __styleSet__(handle, attr, value.toString());
          return true;
        },
      },
    );
  },
  set: function (value) {
    _setAttribute(this.handle, "style", value.toString());
  },
});

Object.defineProperty(Node.prototype, "scrollTop", {
  set: function (value) {
    _setScrollTop(this.handle, value);
  },
});

Node.prototype.focus = function () {
  _focusElement(this.handle);
};

Node.prototype.getContext = function (type) {
  if (type !== "2d") return null;
  if (!_canvasContext(this.handle, type)) return null;
  return new CanvasRenderingContext2D(this.handle);
};

function CanvasRenderingContext2D(handle) {
  this.handle = handle;
}

Object.defineProperty(CanvasRenderingContext2D.prototype, "fillStyle", {
  get: function () {
    return paintFromStored(this.handle, _canvasStyleGet(this.handle, "fillStyle"));
  },
  set: function (value) {
    _canvasStyleSet(this.handle, "fillStyle", value.toString());
  }
});

Object.defineProperty(CanvasRenderingContext2D.prototype, "strokeStyle", {
  get: function () {
    return paintFromStored(this.handle, _canvasStyleGet(this.handle, "strokeStyle"));
  },
  set: function (value) {
    _canvasStyleSet(this.handle, "strokeStyle", value.toString());
  }
});

Object.defineProperty(CanvasRenderingContext2D.prototype, "lineWidth", {
  get: function () {
    return parseFloat(_canvasStyleGet(this.handle, "lineWidth"));
  },
  set: function (value) {
    _canvasStyleSet(this.handle, "lineWidth", value.toString());
  }
});

Object.defineProperty(CanvasRenderingContext2D.prototype, "font", {
  get: function () {
    return _canvasStyleGet(this.handle, "font");
  },
  set: function (value) {
    _canvasStyleSet(this.handle, "font", value.toString());
  }
});

CanvasRenderingContext2D.prototype.fillRect = function (x, y, w, h) {
  _canvasRect(this.handle, "fill", [x, y, w, h]);
}

CanvasRenderingContext2D.prototype.clearRect = function (x, y, w, h) {
  _canvasRect(this.handle, "clear", [x, y, w, h]);
}

CanvasRenderingContext2D.prototype.strokeRect = function (x, y, w, h) {
  _canvasRect(this.handle, "stroke", [x, y, w, h]);
}

CanvasRenderingContext2D.prototype.beginPath = function () {
  _canvasPath(this.handle, "begin", []);
}

CanvasRenderingContext2D.prototype.moveTo = function (x, y) {
  _canvasPath(this.handle, "move", [x, y]);
}

CanvasRenderingContext2D.prototype.lineTo = function (x, y) {
  _canvasPath(this.handle, "line", [x, y]);
}

CanvasRenderingContext2D.prototype.stroke = function () {
  _canvasPaint(this.handle, "stroke");
}

CanvasRenderingContext2D.prototype.fill = function () {
  _canvasPaint(this.handle, "fill");
}

CanvasRenderingContext2D.prototype.fillText = function (text, x, y) {
  _canvasText(this.handle, text.toString(), [x, y]);
}

CanvasRenderingContext2D.prototype.save = function () {
  _canvasState(this.handle, "save");
}

CanvasRenderingContext2D.prototype.restore = function () {
  _canvasState(this.handle, "restore");
}

CanvasRenderingContext2D.prototype.translate = function (x, y) {
  _canvasTransform(this.handle, "translate", [x, y]);
}

CanvasRenderingContext2D.prototype.scale = function (x, y) {
  _canvasTransform(this.handle, "scale", [x, y]);
}

CanvasRenderingContext2D.prototype.rotate = function (angle) {
  _canvasTransform(this.handle, "rotate", [angle]);
}

CanvasRenderingContext2D.prototype.transform = function (a, b, c, d, e, f) {
  _canvasTransform(this.handle, "transform", [a, b, c, d, e, f]);
}

CanvasRenderingContext2D.prototype.setTransform = function(a, b, c, d, e, f) {
  _canvasTransform(this.handle, "setTransform", [a, b, c, d, e, f]);
}

CanvasRenderingContext2D.prototype.resetTransform = function () {
  _canvasTransform(this.handle, "reset", []);
}

CanvasRenderingContext2D.prototype.drawImage = function (image) {
  var source = image && image.handle;
  if (source === undefined || source === null) return;
  var nums = Array.prototype.slice.call(arguments, 1).map(Number);
  var mode = null;
  if (nums.length === 2) {
    mode = "at";
  } else if (nums.length === 4) {
    mode = "scale";
  } else if (nums.length === 8) {
    mode = "crop";
  }
  if (mode === null) return;
  _canvasDrawImage(this.handle, source, mode, nums);
}

function CanvasGradient(handle, id) {
  this.handle = handle;
  this.id = id;
}

CanvasGradient.prototype.addColorStop = function (offset, color) {
  var error = _canvasGradientStop(this.handle, this.id, Number(offset), color.toString());
  if (error) {
    var e = new Error(error);
    e.name = error;
    throw e;
  }
}

CanvasGradient.prototype.toString = function () {
  return "--gradient--" + this.id;
}

function paintFromStored(handle, stored) {
  if (stored.indexOf("--gradient--") === 0) {
    return new CanvasGradient(handle, parseInt(stored.slice(12), 10));
  }
  return stored;
}

CanvasRenderingContext2D.prototype.createLinearGradient = function (x0, y0, x1, y1) {
  var id = _canvasCreateGradient(this.handle, "linear", [x0, y0, x1, y1]);
  return id < 0 ? null : new CanvasGradient(this.handle, id);
}

CanvasRenderingContext2D.prototype.createRadialGradient = function (x0, y0, r0, x1, y1, r1) {
  var id = _canvasCreateGradient(this.handle, "radial", [x0, y0, r0, x1, y1, r1]);
  return id < 0 ? null : new CanvasGradient(this.handle, id);
}

var __RAFHandlers = [];

function __runRAFHandlers() {
  var handlers = __RAFHandlers;
  __RAFHandlers = [];
  for (var i = 0; i < handlers.length; i++) {
    handlers[i]();
  }
}

var __location = {};

Object.defineProperty(__location, "href", {
  get: function () {
    return _getLocationHref();
  },
  set: function (value) {
    _setLocationHref(value.toString());
  }
});

Object.defineProperty(__location, "hash", {
  get: function () {
    var href = _getLocationHref();
    var index = href.indexOf("#");
    return index === -1 ? "" : href.slice(index);
  },
  set: function (value) {
    var hash = value.toString();
    if (hash.charAt(0) !== "#") hash = "#" + hash;
    _setLocationHref(hash);
  }
});

["protocol", "host", "hostname", "port", "pathname", "search", "origin"].forEach(function (name) {
  Object.defineProperty(__location, name, {
    get: function () {
      return _parseURL(_getLocationHref(), "")[name] || "";
    },
  });
});

__location.toString = function () {
  return this.href;
};

__location.reload = function () {
  _reload();
};

__location.assign = function (address) {
  __navigate(__windows.ownID, address, false);
};

__location.replace = function (address) {
  __navigate(__windows.ownID, address, true);
};

// HTML §7.2.4: assigning to window.location or document.location navigates, like assigning to its
// href.
[document, __globalThis].forEach(function (object) {
  Object.defineProperty(object, "location", {
    enumerable: true,
    get: function () {
      return __location;
    },
    set: function (value) {
      __location.href = value;
    },
  });
});

var history = {};
var __historyState = null;

Object.defineProperty(history, "state", {
  get: function () {
    return __historyState;
  },
});

// HTML §7.2.5: a missing or empty address keeps the current one.
history.replaceState = function (data, unused, url) {
  var address = url === undefined || url === null ? "" : String(url);
  if (!_replaceAddress(address)) {
    throw __domException("SecurityError", "The address '" + address + "' is not on this page's origin.");
  }
  __historyState = data === undefined ? null : data;
};

function URL(url, base) {
  var parts = _parseURL(String(url), base === undefined ? "" : String(base));
  if (parts.href === undefined) throw new TypeError("Invalid URL: " + url);
  for (var name in parts) this[name] = parts[name];
}

URL.prototype.toString = function () {
  return this.href;
};

URL.prototype.toJSON = URL.prototype.toString;

var window = __globalThis;
var self = __globalThis;

Object.defineProperty(window, "origin", {
  get: function () {
    return _windowOrigin();
  }
});

["addEventListener", "removeEventListener", "dispatchEvent"].forEach(function (name) {
  window[name] = EventTarget.prototype[name];
});
__defineHandlers(window, __pageHandlers.concat("message", "messageerror", "storage"));

var __storageEscape = escape;
var __storageDecode = unescape;

function __storageEncode(text) {
  return String(text).replace(/[%\u0080-\uffff]/g, function (unit) {
    return __storageEscape(unit);
  });
}

function __storageText(stored) {
  return stored === undefined ? null : __storageDecode(stored);
}

function __needArguments(args, count) {
  if (args.length < count) throw new TypeError("Not enough arguments");
}

function Storage() {
  throw new TypeError("Illegal constructor");
}

var __storageKinds = new WeakMap();

function __kindOfStorage(storage) {
  var kind = __storageKinds.get(storage);
  if (kind === undefined) throw new TypeError("This is not a Storage object");
  return kind;
}

function __storageRead(kind, key) {
  return __storageText(_storageGet(kind, __storageEncode(key)));
}

function __storageWrite(kind, key, value) {
  if (!_storageSet(kind, __storageEncode(key), __storageEncode(value))) {
    throw __domException("QuotaExceededError", "The storage of this site is full.");
  }
}

Object.defineProperty(Storage.prototype, "length", {
  get: function () {
    return _storageLength(__kindOfStorage(this));
  },
});

Storage.prototype.key = function (index) {
  __needArguments(arguments, 1);
  return __storageText(_storageKey(__kindOfStorage(this), index >>> 0));
};

Storage.prototype.getItem = function (key) {
  __needArguments(arguments, 1);
  return __storageRead(__kindOfStorage(this), key);
};

Storage.prototype.setItem = function (key, value) {
  __needArguments(arguments, 2);
  __storageWrite(__kindOfStorage(this), key, value);
};

Storage.prototype.removeItem = function (key) {
  __needArguments(arguments, 1);
  _storageRemove(__kindOfStorage(this), __storageEncode(key));
};

Storage.prototype.clear = function () {
  _storageClear(__kindOfStorage(this));
};

// HTML §12.2.1: every item is also a property of the storage object. Web IDL §3.9 decides
// what happens when an item has the name of a method: the method stays visible.
function __makeStorage(kind) {
  var storage = __namedProperties(Object.create(Storage.prototype), {
    hidesBuiltIns: false,
    read: function (name) {
      return __storageRead(kind, name);
    },
    write: function (name, value) {
      __storageWrite(kind, name, value);
    },
    remove: function (name) {
      _storageRemove(kind, __storageEncode(name));
    },
    names: function () {
      var names = [];
      for (var i = 0; i < _storageLength(kind); i++) names.push(__storageText(_storageKey(kind, i)));
      return names;
    },
  });
  __storageKinds.set(storage, kind);
  return storage;
}

var __storages = { local: __makeStorage("local"), session: __makeStorage("session") };

// Web IDL §3.9: an object whose properties are named items kept somewhere else. read gives
// null for a name that has no item.
function __namedProperties(target, items) {
  function isVisible(target, name) {
    return items.hidesBuiltIns || !(name in target);
  }

  function item(target, name) {
    return typeof name === "string" && isVisible(target, name) ? items.read(name) : null;
  }

  return new Proxy(target, {
    get: function (target, name, receiver) {
      var value = item(target, name);
      return value === null ? Reflect.get(target, name, receiver) : value;
    },
    set: function (target, name, value) {
      if (typeof name !== "string") return Reflect.set(target, name, value);
      items.write(name, value);
      return true;
    },
    has: function (target, name) {
      return name in target || item(target, name) !== null;
    },
    deleteProperty: function (target, name) {
      if (item(target, name) === null) return Reflect.deleteProperty(target, name);
      items.remove(name);
      return true;
    },
    ownKeys: function (target) {
      var names = items.names().filter(function (name) { return isVisible(target, name); });
      return names.concat(Reflect.ownKeys(target));
    },
    getOwnPropertyDescriptor: function (target, name) {
      var value = item(target, name);
      if (value === null) return Reflect.getOwnPropertyDescriptor(target, name);
      return { value: value, writable: true, enumerable: true, configurable: true };
    },
    defineProperty: function (target, name, descriptor) {
      if (typeof name !== "string") return Reflect.defineProperty(target, name, descriptor);
      if (!("value" in descriptor)) return false;
      items.write(name, descriptor.value);
      return true;
    },
  });
}

// HTML §12.2.2 and §12.2.3: a page without an origin of its own gets a SecurityError.
["local", "session"].forEach(function (kind) {
  Object.defineProperty(window, kind + "Storage", {
    configurable: true,
    enumerable: true,
    get: function () {
      if (!_storageAllowed(kind)) throw __domException("SecurityError", "This page cannot store data.");
      return __storages[kind];
    },
  });
});

__exposeClass(class StorageEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    this.key = init.key === undefined ? null : init.key;
    this.oldValue = init.oldValue === undefined ? null : init.oldValue;
    this.newValue = init.newValue === undefined ? null : init.newValue;
    this.url = init.url === undefined ? "" : init.url;
    this.storageArea = init.storageArea || null;
  }
});

function __dispatchStorage(change, kind) {
  __fire(window, new StorageEvent("storage", {
    key: __storageText(change.key),
    oldValue: __storageText(change.oldValue),
    newValue: __storageText(change.newValue),
    url: change.url,
    storageArea: __storages[kind],
  }));
}

function Crypto() {
  throw new TypeError("Illegal constructor");
}

var __typedArrayName = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(Uint8Array.prototype), Symbol.toStringTag).get;

// Web Cryptography Level 2 §10.1.1: only integer arrays of at most 65536 bytes are filled.
Crypto.prototype.getRandomValues = function (array) {
  if (!ArrayBuffer.isView(array)) throw new TypeError("getRandomValues needs a typed array");
  if (!/^(Big)?(Int|Uint)\d+(Clamped)?Array$/.test(__typedArrayName.call(array))) {
    throw __domException("TypeMismatchError", "The array must hold integers.");
  }
  if (array.byteLength > 65536) {
    throw __domException("QuotaExceededError", "The array must not be larger than 65536 bytes.");
  }
  new Uint8Array(array.buffer, array.byteOffset, array.byteLength).set(_randomBytes(array.byteLength));
  return array;
};

// Web Cryptography Level 2 §10.1.2: byte 6 carries the version and byte 8 the variant.
Crypto.prototype.randomUUID = function () {
  var bytes = _randomBytes(16);
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  var hex = bytes.map(function (byte) { return byte.toString(16).padStart(2, "0"); }).join("");
  return [hex.slice(0, 8), hex.slice(8, 12), hex.slice(12, 16), hex.slice(16, 20), hex.slice(20)].join("-");
};

var __crypto = Object.create(Crypto.prototype);

Object.defineProperty(window, "crypto", {
  configurable: true,
  enumerable: true,
  get: function () {
    return __crypto;
  },
});

function Performance() {
  throw new TypeError("Illegal constructor");
}

Performance.prototype.now = function () {
  return _performanceNow();
};

Object.defineProperty(Performance.prototype, "timeOrigin", {
  configurable: true,
  enumerable: true,
  get: function () {
    return _timeOrigin();
  },
});

var performance = Object.create(Performance.prototype);

function requestAnimationFrame(callback) {
  __RAFHandlers.push(callback);
  _requestAnimationFrame();
}

var __compileEventHandler = (function (compile) {
  return function (code) { return compile("event", code); };
})(Function);

function __guardStringCompilation() {
  var isAllowed = __allowsStringCompilation;
  var nativeEval = eval;

  function check() {
    if (!isAllowed()) throw new EvalError("the page's Content Security Policy does not allow 'unsafe-eval'");
  }

  function replaceConstructor(sample, parent) {
    var prototype = Object.getPrototypeOf(sample);
    var original = prototype.constructor;
    var replacement = function (...args) {
      check();
      return Reflect.construct(original, args, new.target || replacement);
    };
    Object.defineProperty(replacement, "name", { value: original.name });
    Object.defineProperty(replacement, "prototype", { value: prototype, writable: false });
    Object.setPrototypeOf(replacement, parent);
    Object.defineProperty(prototype, "constructor", { value: replacement });
    return replacement;
  }

  window.Function = replaceConstructor(function () {}, Object.getPrototypeOf(Function));
  [async function () {}, function* () {}, async function* () {}].forEach(function (sample) {
    replaceConstructor(sample, window.Function);
  });
  window.eval = function eval(code) {
    if (typeof code !== "string") return code;
    check();
    return nativeEval(code);
  };
}

var __timers = { __proto__: null };
var __timerHandleCounter = 0;

function __timerCallback(handler) {
  if (typeof handler === "function") return handler;
  var code = `${handler}`;
  return __allowsStringCompilation() ? function () { __runTimerCode(code); } : null;
}

function __addTimer(handler, args) {
  var callback = __timerCallback(handler);
  if (!callback) return 0;
  var handle = ++__timerHandleCounter;
  __timers[handle] = { callback: callback, args: args };
  return handle;
}

function __callTimer(timer) {
  if (timer) timer.callback.apply(window, timer.args);
}

function setTimeout(handler, time_delta, ...args) {
  var handle = __addTimer(handler, args);
  if (handle) __setTimeout(handle, Math.max(0, time_delta | 0));
  return handle;
}

function clearTimeout(handle) {
  clearInterval(handle);
}

function __runSetTimeout(handle) {
  var timer = __timers[handle];
  delete __timers[handle];
  __callTimer(timer);
}

function setInterval(handler, time_delta, ...args) {
  var handle = __addTimer(handler, args);
  if (handle) __setInterval(handle, Math.max(4, time_delta | 0));
  return handle;
}

function clearInterval(handle) {
  delete __timers[handle];
  __clearInterval(handle);
}

function __runSetInterval(handle) {
  __callTimer(__timers[handle]);
}
