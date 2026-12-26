// MARK: - DOMRect

// Geometry Interfaces 1 §3
var __rects = new WeakMap();

function __rectValues(rect) {
  var values = __rects.get(rect);
  if (!values) throw new TypeError("Not a DOMRect");
  return values;
}

__exposeClass(class DOMRectReadOnly {
  constructor(x, y, width, height) {
    __rects.set(this, [x, y, width, height].map(function (value) { return value === undefined ? 0 : Number(value); }));
  }

  static fromRect(other) {
    other = other || {};
    return new DOMRectReadOnly(other.x, other.y, other.width, other.height);
  }

  get top() { return __edge(this, 1, Math.min); }
  get right() { return __edge(this, 0, Math.max); }
  get bottom() { return __edge(this, 1, Math.max); }
  get left() { return __edge(this, 0, Math.min); }

  toJSON() {
    var rect = this;
    var result = {};
    ["x", "y", "width", "height", "top", "right", "bottom", "left"].forEach(function (name) { result[name] = rect[name]; });
    return result;
  }
});

__exposeClass(class DOMRect extends DOMRectReadOnly {
  static fromRect(other) {
    other = other || {};
    return new DOMRect(other.x, other.y, other.width, other.height);
  }
});

function __edge(rect, axis, pick) {
  var values = __rectValues(rect);
  return pick(values[axis], values[axis] + values[axis + 2]);
}

["x", "y", "width", "height"].forEach(function (name, index) {
  function get() { return __rectValues(this)[index]; }
  Object.defineProperty(DOMRectReadOnly.prototype, name, { configurable: true, enumerable: true, get: get });
  Object.defineProperty(DOMRect.prototype, name, {
    configurable: true, enumerable: true, get: get, set: function (value) { __rectValues(this)[index] = Number(value); },
  });
});

[DOMRectReadOnly, DOMRect].forEach(function (constructor) {
  Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: constructor.name });
});
