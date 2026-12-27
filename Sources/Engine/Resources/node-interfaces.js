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
    "#shadow": ShadowRoot.prototype };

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

// DOM §4.5
__exposeNodeInterface(class Document extends Node {
  constructor() {
    throw __domException("NotSupportedError", "Saka cannot make another document yet.");
  }
});

document = Object.create(Document.prototype);
var __document = document;

function __needDocument(object) {
  if (object !== __document) throw new TypeError("Not the document of this page");
}

function __defineOnDocument(name, get, set) {
  __defineOn([Document], name, {
    get: function () {
      __needDocument(this);
      return get();
    },
    set: set && function (value) {
      __needDocument(this);
      set(value);
    },
  });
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

__defineOn([Document], "appendChild", { value: __refuseInDocument, writable: true });
__defineOn([Document], "insertBefore", { value: __refuseInDocument, writable: true });

__defineOn([Document], "removeChild", {
  writable: true,
  value: function removeChild(child) {
    __needDocument(this);
    if (__handleOf(child) !== _documentElement()) throw __domException("NotFoundError", "The node is not a child of the document.");
    throw __domException("NotSupportedError", "Saka cannot remove the root element yet.");
  },
});

__defineOn([Document], "replaceChildren", {
  writable: true,
  value: function replaceChildren() {
    __needDocument(this);
    throw __domException("NotSupportedError", "Saka cannot replace the root element yet.");
  },
});

__defineOnDocument("nodeType", function () { return 9; });
["parentNode", "previousSibling", "nextSibling"].forEach(function (name) {
  __defineOnDocument(name, function () { return null; });
});
["firstChild", "firstElementChild"].forEach(function (name) {
  __defineOnDocument(name, function () { return __nodeOrNull(_documentElement()); });
});
[["childNodes", "nodes"], ["children", "elements"]].forEach(function (pair) {
  __defineOnDocument(pair[0], function () {
    return __nodeLists.ownedBy(__document, pair[0], function () { return __nodeLists[pair[1]](function () { return [_documentElement()]; }); });
  });
});

// DOM §4.4 "textContent": a document has none, and setting it does nothing.
__defineOnDocument("textContent", function () { return null; }, function () {});
