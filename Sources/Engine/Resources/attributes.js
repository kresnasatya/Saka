// MARK: - Attr

var __attrs = (function () {
  var states = new WeakMap();
  var elements = new WeakMap();

  function state(attr) {
    var found = states.get(attr);
    if (!found) throw new TypeError("Not an Attr");
    return found;
  }

  function make(name, element) {
    var attr = Object.create(Attr.prototype);
    states.set(attr, { name: name, element: element, value: "" });
    return attr;
  }

  function known(element) {
    if (!elements.has(element)) elements.set(element, new Map());
    return elements.get(element);
  }

  return {
    state: state,
    make: make,
    nodesOf: function (element) { return elements.get(element); },
    adopt: function (element, source) {
      var nodes = source.nodesOf(element);
      if (!nodes) return;
      elements.set(element, nodes);
      nodes.forEach(function (attr) {
        states.set(attr, source.state(attr));
        Object.setPrototypeOf(attr, Attr.prototype);
      });
    },
    get: function (element, name) {
      if (!element.hasAttribute(name)) return null;
      var nodes = known(element);
      if (!nodes.has(name)) nodes.set(name, make(name, element));
      return nodes.get(name);
    },
    attach: function (attr, element) {
      var own = state(attr);
      element.setAttribute(own.name, own.value);
      own.element = element;
      known(element).set(own.name, attr);
    },
    // An attribute that leaves its element keeps its last value.
    detach: function (element, name) {
      var attr = elements.has(element) && elements.get(element).get(name);
      if (!attr) return;
      var own = state(attr);
      own.value = element.getAttribute(name);
      own.element = null;
      elements.get(element).delete(name);
    },
  };
})();

// DOM §4.9.2
__exposeNodeInterface(class Attr extends Node {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get name() { return __attrs.state(this).name; }
  get localName() { return __attrs.state(this).name; }
  get namespaceURI() { return null; }
  get prefix() { return null; }
  get specified() { return true; }
  get ownerElement() { return __attrs.state(this).element; }

  get value() {
    var own = __attrs.state(this);
    return own.element ? own.element.getAttribute(own.name) : own.value;
  }

  set value(value) {
    var own = __attrs.state(this);
    if (own.element) own.element.setAttribute(own.name, value);
    else own.value = String(value);
  }
});

["nodeValue", "textContent"].forEach(function (name) {
  __defineOn([Attr], name, { get: function () { return this.value; }, set: function (value) { this.value = value === null ? "" : value; } });
});
[["nodeType", 2], ["parentNode", null], ["firstChild", null], ["previousSibling", null], ["nextSibling", null], ["isConnected", false]].forEach(function (pair) {
  __defineOn([Attr], pair[0], { get: function () { return pair[1]; } });
});
__defineOn([Attr], "nodeName", { get: function () { return this.name; } });
__defineOn([Attr], "childNodes", { get: function () { return __nodeLists.ownedBy(this, "childNodes", function () { return __nodeLists.fixed([]); }); } });

Document.prototype.createAttribute = function createAttribute(name) {
  __needDocument(this);
  return __attrs.make(__attributeName(name), null);
};

function __attributeNames(element) {
  var owner = __adoption.ownerOf(element), text = owner && owner._attributeNameText(owner.__handleOf(element));
  return text ? text.split("\n") : [];
}

// MARK: - NamedNodeMap

var __attributeMaps = (function () {
  var owners = new WeakMap();
  var maps = new WeakMap();

  function owner(map) {
    var element = owners.get(map);
    if (!element) throw new TypeError("Not a NamedNodeMap");
    return element;
  }

  function named(target, name, map) {
    if (typeof name !== "string" || name in target) return null;
    return /^\d+$/.test(name) ? map.item(name) : map.getNamedItem(name);
  }

  var traps = {
    get: function (target, name, map) { return named(target, name, map) || Reflect.get(target, name, map); },
    has: function (target, name) { return name in target || named(target, name, maps.get(owners.get(target))) !== null; },
  };

  return {
    owner: owner,
    of: function (element) {
      if (!maps.has(element)) {
        var target = Object.create(NamedNodeMap.prototype), map = new Proxy(target, traps);
        owners.set(map, element);
        owners.set(target, element);
        maps.set(element, map);
      }
      return maps.get(element);
    },
  };
})();

// DOM §4.9.1
__exposeClass(class NamedNodeMap {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get length() {
    return __attributeNames(__attributeMaps.owner(this)).length;
  }

  item(index) {
    var element = __attributeMaps.owner(this), name = __attributeNames(element)[index >>> 0];
    return name === undefined ? null : __attrs.get(element, name);
  }

  getNamedItem(name) {
    return __attrs.get(__attributeMaps.owner(this), __attributeName(name));
  }

  setNamedItem(attr) {
    return __attributeMaps.owner(this).setAttributeNode(attr);
  }

  removeNamedItem(name) {
    var attr = this.getNamedItem(name);
    if (!attr) throw __domException("NotFoundError", "The element has no such attribute.");
    __attributeMaps.owner(this).removeAttribute(name);
    return attr;
  }

  *[Symbol.iterator]() {
    for (var index = 0; index < this.length; index++) yield this.item(index);
  }
});

Object.defineProperty(NamedNodeMap.prototype, Symbol.toStringTag, { configurable: true, value: "NamedNodeMap" });

// MARK: - Element

// DOM §4.9
__defineOn([Element], "attributes", {
  get: function () {
    __handleOf(this);
    return __attributeMaps.of(this);
  },
});

Element.prototype.getAttributeNames = function getAttributeNames() {
  return __attributeNames(this);
};

Element.prototype.hasAttributes = function hasAttributes() {
  return __attributeNames(this).length > 0;
};

Element.prototype.toggleAttribute = function toggleAttribute(name, force) {
  if (this.hasAttribute(name)) {
    if (force === true) return true;
    this.removeAttribute(name);
    return false;
  }
  if (force === false) return false;
  this.setAttribute(name, "");
  return true;
};

Element.prototype.getAttributeNode = function getAttributeNode(name) {
  return __attrs.get(this, __attributeName(name));
};

Element.prototype.setAttributeNode = function setAttributeNode(attr) {
  var own = __attrs.state(attr);
  if (own.element && own.element !== this) throw __domException("InUseAttributeError", "The attribute belongs to another element.");
  var old = this.getAttributeNode(own.name);
  if (old === attr) return attr;
  if (old) this.removeAttribute(own.name);
  __attrs.attach(attr, this);
  return old;
};

Element.prototype.removeAttributeNode = function removeAttributeNode(attr) {
  if (__attrs.state(attr).element !== this) throw __domException("NotFoundError", "The attribute is not on this element.");
  this.removeAttribute(attr.name);
  return attr;
};

Element.prototype.removeAttribute = function removeAttribute(name) {
  name = __attributeName(name);
  __attrs.detach(this, name);
  _removeAttribute(__handleOf(this), name);
};

// MARK: - Reflected attributes

// HTML §2.6.1
function __reflectText(constructors, name, attribute) {
  attribute = attribute || name;
  __defineOn(constructors, name, {
    get: function () { return this.getAttribute(attribute) || ""; },
    set: function (value) { this.setAttribute(attribute, value); },
  });
}

function __reflectBoolean(constructors, name, attribute) {
  attribute = attribute || name;
  __defineOn(constructors, name, {
    get: function () { return this.hasAttribute(attribute); },
    set: function (value) { if (value) this.setAttribute(attribute, ""); else this.removeAttribute(attribute); },
  });
}

__reflectText([HTMLScriptElement, HTMLStyleElement, HTMLLinkElement, HTMLSourceElement, HTMLObjectElement, HTMLEmbedElement], "type");
__reflectText([HTMLElement], "title");
__reflectText([HTMLElement], "lang");
__reflectText([HTMLFormElement, HTMLButtonElement, HTMLSelectElement, HTMLTextAreaElement, HTMLIFrameElement, HTMLMetaElement], "name");
__reflectText([HTMLFormElement, HTMLAnchorElement, HTMLBaseElement], "target");
__reflectText([HTMLLinkElement, HTMLAnchorElement], "rel");
__reflectText([HTMLButtonElement], "value");
__reflectBoolean([HTMLButtonElement, HTMLFieldSetElement, HTMLInputElement, HTMLOptGroupElement, HTMLOptionElement, HTMLSelectElement, HTMLTextAreaElement], "disabled");
__reflectBoolean([HTMLScriptElement], "defer");

// HTML §4.12.1
__defineOn([HTMLScriptElement], "async", {
  get: function () { return _isForcedAsync(__handleOf(this)) || this.hasAttribute("async"); },
  set: function (value) {
    _stopForcingAsync(__handleOf(this));
    if (value) this.setAttribute("async", "");
    else this.removeAttribute("async");
  },
});

// MARK: - Settings of all elements

(function () {
  function wordOf(element, name) {
    var value = element.getAttribute(name);
    return value === null ? null : value.toLowerCase();
  }

  function define(name, words, read) {
    __defineOn([HTMLElement], name, {
      get: function () { return read(this); },
      set: function (value) { this.setAttribute(name, value ? words[0] : words[1]); },
    });
  }

  function defineInherited(name, words) {
    define(name, words, function (element) {
      for (; element; element = element.parentElement) {
        var word = element instanceof HTMLElement ? wordOf(element, name) : null;
        if (word === words[0] || word === "") return true;
        if (word === words[1]) return false;
      }
      return true;
    });
  }

  // HTML §3.2.6.3
  defineInherited("translate", ["yes", "no"]);

  // HTML §6.8.5: the root element is "true-by-default" in Saka, and any other element is "inherit-by-default".
  defineInherited("spellcheck", ["true", "false"]);

  // HTML §6.11.7: Saka shows no image in an object element.
  define("draggable", ["true", "false"], function (element) {
    var word = wordOf(element, "draggable");
    if (word === "true" || word === "false") return word === "true";
    return element instanceof HTMLImageElement || element instanceof HTMLAnchorElement && element.hasAttribute("href");
  });
})();
