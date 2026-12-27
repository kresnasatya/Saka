// MARK: - Document members

Document.prototype.querySelectorAll = function (s) {
  __needDocument(this);
  return __nodeLists.fixed(__selectIn(this, s));
};

Document.prototype.querySelector = function (selectors) {
  __needDocument(this);
  return __selectIn(this, selectors)[0] || null;
};

Document.prototype.getElementById = function (id) {
  __needDocument(this);
  return __nodeOrNull(_elementByID(String(id)));
};

Document.prototype.getElementsByTagName = function (name) {
  __needDocument(this);
  name = String(name);
  return __nodeLists.elements(function () { return _documentElementsByTagName(name); });
};

// DOM §4.5 "createElement": in an HTML document the element is always an HTML element.
Document.prototype.createElement = function (tag) {
  __needDocument(this);
  tag = String(tag).toLowerCase();
  return __nodes.add(_createElement(tag), tag);
};

Document.prototype.createTextNode = function (data) {
  __needDocument(this);
  __needArguments(arguments, 1);
  return new Text(String(data));
};

Document.prototype.createComment = function (data) {
  __needDocument(this);
  __needArguments(arguments, 1);
  return new Comment(String(data));
};

Document.prototype.createDocumentFragment = function () {
  __needDocument(this);
  return new DocumentFragment();
};

__defineHandlers(Document.prototype, __pageHandlers.concat("readystatechange"));

var __readyState = "loading";

__defineOnDocument("readyState", function () { return __readyState; });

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
  __navigationState.domInteractive = _performanceNow();
  __setReadyState("interactive");
  __navigationState.domContentLoadedEventStart = _performanceNow();
  __fire(document, new Event("DOMContentLoaded", { bubbles: true }));
  __navigationState.domContentLoadedEventEnd = _performanceNow();
}

// HTML §13.2.7 "the end": the load event is sent to the window but names the document as target.
function __finishLoading() {
  __navigationState.domComplete = _performanceNow();
  __setReadyState("complete");
  __navigationState.loadEventStart = _performanceNow();
  __fire(window, new Event("load"), document);
  __navigationState.loadEventEnd = _performanceNow();
  __announceNavigation();
}

__defineOnDocument("cookie", function () { return _getCookie(); }, function (s) { _setCookie(s.toString()); });

// HTML §3.1.3
__defineOnDocument("referrer", function () { return _documentReferrer(); });

__defineOnDocument("currentScript", function () { return __nodeOrNull(_currentScript()); });

__defineOnDocument("scripts", function () {
  return __nodeLists.ownedBy(__document, "scripts", function () {
    return __nodeLists.elements(function () { return _documentElementsByTagName("script"); });
  });
});

__defineOnDocument("documentElement", function () { return __nodeOrNull(_documentElement()); });

// HTML §3.1.7
__defineOnDocument("title", function () { return _documentTitle(); }, function (value) { _setDocumentTitle(String(value)); });

// HTML §3.1.7: the head and body are looked for only among the children of the html element.
__defineOnDocument("head", function () { return __nodeOrNull(_documentHead()); });

__defineOnDocument("body", function () { return __nodeOrNull(_documentBody()); });

// DOM §1.4 "valid element local name"
function __isElementName(name) {
  return /^(?:[A-Za-z][^\t\n\f\r \0\/>]*|[:_\u0080-\uffff][-.:\w\u0080-\uffff]*)$/.test(name);
}

var __namespaceKinds = {
  __proto__: null, "http://www.w3.org/1999/xhtml": "", "http://www.w3.org/2000/svg": "svg ", "http://www.w3.org/1998/Math/MathML": "math ",
};

// DOM §4.5 "createElementNS": the prefix and namespace are checked and the namespace decides the class,
// but Saka's elements only keep the local name.
Document.prototype.createElementNS = function (namespace, qualifiedName) {
  __needDocument(this);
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
  var kind = __namespaceKinds[namespace];
  return __nodes.add(_createElement(localName), (kind === undefined ? " " : kind) + localName.toLowerCase());
};

// MARK: - Node members

// HTML §8.1.8.2.1: text and comments have no event handler attributes.
__pageElements.forEach(function (constructor) { __defineHandlers(constructor.prototype, __pageHandlers); });

// DOM §4.9: attribute methods of an HTML element use the name in lowercase. Saka's elements have no
// namespace and its parser lowercases every name, so this holds for all of them.
function __attributeName(name) {
  return String(name).toLowerCase();
}

// DOM §4.9 "getAttribute": a missing attribute is null, an empty one is "".
Element.prototype.getAttribute = function (attr) {
  var value = _getAttribute(this.handle, __attributeName(attr));
  return value === undefined ? null : value;
};

function __handleOf(node) {
  if (node instanceof Node) return node.handle;
  if (__adoption.ownerOf(node)) throw __domException("NotFoundError", "The node is in another document.");
  throw new TypeError("The argument is not a Node");
}

Element.prototype.getElementsByTagName = function (name) {
  var element = this;
  name = String(name);
  __handleOf(element);
  return __nodeLists.elements(function () { return _getElementsByTagName(__adoption.handleHere(element), name); });
};

Element.prototype.setAttribute = function (attr, value) {
  _setAttribute(this.handle, __attributeName(attr), String(value));
};

Element.prototype.hasAttribute = function (attr) {
  return _hasAttribute(this.handle, __attributeName(attr));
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
__defineOn(__pageElements, "dataset", {
  get: function () {
    var element = this;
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
        var owner = __adoption.ownerOf(element);
        var attrs = Object.keys(owner ? owner._attributes(element.handle) : {}).filter(function (attr) {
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
  if (__isShadowRoot(target)) target = target.host;
  return target ? __fire(target, new Event(type, { bubbles: !isFocus, cancelable: !isFocus, composed: true })) : true;
}

function __dispatchResourceEvent(handle, type) {
  __fire(__nodes.get(handle), new Event(type));
}

__defineOn([HTMLLinkElement, HTMLStyleElement, HTMLMetaElement, HTMLSourceElement], "media", {
  get: function () {
    return this.getAttribute("media") || "";
  },
  set: function (value) {
    this.setAttribute("media", value);
  },
});

__defineOn([Element], "id", {
  get: function () {
    return _getAttribute(this.handle, "id") || "";
  },
  set: function (value) {
    _setAttribute(this.handle, "id", value.toString());
  },
});

// DOM §4.9
__defineOn([Element], "className", {
  get: function () {
    return _getAttribute(this.handle, "class") || "";
  },
  set: function (value) {
    _setAttribute(this.handle, "class", String(value));
  },
});

__defineOn([Element], "innerHTML", {
  get: function () {
    return _serializeInner(this.handle);
  },
  set: function (s) {
    __noteLeaving(this);
    _innerHTML(this.handle, s.toString());
    __defineIDs();
  },
});

__defineOn([Element], "outerHTML", {
  get: function () {
    return _serializeOuter(this.handle);
  },
});

__defineOn([Node], "textContent", {
  get: function () {
    return _getTextContent(this.handle);
  },
  set: function (value) {
    var text = value === null || value === undefined ? "" : String(value);
    if (this instanceof CharacterData) return void _setData(this.handle, text);
    __noteLeaving(this);
    _setTextContent(this.handle, text);
  }
});

// HTML §4.12.1 "text"
__defineOn([HTMLScriptElement], "text", {
  get: function () {
    return this.textContent;
  },
  set: function (value) {
    this.textContent = value;
  },
});

__defineOn([Element, DocumentFragment], "children", {
  get: function () {
    var node = this;
    __handleOf(node);
    return __nodeLists.ownedBy(node, "children", function () {
      return __nodeLists.elements(function () { return _children(__adoption.handleHere(node)); });
    });
  },
});

__defineOn([Element, DocumentFragment], "firstElementChild", {
  get: function () {
    return this.children[0] || null;
  },
});

__defineOn([Node], "childNodes", {
  get: function () {
    var node = this;
    __handleOf(node);
    return __nodeLists.ownedBy(node, "childNodes", function () {
      return __nodeLists.nodes(function () { return _childNodes(__adoption.handleHere(node)); });
    });
  },
});

__defineOn([Node], "parentNode", {
  get: function () {
    var parent = _getParent(this.handle);
    if (parent !== -1) return __nodes.get(parent);
    return this.handle === _documentElement() ? __document : null;
  },
});

// DOM §4.4
__defineOn([Node], "parentElement", {
  get: function () {
    var parent = this.parentNode;
    return parent instanceof Element ? parent : null;
  },
});

__defineOn([Node], "firstChild", {
  get: function () {
    return __nodeOrNull(_firstChild(this.handle));
  },
});

__defineOn([Node], "previousSibling", {
  get: function () {
    return __nodeOrNull(_previousSibling(this.handle));
  },
});

__defineOn([Node], "nextSibling", {
  get: function () {
    return __nodeOrNull(_nextSibling(this.handle));
  },
});

__defineOn([Node], "nodeType", {
  get: function () {
    return _nodeType(this.handle);
  },
});

// DOM §4.9 "HTML-uppercased qualified name"
function __tagNameOf(element) {
  var tag = _tagName(element.handle);
  return element instanceof HTMLElement ? tag.toUpperCase() : tag;
}

__defineOn([Element], "tagName", {
  get: function () { return __tagNameOf(this); },
});

// DOM §4.4 "nodeName"
__defineOn([Node], "nodeName", {
  get: function () {
    if (this === __document) return "#document";
    if (this instanceof Element) return __tagNameOf(this);
    return { 3: "#text", 8: "#comment", 11: "#document-fragment" }[_nodeType(this.handle)];
  },
});

// DOM §4.4 "nodeValue"
__defineOn([Node], "nodeValue", {
  get: function () {
    if (this === __document) return null;
    var handle = this.handle;
    return this instanceof CharacterData ? _getData(handle) : null;
  },
  set: function (value) {
    if (this instanceof CharacterData) _setData(this.handle, value === null || value === undefined ? "" : String(value));
  },
});

__defineOn([CharacterData], "data", {
  get: function () {
    return _getData(this.handle);
  },
  set: function (value) {
    _setData(this.handle, value === null ? "" : String(value));
  },
});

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
  var parts = (this._node.getAttribute("class") || "").split(/[\t\n\f\r ]+/);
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

// DOM §7.1 and Infra §5.1.3 "replace"
DOMTokenList.prototype.replace = function (token, newToken) {
  __needArguments(arguments, 2);
  token = String(token);
  newToken = String(newToken);
  if (token === "" || newToken === "") throw __domException("SyntaxError", "The token must not be empty.");
  __validToken(token);
  __validToken(newToken);
  var tokens = this._tokens();
  if (tokens.indexOf(token) === -1) return false;
  var place = tokens.findIndex(function (item) { return item === token || item === newToken; });
  this._update(tokens.map(function (item, index) { return index === place ? newToken : item; }).filter(function (item, index) {
    return index === place || item !== token && item !== newToken;
  }));
  return true;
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

__defineOn([Element], "classList", {
  get: function () {
    return new DOMTokenList(this);
  },
});

// HTML §4.6.4 href getter: no attribute gives "", an address that cannot be parsed
// is returned as written, anything else is resolved against the page.
[
  ["href", [HTMLAnchorElement, HTMLAreaElement, HTMLLinkElement, HTMLBaseElement]],
  ["src", [HTMLScriptElement, HTMLImageElement, HTMLIFrameElement, HTMLFrameElement, HTMLEmbedElement, HTMLSourceElement, HTMLTrackElement, HTMLMediaElement,
    HTMLInputElement]],
].forEach(function (row) {
  var name = row[0];
  __defineOn(row[1], name, {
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
__defineOn(__pageElements, "nonce", {
  get: function () {
    return _getNonce(this.handle);
  },
  set: function (value) {
    _setNonce(this.handle, String(value));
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

__defineOn([Element], "scrollTop", {
  set: function (value) {
    _setScrollTop(this.handle, value);
  },
});

__defineOn(__pageElements, "focus", {
  writable: true,
  value: function focus() {
    _focusElement(this.handle);
  },
});

HTMLCanvasElement.prototype.getContext = function (type) {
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

function requestAnimationFrame(callback) {
  __RAFHandlers.push(callback);
  _requestAnimationFrame();
}
