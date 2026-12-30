// MARK: - Element geometry

// CSSOM View §6
Element.prototype.getBoundingClientRect = function getBoundingClientRect() {
  var values = _boundingRect(__handleOf(this));
  return new __DOMRect(values[0], values[1], values[2], values[3]);
};

var __DOMRect = DOMRect;

// Geometry Interfaces 1 §4
__exposeClass(class DOMRectList {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get length() { return __rectLists.of(this).length; }

  item(index) {
    var rects = __rectLists.of(this);
    __needArguments(arguments, 1);
    return rects[index >>> 0] || null;
  }

  get [Symbol.toStringTag]() { return "DOMRectList"; }
});

DOMRectList.prototype[Symbol.iterator] = Array.prototype.values;

var __rectLists = (function () {
  var lists = new WeakMap();
  return {
    of: function (list) {
      if (!lists.has(list)) throw new TypeError("Not a DOMRectList");
      return lists.get(list);
    },
    make: function (rects) {
      var list = Object.create(DOMRectList.prototype);
      lists.set(list, rects);
      rects.forEach(function (rect, index) { Object.defineProperty(list, index, { configurable: true, enumerable: true, value: rect }); });
      return list;
    },
  };
})();

// CSSOM View §6
Element.prototype.getClientRects = function getClientRects() {
  return __rectLists.make(__rectsFrom(_clientRects(__handleOf(this))));
};

function __rectsFrom(values) {
  var rects = [];
  for (var i = 0; i < values.length; i += 4) rects.push(new __DOMRect(values[i], values[i + 1], values[i + 2], values[i + 3]));
  return rects;
}

// CSSOM View §6.1
(function () {
  var words = { behavior: ["auto", "instant", "smooth"], block: ["start", "center", "end", "nearest"], inline: ["start", "center", "end", "nearest"], container: ["all", "nearest"] };

  function wordOf(options, name, usual) {
    if (options[name] === undefined) return usual;
    var word = `${options[name]}`;
    if (words[name].indexOf(word) === -1) throw new TypeError("'" + word + "' is not a value of " + name);
    return word;
  }

  Element.prototype.scrollIntoView = function scrollIntoView(options) {
    var handle = __handleOf(this);
    var given = Object(options) === options ? options : {};
    var behavior = wordOf(given, "behavior", "auto"), block = wordOf(given, "block", options === false ? "end" : "start");
    var container = wordOf(given, "container", "all");
    wordOf(given, "inline", "nearest");
    _scrollIntoView(handle, block, behavior === "smooth", container === "nearest");
  };
})();

// MARK: - Window geometry

// CSSOM View §4
[["innerWidth", 0], ["innerHeight", 1], ["scrollX", 2], ["pageXOffset", 2], ["scrollY", 3], ["pageYOffset", 3]].forEach(function (pair) {
  Object.defineProperty(__globalThis, pair[0], {
    configurable: true,
    enumerable: true,
    get: function () { return _windowGeometry()[pair[1]]; },
    set: function (value) { Object.defineProperty(__globalThis, pair[0], { configurable: true, enumerable: true, writable: true, value: value }); },
  });
});

// MARK: - Page visibility

// HTML §6.2
__defineOnDocument("hidden", function () { return !_isPageVisible(); }, function () { return true; });
__defineOnDocument("visibilityState", function () { return _isPageVisible() ? "visible" : "hidden"; }, function () { return "hidden"; });
__defineHandlers(Document.prototype, ["visibilitychange"]);

function __dispatchVisibilityChange() {
  // Screen Orientation §8.5
  __screenOrientation.update();
  __fire(__document, new Event("visibilitychange", { bubbles: true }));
}
