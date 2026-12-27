// MARK: - Node

Object.setPrototypeOf(Node, EventTarget);
Object.setPrototypeOf(Node.prototype, EventTarget.prototype);

// Every node object has a handle of its own. Whatever else asks for one is not a node of this page.
Object.defineProperty(Node.prototype, "handle", {
  configurable: false,
  get: function () { throw new TypeError("Not a node of this page"); },
});

var __nodeInterfaces = [Node];

// DOM §4.4
["ELEMENT", "ATTRIBUTE", "TEXT", "CDATA_SECTION", "ENTITY_REFERENCE", "ENTITY", "PROCESSING_INSTRUCTION", "COMMENT", "DOCUMENT", "DOCUMENT_TYPE", "DOCUMENT_FRAGMENT", "NOTATION"].forEach(function (name, index) {
  [Node, Node.prototype].forEach(function (object) { Object.defineProperty(object, name + "_NODE", { enumerable: true, value: index + 1 }); });
});

function __exposeNodeInterface(constructor) {
  var name = constructor.name;
  Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, get: function () { return name; } });
  __exposeClass(constructor);
  __nodeInterfaces.push(constructor);
  return constructor;
}

function __makeInterface(name, parent) {
  return __exposeNodeInterface({
    [name]: class extends parent {
      constructor() {
        throw new TypeError("Illegal constructor");
      }
    },
  }[name]);
}

function __defineOn(constructors, name, property) {
  constructors.forEach(function (constructor) {
    Object.defineProperty(constructor.prototype, name, Object.assign({ configurable: true, enumerable: true }, property));
  });
}

// MARK: - Text and comments

// DOM §4.10
__makeInterface("CharacterData", Node);

// DOM §4.11
__exposeNodeInterface(class Text extends CharacterData {
  constructor(data) {
    return __nodes.get(_createText(data === undefined ? "" : String(data)));
  }
});

// DOM §4.14
__exposeNodeInterface(class Comment extends CharacterData {
  constructor(data) {
    return __nodes.get(_createComment(data === undefined ? "" : String(data)));
  }
});

// MARK: - Documents

// DOM §4.5
__exposeNodeInterface(class Document extends Node {
  constructor() {
    throw __domException("NotSupportedError", "Saka cannot make XML documents yet.");
  }
});

// DOM §4.6
__makeInterface("DocumentType", Node);

// MARK: - Fragments

// DOM §4.7
__exposeNodeInterface(class DocumentFragment extends Node {
  constructor() {
    return __nodes.get(_createFragment());
  }

  getElementById(id) {
    return __nodeOrNull(_elementByIDInside(this.handle, String(id)));
  }
});

// DOM §4.8
__makeInterface("ShadowRoot", DocumentFragment);

// MARK: - Elements

// DOM §4.9, HTML §3.2.2, SVG 2 §4.6 and MathML Core §2.1.6
__makeInterface("Element", Node);
__makeInterface("HTMLElement", Element);
__makeInterface("SVGElement", Element);
__makeInterface("MathMLElement", Element);
__makeInterface("HTMLUnknownElement", HTMLElement);
__makeInterface("HTMLMediaElement", HTMLElement);

// HTML §3.2.6 and CSSOM §6.7: what elements of all three languages can do.
var __pageElements = [HTMLElement, SVGElement, MathMLElement];

var __prototypeOfKind = (function () {
  var prototypes = { __proto__: null, "#text": Text.prototype, "#comment": Comment.prototype, "#fragment": DocumentFragment.prototype,
    "#shadow": ShadowRoot.prototype, "#document": Document.prototype, "#doctype": DocumentType.prototype };

  function assign(interface, names, parent) {
    var prototype = (interface ? __makeInterface("HTML" + interface + "Element", parent || HTMLElement) : HTMLElement).prototype;
    names.split(" ").forEach(function (name) { prototypes[name] = prototype; });
  }

  // HTML §3.2.2 "element interface"
  assign(null, "abbr acronym address article aside b basefont bdi bdo big center cite code dd dfn dt em figcaption figure footer header hgroup i kbd main mark "
    + "nav nobr noembed noframes noscript plaintext rb rp rt rtc ruby s samp search section small strike strong sub summary sup tt u var wbr");
  [
    ["Anchor", "a"], ["Area", "area"], ["BR", "br"], ["Base", "base"], ["Body", "body"], ["Button", "button"], ["Canvas", "canvas"], ["DList", "dl"],
    ["Data", "data"], ["DataList", "datalist"], ["Details", "details"], ["Dialog", "dialog"], ["Directory", "dir"], ["Div", "div"], ["Embed", "embed"],
    ["FieldSet", "fieldset"], ["Font", "font"], ["Form", "form"], ["Frame", "frame"], ["FrameSet", "frameset"], ["HR", "hr"], ["Head", "head"],
    ["Heading", "h1 h2 h3 h4 h5 h6"], ["Html", "html"], ["IFrame", "iframe"], ["Image", "img"], ["Input", "input"], ["LI", "li"], ["Label", "label"],
    ["Legend", "legend"], ["Link", "link"], ["Map", "map"], ["Marquee", "marquee"], ["Menu", "menu"], ["Meta", "meta"], ["Meter", "meter"], ["Mod", "del ins"],
    ["OList", "ol"], ["Object", "object"], ["OptGroup", "optgroup"], ["Option", "option"], ["Output", "output"], ["Paragraph", "p"], ["Param", "param"],
    ["Picture", "picture"], ["Pre", "listing pre xmp"], ["Progress", "progress"], ["Quote", "blockquote q"], ["Script", "script"], ["Select", "select"],
    ["Slot", "slot"], ["Source", "source"], ["Span", "span"], ["Style", "style"], ["TableCaption", "caption"], ["TableCell", "td th"],
    ["TableCol", "col colgroup"], ["Table", "table"], ["TableRow", "tr"], ["TableSection", "tbody tfoot thead"], ["Template", "template"],
    ["TextArea", "textarea"], ["Time", "time"], ["Title", "title"], ["Track", "track"], ["UList", "ul"],
  ].forEach(function (row) { assign(row[0], row[1]); });
  assign("Audio", "audio", HTMLMediaElement);
  assign("Video", "video", HTMLMediaElement);

  // An HTML element is known by its tag name. Any other element has its language, a space and its name.
  return function (kind) {
    var space = kind.indexOf(" ");
    if (space === 0) return Element.prototype;
    if (space > 0) return (kind.slice(0, space) === "svg" ? SVGElement : MathMLElement).prototype;
    return prototypes[kind] || (kind.indexOf("-") > 0 ? HTMLElement : HTMLUnknownElement).prototype;
  };
})();

// MARK: - Document

document = Object.create(Document.prototype);
var __document = document;

// The document of the page has no node of its own. Any other one is a node with a handle.
function __isOtherDocument(object) {
  return object instanceof Document && object !== __document && __nodes.has(object);
}

function __needDocument(object) {
  if (object !== __document && !__isOtherDocument(object)) throw new TypeError("Not a document of this page");
}

function __defineOnDocument(name, ofPage, ofOther, set) {
  __defineOn([Document], name, {
    get: function () {
      __needDocument(this);
      return this === __document ? ofPage() : ofOther(this);
    },
    set: set && function (value) {
      __needDocument(this);
      set(value, this);
    },
  });
}

function __defineDocumentEdit(name, onPage) {
  __defineOn([Document], name, {
    writable: true,
    value: {
      [name]: function () {
        __needDocument(this);
        return (this === __document ? onPage : __parentMembers[name] || Node.prototype[name]).apply(this, arguments);
      },
    }[name],
  });
}

function __nothing() { return null; }

function __rootOf(other) {
  var elements = _children(other.handle);
  return elements.length ? __nodes.get(elements[0]) : null;
}

function __childOfRoot(other, tags) {
  var root = __rootOf(other);
  return root && __childNodesOf(root).find(function (node) { return node instanceof HTMLElement && tags.indexOf(_tagName(node.handle)) !== -1; }) || null;
}

function __ownedBy(owner, node) {
  if (owner !== __document) _setOwnerDocument(node.handle, owner.handle);
  return node;
}

function __isTreeNode(value) {
  return value instanceof Node && value !== __document && !(value instanceof Attr);
}

// DOM §4.2.3 "ensure pre-insert validity": a document has one root element and no text.
function __refuseInDocument(node) {
  __needDocument(this);
  __adoption.neededOwner(node);
  if (node.nodeType === 8) throw __domException("NotSupportedError", "Saka cannot keep a comment outside the root element yet.");
  throw __domException("HierarchyRequestError", "The document already has its root element.");
}

__defineDocumentEdit("appendChild", __refuseInDocument);
__defineDocumentEdit("insertBefore", __refuseInDocument);

__defineDocumentEdit("removeChild", function (child) {
  if (__handleOf(child) !== _documentElement()) throw __domException("NotFoundError", "The node is not a child of the document.");
  throw __domException("NotSupportedError", "Saka cannot remove the root element yet.");
});

__defineDocumentEdit("replaceChildren", function () {
  throw __domException("NotSupportedError", "Saka cannot replace the root element yet.");
});

["append", "prepend"].forEach(function (name) {
  __defineDocumentEdit(name, function () { __nodesToInsert(arguments).forEach(__refuseInDocument, this); });
});

__defineOnDocument("nodeType", function () { return 9; }, function () { return 9; });
["parentNode", "previousSibling", "nextSibling"].forEach(function (name) { __defineOnDocument(name, __nothing, __nothing); });
__defineOnDocument("firstChild", function () { return __nodeOrNull(_documentElement()); }, function (other) { return __nodeOrNull(_firstChild(other.handle)); });
__defineOnDocument("firstElementChild", function () { return __nodeOrNull(_documentElement()); }, __rootOf);
[["childNodes", "nodes", _childNodes], ["children", "elements", _children]].forEach(function (row) {
  function list(owner, read) { return __nodeLists.ownedBy(owner, row[0], function () { return __nodeLists[row[1]](read); }); }
  __defineOnDocument(row[0], function () { return list(__document, function () { return [_documentElement()]; }); }, function (other) {
    return list(other, function () { return row[2](other.handle); });
  });
});

// DOM §4.4 "textContent": a document has none, and setting it does nothing.
__defineOnDocument("textContent", __nothing, __nothing, function () {});
