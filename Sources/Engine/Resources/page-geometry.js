// MARK: - Element geometry

// CSSOM View §6
Element.prototype.getBoundingClientRect = function getBoundingClientRect() {
  var values = _boundingRect(this.handle);
  return new __DOMRect(values[0], values[1], values[2], values[3]);
};

var __DOMRect = DOMRect;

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
__defineOnDocument("hidden", function () { return !_isPageVisible(); });
__defineOnDocument("visibilityState", function () { return _isPageVisible() ? "visible" : "hidden"; });
__defineHandlers(Document.prototype, ["visibilitychange"]);

function __dispatchVisibilityChange() {
  __fire(__document, new Event("visibilitychange", { bubbles: true }));
}
