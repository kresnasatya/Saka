// MARK: - Window

function Window() {
  throw new TypeError("Illegal constructor");
}

__exposeClass(Window);
Object.setPrototypeOf(Window.prototype, EventTarget.prototype);
Object.defineProperty(__globalThis, Symbol.toStringTag, { configurable: true, value: "Window" });

// ECMAScript §20.2.3.6: the engine does not let the global object have another prototype.
Object.defineProperty(Window, Symbol.hasInstance, {
  value: function (value) {
    if (Object(value) !== value) return false;
    return __windows.idOf(value) === __windows.ownID || __otherPage(function (page) { return page.__windows.idOf(value) === __windows.ownID; }) !== null;
  },
});

function __otherPage(isWanted) {
  var waiting = [_parentWindow(__windows.ownID), _topWindow()], seen = new Set([-1]);
  while (waiting.length) {
    var id = waiting.shift();
    if (seen.has(id)) continue;
    seen.add(id);
    var page = id === __windows.ownID ? undefined : _windowScope(id);
    if (page && isWanted(page)) return page;
    waiting = waiting.concat(_childWindows(id));
  }
  return null;
}

// MARK: - Window objects

// HTML §7.2.3: a page sees every other window through a WindowProxy, one for each frame, which stays
// the same when the frame opens another page.
var __windows = (function () {
  var ownID = _windowID();
  var references = new Map();
  var open = new Map();
  var ids = new WeakMap([[__globalThis, ownID]]);

  function forgetClosed() {
    references.forEach(function (reference, id) {
      if (!_windowExists(id)) open.delete(id);
      if (!reference.deref()) references.delete(id);
    });
  }

  return {
    ownID: ownID,
    forgetClosed: forgetClosed,

    rememberPages: function () {
      open.forEach(function (other) { Reflect.has(other, "closed"); });
    },

    idOf: function (value) {
      return ids.get(value);
    },

    get: function (id) {
      if (id === -1) return null;
      if (id === ownID) return __globalThis;
      var reference = references.get(id);
      var known = reference && reference.deref();
      if (known) return known;
      forgetClosed();
      var made = __makeWindow(id);
      ids.set(made, id);
      references.set(id, new WeakRef(made));
      if (_windowExists(id)) open.set(id, made);
      return made;
    },
  };
})();

function __isPageObject(value) {
  return __windows.idOf(value) !== undefined || value instanceof Storage || value instanceof Headers || value instanceof Request || value instanceof Response
    || value instanceof MutationObserver || value instanceof MutationRecord
    || value instanceof ResizeObserver || value instanceof IntersectionObserver;
}

// MARK: - Windows of another origin

function __securityError() {
  return __domException("SecurityError", "This belongs to a page of another origin.");
}

// HTML §7.2.1.3: the listed properties are all that a page of another origin can use. They are made
// by the page that reads them, so no object of the other page is ever given away.
function __crossOriginTraps(properties, children) {
  // HTML §7.2.1.3.2 CrossOriginPropertyFallback
  function fallback(name) {
    if (["then", Symbol.toStringTag, Symbol.hasInstance, Symbol.isConcatSpreadable].indexOf(name) === -1) throw __securityError();
    return { value: undefined, writable: false };
  }

  function describe(name) {
    var child = typeof name === "string" ? children.get(name) : undefined;
    var property = Object.getOwnPropertyDescriptor(properties, name) || (child ? { value: child, writable: false } : fallback(name));
    property.enumerable = false;
    property.configurable = true;
    return property;
  }

  function refuse() {
    throw __securityError();
  }

  return {
    get: function (name) {
      var property = describe(name);
      if ("value" in property) return property.value;
      return property.get ? property.get.call(properties) : refuse();
    },
    set: function (name, value) {
      var property = Object.getOwnPropertyDescriptor(properties, name);
      if (!property || !property.set) refuse();
      property.set.call(properties, value);
      return true;
    },
    has: function (name) { return describe(name) !== undefined; },
    getOwnPropertyDescriptor: describe,
    // HTML §7.2.1.3.7 CrossOriginOwnPropertyKeys
    ownKeys: function () {
      return children.keys().concat(Object.keys(properties), "then", Symbol.toStringTag, Symbol.hasInstance, Symbol.isConcatSpreadable);
    },
    defineProperty: refuse,
    deleteProperty: refuse,
    getPrototypeOf: function () { return null; },
    setPrototypeOf: function (prototype) { return prototype === null; },
    preventExtensions: function () { return false; },
  };
}

function __trapProxy(choose) {
  var handler = {};
  ["get", "set", "has", "getOwnPropertyDescriptor", "ownKeys", "defineProperty", "deleteProperty", "getPrototypeOf", "setPrototypeOf",
    "preventExtensions"].forEach(function (trap) {
    handler[trap] = function (target, first, second) { return choose()[trap](first, second); };
  });
  return new Proxy({}, handler);
}

function __navigate(id, address, replacing) {
  if (!_navigateWindow(id, String(address), replacing)) throw __domException("SyntaxError", "The address is not valid.");
}

function __makeLocation(id) {
  var traps = __crossOriginTraps({
    __proto__: null,
    set href(address) { __navigate(id, address, false); },
    replace: function replace(address) { __navigate(id, address, true); },
  }, { get: function () {}, keys: function () { return []; } });
  return __trapProxy(function () { return traps; });
}

// HTML §7.2.2.2 and §7.2.2.3: the frames of a window by number and by name.
function __childWindow(id, name) {
  var children = /^(0|[1-9]\d*)$/.test(name) ? _childWindows(id) : _childNames(id);
  return Object.prototype.hasOwnProperty.call(children, name) && name !== "length" ? __windows.get(children[name]) : undefined;
}

// MARK: - Window proxies

function __makeWindow(id) {
  var location = __makeLocation(id);
  var page = null;

  var properties = {
    __proto__: null,
    get window() { return __windows.get(id); },
    get self() { return __windows.get(id); },
    get frames() { return __windows.get(id); },
    get location() { return location; },
    set location(address) { __navigate(id, address, false); },
    get parent() { return __windows.get(_parentWindow(id)); },
    get top() { return __windows.get(_windowExists(id) ? _topWindow() : -1); },
    get opener() { return null; },
    get closed() { return !_windowExists(id); },
    get length() { return _childWindows(id).length; },
    postMessage: __postMessageTo(id),
    focus: function focus() { _focusWindow(id); },
    blur: function blur() {},
    close: function close() {},
  };

  var remote = __crossOriginTraps(properties, {
    get: function (name) { return __childWindow(id, name); },
    keys: function () { return _childWindows(id).map(function (child, index) { return String(index); }); },
  });

  function translate(value) {
    if (Object(value) !== value) return value;
    var found = page.__windows.idOf(value);
    return found === undefined ? value : __windows.get(found);
  }

  var local = {
    get: function (name) {
      var owner = page.global;
      if (name === "postMessage") return properties.postMessage;
      var value = Reflect.get(owner, name);
      if (["addEventListener", "removeEventListener", "dispatchEvent"].indexOf(name) !== -1) {
        return function () { return value.apply(owner, arguments); };
      }
      return translate(value);
    },
    set: function (name, value) {
      if (name !== "location") return Reflect.set(page.global, name, value);
      properties.location = value;
      return true;
    },
    has: function (name) { return Reflect.has(page.global, name); },
    getOwnPropertyDescriptor: function (name) {
      var property = Reflect.getOwnPropertyDescriptor(page.global, name);
      if (!property) return undefined;
      if ("value" in property) property.value = translate(property.value);
      property.configurable = true;
      return property;
    },
    ownKeys: function () { return Reflect.ownKeys(page.global); },
    defineProperty: function (name, property) { return Reflect.defineProperty(page.global, name, property); },
    deleteProperty: function (name) { return Reflect.deleteProperty(page.global, name); },
    getPrototypeOf: function () { return Reflect.getPrototypeOf(page.global); },
    setPrototypeOf: function (prototype) { return prototype === Reflect.getPrototypeOf(page.global); },
    preventExtensions: function () { return false; },
  };

  // HTML §7.2.1.3.3 IsPlatformObjectSameOrigin: checked again on every use, because the frame can
  // have opened another page. A closed window keeps the page it had, which rememberPages looks up
  // just before a frame goes away.
  return __trapProxy(function () {
    var current = _windowScope(id);
    if (current !== undefined) page = current;
    else if (_windowExists(id)) page = null;
    return page === null ? remote : local;
  });
}

// MARK: - The own window

// HTML §7.2.2.5: Saka opens no windows from scripts, so no script may close one, and blur() does
// nothing.
function close() {}
function blur() {}

function focus() {
  _focusWindow(__windows.ownID);
}

__exposeFunctions(close, blur, focus);

// HTML §7.2.2: a page can put its own value in place of these.
function __defineReplaceable(name, read, isEnumerable) {
  Object.defineProperty(window, name, {
    configurable: true,
    enumerable: isEnumerable,
    get: read,
    set: function (value) {
      Object.defineProperty(window, name, { value: value, writable: true, enumerable: true, configurable: true });
    },
  });
}

__defineReplaceable("parent", function () { return __windows.get(_parentWindow(__windows.ownID)); }, true);
__defineReplaceable("frames", function () { return window; }, true);
__defineReplaceable("length", function () { return _childWindows(__windows.ownID).length; }, true);
__defineReplaceable("opener", function () { return null; }, true);

Object.defineProperty(window, "top", { enumerable: true, get: function () { return __windows.get(_topWindow()); } });
Object.defineProperty(window, "closed", {
  configurable: true, enumerable: true, get: function () { return !_windowExists(__windows.ownID); },
});

// HTML §7.2.2.1
Object.defineProperty(window, "name", {
  configurable: true, enumerable: true, get: function () { return _windowName(); }, set: function (value) { _setWindowName(`${value}`); },
});

// HTML §7.2.2 "defaultView"
__defineOnDocument("defaultView", function () { return window.closed ? null : window; }, __nothing);

// HTML §7.2.2.4: a page of another origin does not get the element that holds it.
Object.defineProperty(window, "frameElement", {
  configurable: true,
  enumerable: true,
  get: function () {
    var parentID = _parentWindow(__windows.ownID);
    var container = parentID === __windows.ownID ? undefined : _windowScope(parentID);
    return container ? container.__nodeOrNull(_frameElement()) : null;
  },
});

var __frameCount = 0;

function __defineFrame(index) {
  Object.defineProperty(window, index, {
    configurable: true, enumerable: true, get: function () { return __childWindow(__windows.ownID, String(index)); },
  });
}

function __defineFrames() {
  __windows.forgetClosed();
  var count = _childWindows(__windows.ownID).length;
  while (__frameCount < count) __defineFrame(__frameCount++);
  while (__frameCount > count) delete window[--__frameCount];
  Object.keys(_childNames(__windows.ownID)).forEach(function (name) {
    if (!(name in window)) __defineReplaceable(name, function () { return __childWindow(__windows.ownID, name); }, false);
  });
}

// MARK: - Iframes

__defineOn([HTMLIFrameElement], "contentWindow", {
  get: function () {
    var id = _iframeWindow(__handleOf(this));
    return id === -2 ? undefined : __windows.get(id);
  },
});

__defineOn([HTMLIFrameElement], "contentDocument", {
  get: function () {
    var id = _iframeWindow(__handleOf(this));
    if (id === -2) return undefined;
    var page = _windowScope(id);
    return page ? page.__document : null;
  },
});

// MARK: - Messages

// HTML §9.3.3 "window post message steps": without a target origin, only a page of the same origin
// gets the message.
function __postMessageTo(id) {
  return function postMessage(message, options, transfer) {
    __needArguments(arguments, 1);
    if (options === undefined || options === null) options = {};
    else if (typeof options !== "object") options = { targetOrigin: options, transfer: transfer };
    var targetOrigin = options.targetOrigin === undefined ? "/" : String(options.targetOrigin);
    if (targetOrigin !== "/" && targetOrigin !== "*" && _parseURL(targetOrigin, "").href === undefined) {
      throw __domException("SyntaxError", "The target origin is not a valid address.");
    }
    var sent = __structured.serialize(message, options.transfer);
    _postMessage(id, sent.data, targetOrigin, sent.ports);
  };
}

__exposeFunctions(__postMessageTo(__windows.ownID));

function __dispatchMessage(message) {
  __fireMessage(window, message, { origin: message.origin, source: __windows.get(message.source) });
}
