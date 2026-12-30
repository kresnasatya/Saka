// MARK: - DocumentType

// DOM §4.6
[["name", "name"], ["publicId", "publicId"], ["systemId", "systemId"]].forEach(function (pair) {
  __defineOn([DocumentType], pair[0], { get: function () { return _doctype(__handleOf(this))[pair[1]]; } });
});
__defineOn([DocumentType], "textContent", { get: function () { return null; }, set: function () {} });

__defineOnDocument("doctype", function () { return __nodeOrNull(_pageDoctype()); }, function (other) {
  return __childNodesOf(other).find(function (node) { return node instanceof DocumentType; }) || null;
});

// HTML §3.1.4
__defineOnDocument("lastModified", function () { return _lastModified(true); }, function () { return _lastModified(false); });

// DOM §4.5
Document.prototype.createCDATASection = function createCDATASection(data) {
  __needDocument(this);
  __needArguments(arguments, 1);
  throw __domException("NotSupportedError", "An HTML document has no CDATA sections.");
};

// DOM §4.5: an HTML document without a doctype is an old page.
(function () {
  function modeOf(document) {
    var type = document.doctype;
    return !type || _doctype(__handleOf(type)).mode === "quirks" ? "BackCompat" : "CSS1Compat";
  }
  __defineOnDocument("compatMode", function () { return modeOf(__document); }, modeOf);
})();

// MARK: - DOMImplementation

var __implementations = (function () {
  var owners = new WeakMap();
  var made = new WeakMap();
  return {
    owner: function (implementation) {
      if (!owners.has(implementation)) throw new TypeError("Not a DOMImplementation");
      return owners.get(implementation);
    },
    of: function (owner) {
      if (!made.has(owner)) {
        var implementation = Object.create(DOMImplementation.prototype);
        owners.set(implementation, owner);
        made.set(owner, implementation);
      }
      return made.get(owner);
    },
  };
})();

// DOM §4.5.1
__exposeClass(class DOMImplementation {
  constructor() { throw new TypeError("Illegal constructor"); }

  createDocumentType(name, publicId, systemId) {
    var owner = __implementations.owner(this);
    __needArguments(arguments, 3);
    name = `${name}`;
    // DOM §1.4 "valid doctype name"
    if (/[\t\n\f\r \0>]/.test(name)) throw __domException("InvalidCharacterError", "The name is not a valid doctype name.");
    return __ownedBy(owner, __nodes.get(_createDoctype(name, `${publicId}`, `${systemId}`)));
  }

  createDocument() {
    __implementations.owner(this);
    throw __domException("NotSupportedError", "Saka cannot make XML documents yet.");
  }

  createHTMLDocument(title) {
    __implementations.owner(this);
    title = title === undefined ? undefined : `${title}`;
    var made = __nodes.get(_parseDocument("<!DOCTYPE html><html><head></head><body></body></html>"));
    if (title !== undefined) _setTitleIn(__handleOf(__rootOf(made)), title);
    return made;
  }

  hasFeature() {
    __implementations.owner(this);
    return true;
  }

  get [Symbol.toStringTag]() { return "DOMImplementation"; }
});

__defineOnDocument("implementation", function () { return __implementations.of(__document); }, function (other) { return __implementations.of(other); });

// MARK: - DOMParser

// HTML §8.5.1
(function () {
  var parsers = new WeakSet();
  var xmlTypes = ["text/xml", "application/xml", "application/xhtml+xml", "image/svg+xml"];

  __exposeClass(class DOMParser {
    constructor() { parsers.add(this); }

    parseFromString(markup, type) {
      if (!parsers.has(this)) throw new TypeError("Not a DOMParser");
      __needArguments(arguments, 2);
      markup = `${markup}`;
      type = `${type}`;
      if (xmlTypes.indexOf(type) !== -1) throw __domException("NotSupportedError", "Saka cannot parse XML yet.");
      if (type !== "text/html") throw new TypeError("'" + type + "' is not a type of document");
      return __nodes.get(_parseDocument(markup));
    }

    get [Symbol.toStringTag]() { return "DOMParser"; }
  });
})();
