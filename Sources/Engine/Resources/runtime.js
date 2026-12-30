// MARK: - Document members

Document.prototype.querySelectorAll = function querySelectorAll(s) {
  __needDocument(this);
  return __nodeLists.fixed(__selectIn(this, s));
};

Document.prototype.querySelector = function querySelector(selectors) {
  __needDocument(this);
  return __selectIn(this, selectors)[0] || null;
};

Document.prototype.getElementById = function getElementById(id) {
  __needDocument(this);
  return __nodeOrNull(this === __document ? _elementByID(String(id)) : _elementByIDInside(__handleOf(this), String(id)));
};

Document.prototype.getElementsByTagName = function getElementsByTagName(name) {
  __needDocument(this);
  return __elementsNamed(this, String(name));
};

function __elementsNamed(owner, name) {
  return __nodeLists.elements(function () { return owner === __document ? _documentElementsByTagName(name) : _getElementsByTagName(__handleOf(owner), name); });
}

// DOM §4.5 "getElementsByClassName()"
Document.prototype.getElementsByClassName = function getElementsByClassName(classNames) {
  __needDocument(this);
  __needArguments(arguments, 1);
  var owner = this;
  classNames = String(classNames);
  return __nodeLists.elementsByAttribute(function () {
    return owner === __document ? _documentElementsByClassName(classNames) : _getElementsByClassName(__handleOf(owner), classNames);
  });
};

// HTML §3.1.7 "getElementsByName()"
Document.prototype.getElementsByName = function getElementsByName(name) {
  __needDocument(this);
  __needArguments(arguments, 1);
  var owner = this;
  name = String(name);
  return __nodeLists.nodesByAttribute(function () {
    return __handles(__selectIn(owner, "[name]").filter(function (node) { return _getAttribute(__handleOf(node), "name") === name && node instanceof HTMLElement; }));
  });
};

// DOM §4.5 "createElement": in an HTML document the element is always an HTML element.
Document.prototype.createElement = function createElement(tag) {
  __needDocument(this);
  tag = String(tag).toLowerCase();
  return __ownedBy(this, __nodes.add(_createElement(tag), tag));
};

Document.prototype.createTextNode = function createTextNode(data) {
  __needDocument(this);
  __needArguments(arguments, 1);
  return __ownedBy(this, new Text(String(data)));
};

Document.prototype.createComment = function createComment(data) {
  __needDocument(this);
  __needArguments(arguments, 1);
  return __ownedBy(this, new Comment(String(data)));
};

Document.prototype.createDocumentFragment = function createDocumentFragment() {
  __needDocument(this);
  return __ownedBy(this, new DocumentFragment());
};

__defineHandlers(Document.prototype, __pageHandlers.concat("readystatechange"));

var __readyState = "loading";

__defineOnDocument("readyState", function () { return __readyState; }, function () { return "complete"; });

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

// HTML §13.2.7 "the end": the page is interactive before its deferred scripts run.
function __finishParsing() {
  __navigationState.domInteractive = _performanceNow();
  __setReadyState("interactive");
}

// HTML §13.2.7 "the end"
function __announceParsed() {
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

// HTML §3.1.4: a document that is not shown has no cookies.
__defineOnDocument("cookie", function () { return _getCookie(); }, function () { return ""; }, function (value, owner) {
  if (owner === __document) _setCookie(value.toString());
});

// HTML §3.1.3
__defineOnDocument("referrer", function () { return _documentReferrer(); }, function () { return ""; });

__defineOnDocument("currentScript", function () { return __nodeOrNull(_currentScript()); }, __nothing);

// HTML §3.1.6
[["scripts", "script"], ["forms", "form"], ["images", "img"]].forEach(function (pair) {
  function list(owner) { return __nodeLists.ownedBy(owner, pair[0], function () { return __elementsNamed(owner, pair[1]); }); }
  __defineOnDocument(pair[0], function () { return list(__document); }, list);
});

__defineOnDocument("documentElement", function () { return __nodeOrNull(_documentElement()); }, __rootOf);

// HTML §3.1.7
__defineOnDocument("title", function () { return _documentTitle(); }, function (other) {
  var root = __rootOf(other);
  return root ? _titleIn(__handleOf(root)) : "";
}, function (value, owner) {
  if (owner === __document) return _setDocumentTitle(String(value));
  var root = __rootOf(owner);
  if (root) _setTitleIn(__handleOf(root), String(value));
});

// HTML §3.1.7: the head and body are looked for only among the children of the html element.
__defineOnDocument("head", function () { return __nodeOrNull(_documentHead()); }, function (other) { return __childOfRoot(other, ["head"]); });

__defineOnDocument("body", function () { return __nodeOrNull(_documentBody()); }, function (other) { return __childOfRoot(other, ["body", "frameset"]); });

// DOM §1.4 "valid element local name"
function __isElementName(name) {
  return /^(?:[A-Za-z][^\t\n\f\r \0\/>]*|[:_\u0080-\uffff][-.:\w\u0080-\uffff]*)$/.test(name);
}

var __namespaceKinds = {
  __proto__: null, "http://www.w3.org/1999/xhtml": "", "http://www.w3.org/2000/svg": "svg ", "http://www.w3.org/1998/Math/MathML": "math ",
};

// DOM §4.5 "createElementNS": the prefix and namespace are checked and the namespace decides the class,
// but Saka's elements only keep the local name.
Document.prototype.createElementNS = function createElementNS(namespace, qualifiedName) {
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
  return __ownedBy(this, __nodes.add(_createElement(localName), (kind === undefined ? " " : kind) + localName.toLowerCase()));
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
Element.prototype.getAttribute = function getAttribute(attr) {
  var value = _getAttribute(__handleOf(this), __attributeName(attr));
  return value === undefined ? null : value;
};

Element.prototype.getElementsByTagName = function getElementsByTagName(name) {
  var element = this;
  name = String(name);
  __handleOf(element);
  return __nodeLists.elements(function () { return _getElementsByTagName(__adoption.handleHere(element), name); });
};

// DOM §4.9 "getElementsByClassName()"
Element.prototype.getElementsByClassName = function getElementsByClassName(classNames) {
  var element = this;
  __handleOf(element);
  __needArguments(arguments, 1);
  classNames = String(classNames);
  return __nodeLists.elementsByAttribute(function () { return _getElementsByClassName(__adoption.handleHere(element), classNames); });
};

Element.prototype.setAttribute = function setAttribute(attr, value) {
  _setAttribute(__handleOf(this), __attributeName(attr), String(value));
};

Element.prototype.hasAttribute = function hasAttribute(attr) {
  return _hasAttribute(__handleOf(this), __attributeName(attr));
};

function DOMStringMap() {
  throw new TypeError("Illegal constructor");
}

__exposeClass(DOMStringMap);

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
        var attrs = Object.keys(owner ? owner._attributes(owner.__handleOf(element)) : {}).filter(function (attr) {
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
    return _getAttribute(__handleOf(this), "id") || "";
  },
  set: function (value) {
    _setAttribute(__handleOf(this), "id", value.toString());
  },
});

// DOM §4.9
__defineOn([Element], "className", {
  get: function () {
    return _getAttribute(__handleOf(this), "class") || "";
  },
  set: function (value) {
    _setAttribute(__handleOf(this), "class", String(value));
  },
});

__defineOn([Element], "innerHTML", {
  get: function () {
    return _serializeInner(__handleOf(this));
  },
  set: function (s) {
    // HTML §8.5.5: markup goes into the contents of a template.
    var holder = this instanceof HTMLTemplateElement ? this.content : this;
    __noteLeaving(holder);
    _innerHTML(__handleOf(holder), s.toString());
    __defineIDs();
  },
});

__defineOn([Element], "outerHTML", {
  get: function () {
    return _serializeOuter(__handleOf(this));
  },
});

__defineOn([Node], "textContent", {
  get: function () {
    return _getTextContent(__handleOf(this));
  },
  set: function (value) {
    var text = value === null || value === undefined ? "" : String(value);
    if (this instanceof CharacterData) return void __replaceData(this, 0, Infinity, text);
    __noteLeaving(this);
    _setTextContent(__handleOf(this), text);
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
    var parent = _getParent(__handleOf(this));
    if (parent !== -1) return __nodes.get(parent);
    return __handleOf(this) === _documentElement() || __handleOf(this) === _pageDoctype() ? __document : null;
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
    return __nodeOrNull(_firstChild(__handleOf(this)));
  },
});

__defineOn([Node], "previousSibling", {
  get: function () {
    return __nodeOrNull(_previousSibling(__handleOf(this)));
  },
});

__defineOn([Node], "nextSibling", {
  get: function () {
    return __nodeOrNull(_nextSibling(__handleOf(this)));
  },
});

__defineOn([Node], "nodeType", {
  get: function () {
    return _nodeType(__handleOf(this));
  },
});

// DOM §4.9 "HTML-uppercased qualified name"
function __tagNameOf(element) {
  var tag = _tagName(__handleOf(element));
  return element instanceof HTMLElement ? tag.toUpperCase() : tag;
}

__defineOn([Element], "tagName", {
  get: function () { return __tagNameOf(this); },
});

// DOM §4.9
__defineOn([Element], "localName", {
  get: function () { return _tagName(__handleOf(this)); },
});

// DOM §4.4 "nodeName"
__defineOn([Node], "nodeName", {
  get: function () {
    if (this === __document) return "#document";
    if (this instanceof Element) return __tagNameOf(this);
    if (this instanceof DocumentType) return this.name;
    return { 3: "#text", 8: "#comment", 9: "#document", 11: "#document-fragment" }[_nodeType(__handleOf(this))];
  },
});

// DOM §4.4 "nodeValue"
__defineOn([Node], "nodeValue", {
  get: function () {
    if (this === __document) return null;
    var handle = __handleOf(this);
    return this instanceof CharacterData ? _getData(handle) : null;
  },
  set: function (value) {
    if (this instanceof CharacterData) __replaceData(this, 0, Infinity, value === null || value === undefined ? "" : String(value));
  },
});

__defineOn([CharacterData], "data", {
  get: function () {
    return _getData(__handleOf(this));
  },
  set: function (value) {
    __replaceData(this, 0, Infinity, value === null ? "" : String(value));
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
    return _getNonce(__handleOf(this));
  },
  set: function (value) {
    _setNonce(__handleOf(this), String(value));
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
    _setScrollTop(__handleOf(this), value);
  },
});

__defineOn(__pageElements, "focus", {
  writable: true,
  value: function focus() {
    _focusElement(__handleOf(this));
  },
});

// HTML §6.6.6
__defineOn(__pageElements, "blur", {
  writable: true,
  value: function blur() {
    _blurElement(__handleOf(this));
  },
});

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
    if (hash !== this.hash) _setLocationHref(hash);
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

var window = __globalThis;
__expose("window", window);
__expose("self", window);

Object.defineProperty(window, "origin", {
  get: function () {
    return _windowOrigin();
  }
});

["addEventListener", "removeEventListener", "dispatchEvent"].forEach(function (name) {
  window[name] = EventTarget.prototype[name];
});
__defineHandlers(window, __pageHandlers.concat("message", "messageerror", "storage", "popstate", "hashchange"));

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

__exposeClass(Storage);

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

Storage.prototype.key = function key(index) {
  __needArguments(arguments, 1);
  return __storageText(_storageKey(__kindOfStorage(this), index >>> 0));
};

Storage.prototype.getItem = function getItem(key) {
  __needArguments(arguments, 1);
  return __storageRead(__kindOfStorage(this), key);
};

Storage.prototype.setItem = function setItem(key, value) {
  __needArguments(arguments, 2);
  __storageWrite(__kindOfStorage(this), key, value);
};

Storage.prototype.removeItem = function removeItem(key) {
  __needArguments(arguments, 1);
  _storageRemove(__kindOfStorage(this), __storageEncode(key));
};

Storage.prototype.clear = function clear() {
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

// MARK: - Animation frames

var __frameCallbacks = { __proto__: null };
var __frameCallbackCounter = 0;

__exposeFunctions(requestAnimationFrame, cancelAnimationFrame);

// HTML §8.12
function requestAnimationFrame(callback) {
  __needArguments(arguments, 1);
  if (typeof callback !== "function") throw new TypeError("The callback is not a function");
  var handle = ++__frameCallbackCounter;
  __frameCallbacks[handle] = callback;
  _requestAnimationFrame();
  return handle;
}

// HTML §8.12
function cancelAnimationFrame(handle) {
  __needArguments(arguments, 1);
  delete __frameCallbacks[handle >>> 0];
}

// HTML §8.12 "run the animation frame callbacks": one added meanwhile waits for the next frame, and
// one that is canceled meanwhile does not run.
function __runFrameCallbacks() {
  var now = _performanceNow();
  var last = __frameCallbackCounter;
  for (var handle in __frameCallbacks) {
    if (handle > last) break;
    var callback = __frameCallbacks[handle];
    delete __frameCallbacks[handle];
    try {
      callback(now);
    } catch (error) {
      _reportException("animation frame", __consoleText(error), __stackText(error));
    }
  }
}
