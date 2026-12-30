// MARK: - Relations

// DOM §4.4
["DISCONNECTED", "PRECEDING", "FOLLOWING", "CONTAINS", "CONTAINED_BY", "IMPLEMENTATION_SPECIFIC"].forEach(function (name, index) {
  var property = { enumerable: true, value: 1 << index };
  Object.defineProperty(Node, "DOCUMENT_POSITION_" + name, property);
  Object.defineProperty(Node.prototype, "DOCUMENT_POSITION_" + name, property);
});

Node.prototype.contains = function contains(other) {
  __needArguments(arguments, 1);
  if (other === null || other === undefined) return false;
  if (!(other instanceof Node)) {
    __adoption.neededOwner(other);
    return false;
  }
  if (this === __document) return other.getRootNode() === __document;
  if (other === __document) return false;
  for (var handle = __handleOf(other); handle !== -1; handle = _getParent(handle)) if (handle === __handleOf(this)) return true;
  return false;
};

Node.prototype.compareDocumentPosition = function compareDocumentPosition(other) {
  if (!(other instanceof Node)) throw new TypeError("Not a node");
  if (this === other) return 0;
  if (this === __document || other === __document) {
    var node = this === __document ? other : this;
    if (node.getRootNode() !== __document) return this === __document ? 37 : 35;
    return this === __document ? 20 : 10;
  }
  return _comparePosition(__handleOf(this), __handleOf(other));
};

__defineOn([Node], "ownerDocument", {
  get: function () {
    if (this instanceof Document) return null;
    var element = this instanceof Attr ? __attrs.state(this).element : this;
    var owner = element ? _ownerDocument(__handleOf(element)) : -1;
    return owner === -1 ? __document : __nodes.get(owner);
  },
});

// DOM §4.4 "baseURI"
__defineOn([Node], "baseURI", {
  get: function () {
    if (!(this instanceof Document) && !(this instanceof Attr)) __handleOf(this);
    return _baseURL();
  },
});

__defineOn([Node], "lastChild", {
  get: function () {
    var nodes = this.childNodes;
    return nodes[nodes.length - 1] || null;
  },
});

Node.prototype.hasChildNodes = function hasChildNodes() {
  return this.firstChild !== null;
};

// DOM §4.2.6
__defineOn([Element, DocumentFragment, Document], "lastElementChild", {
  get: function () {
    var elements = this.children;
    return elements[elements.length - 1] || null;
  },
});

__defineOn([Element, DocumentFragment, Document], "childElementCount", {
  get: function () { return this.children.length; },
});

// DOM §4.2.7
[["previousElementSibling", "previousSibling"], ["nextElementSibling", "nextSibling"]].forEach(function (pair) {
  __defineOn([Element, CharacterData], pair[0], {
    get: function () {
      for (var node = this[pair[1]]; node; node = node[pair[1]]) if (node instanceof Element) return node;
      return null;
    },
  });
});

// DOM §4.9
Element.prototype.closest = function closest(selectors) {
  __needArguments(arguments, 1);
  return __nodeOrNull(_closest(__handleOf(this), String(selectors), true));
};

Element.prototype.matches = function matches(selectors) {
  __needArguments(arguments, 1);
  return _closest(__handleOf(this), String(selectors), false) !== -1;
};

// MARK: - Copies

Node.prototype.cloneNode = function cloneNode(deep) {
  if (this === __document) throw __domException("NotSupportedError", "Saka cannot copy the document of the page yet.");
  if (this instanceof ShadowRoot) throw __domException("NotSupportedError", "A shadow root cannot be copied.");
  return __nodes.get(_cloneNode(__handleOf(this), !!deep));
};

// HTML §4.12.3
__defineOn([HTMLTemplateElement], "content", {
  get: function () { return __nodes.get(_templateContents(__handleOf(this))); },
});

// MARK: - Points and focus

// CSSOM View §5 and DOM §4.8 "retarget": outside a shadow tree, its host stands for what is inside.
(function () {
  function place(values) {
    __needArguments(values, 2);
    return [Number(values[0]), Number(values[1])].map(function (number) {
      if (!isFinite(number)) throw new TypeError("The place of a point must be finite");
      return number;
    });
  }

  __defineOn([Document, ShadowRoot], "elementFromPoint", {
    writable: true,
    value: function elementFromPoint(x, y) { return __shownIn(this, _elementFromPoint(...place(arguments))); },
  });

  __defineOn([Document, ShadowRoot], "elementsFromPoint", {
    writable: true,
    value: function elementsFromPoint(x, y) {
      var tree = this, shown = _elementsFromPoint(...place(arguments)).map(function (handle) { return __shownIn(tree, handle); });
      return shown.filter(function (element, index) { return element !== null && shown.indexOf(element) === index; });
    },
  });
})();

// HTML §6.6.6
__defineOn([Document, ShadowRoot], "activeElement", {
  get: function () {
    var element = __shownIn(this, _focusedElement());
    return element || (this instanceof Document ? this.body : null);
  },
});

// HTML §6.6.6
Document.prototype.hasFocus = function hasFocus() {
  __needDocument(this);
  return this === __document && _hasFocus();
};

function __shownIn(tree, handle) {
  while (handle !== -1) {
    var node = __nodes.get(handle);
    var root = node.getRootNode();
    if (root === tree) return node;
    if (!(root instanceof ShadowRoot)) return null;
    handle = _shadowHost(__handleOf(root));
  }
  return null;
}

// MARK: - Fields

// HTML §4.10.5
var __inputTypes = ("hidden text search tel url email password date month week time datetime-local number range color checkbox radio file submit image reset button").split(" ");

__defineOn([HTMLInputElement], "type", {
  get: function () {
    var type = (_getAttribute(__handleOf(this), "type") || "").toLowerCase();
    return __inputTypes.indexOf(type) === -1 ? "text" : type;
  },
  set: function (value) { _setAttribute(__handleOf(this), "type", String(value)); },
});

["name", "value"].forEach(function (name) {
  __defineOn([HTMLInputElement], name, {
    get: function () { return _getAttribute(__handleOf(this), name) || ""; },
    set: function (value) {
      var handle = __handleOf(this), text = value === null && name === "value" ? "" : String(value);
      if (name === "value") {
        _noteScriptedValue(handle);
        __mutations.silently(function () { _setAttribute(handle, name, text); });
      }
      else _setAttribute(handle, name, text);
    },
  });
});
