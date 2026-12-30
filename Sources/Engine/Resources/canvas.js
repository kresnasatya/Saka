// MARK: - WebKitCSSMatrix

// Geometry Interfaces 1 §6
Object.defineProperty(__globalThis, "WebKitCSSMatrix", { configurable: true, writable: true, value: DOMMatrix });

// MARK: - HTMLCanvasElement

// HTML §4.12.5
var __canvasContexts = new WeakMap();

HTMLCanvasElement.prototype.getContext = function getContext(type) {
  __needArguments(arguments, 1);
  if (String(type) !== "2d" || !_canvasContext(__handleOf(this), "2d")) return null;
  if (!__canvasContexts.has(this)) {
    var context = Object.create(CanvasRenderingContext2D.prototype);
    __canvasOwners.set(context, { canvas: this, handle: __handleOf(this) });
    __canvasContexts.set(this, context);
  }
  return __canvasContexts.get(this);
};

// HTML §2.3.4.2 "rules for parsing non-negative integers"
[["width", 300], ["height", 150]].forEach(function (pair) {
  __defineOn([HTMLCanvasElement], pair[0], {
    get: function () {
      var match = /^[\t\n\f\r ]*(?:\+?(\d+)|-0+(?!\d))/.exec(_getAttribute(__handleOf(this), pair[0]) || "");
      var number = match ? Number(match[1] || 0) : pair[1];
      return number > 2147483647 ? pair[1] : number;
    },
    set: function (value) {
      value = value >>> 0;
      _setAttribute(__handleOf(this), pair[0], String(value > 2147483647 ? pair[1] : value));
    },
  });
});

// HTML §4.12.5 "toDataURL()"
HTMLCanvasElement.prototype.toDataURL = function toDataURL(type, quality) {
  __handleOf(this);
  __needReadable(__handleOf(this));
  return _canvasDataURL(__handleOf(this), type === undefined ? "" : String(type), typeof quality === "number" ? quality : -1);
};

// HTML §4.12.5.6
function __needReadable(handle) {
  if (!_canvasIsClean(handle)) throw __domException("SecurityError", "The canvas holds an image of another site.");
}

// MARK: - CanvasRenderingContext2D

var __canvasOwners = new WeakMap();

function __canvasOf(context) {
  var own = __canvasOwners.get(context);
  if (!own) throw new TypeError("Not a CanvasRenderingContext2D");
  return own.handle;
}

function __finiteNumbers(values, count) {
  __needArguments(values, count);
  var numbers = Array.prototype.slice.call(values, 0, count).map(Number);
  return numbers.every(isFinite) ? numbers : null;
}

// Web IDL §3.2.4.9 "[EnforceRange]"
function __wholeNumbers(values, count) {
  __needArguments(values, count);
  return Array.prototype.slice.call(values, 0, count).map(function (value) {
    value = Math.trunc(Number(value));
    if (!(Math.abs(value) <= 2147483647)) throw new TypeError("The value is not in the range of a number of pixels");
    return value + 0;
  });
}

// HTML §4.12.5.1
__exposeClass(class CanvasRenderingContext2D {
  constructor() { throw new TypeError("Illegal constructor"); }

  get canvas() {
    __canvasOf(this);
    return __canvasOwners.get(this).canvas;
  }

  // HTML §4.12.5.1: Saka takes no settings from the page, so every canvas has these.
  getContextAttributes() {
    __canvasOf(this);
    return { alpha: true, colorSpace: "srgb", colorType: "unorm8", desynchronized: false, toneMapping: { mode: "standard" }, willReadFrequently: false };
  }

  save() { _canvasState(__canvasOf(this), "save"); }
  restore() { _canvasState(__canvasOf(this), "restore"); }

  // MARK: - Transform

  // HTML §4.12.5.1.8
  translate(x, y) { __turnCanvas(this, "translate", arguments, 2); }
  scale(x, y) { __turnCanvas(this, "scale", arguments, 2); }
  rotate(angle) { __turnCanvas(this, "rotate", arguments, 1); }
  transform(a, b, c, d, e, f) { __turnCanvas(this, "transform", arguments, 6); }
  resetTransform() { _canvasTransform(__canvasOf(this), "reset", []); }

  setTransform(a, b, c, d, e, f) {
    var numbers = arguments.length < 2 ? __matrices.fromInit(a).numbers : null;
    __turnCanvas(this, "setTransform", numbers ? __matrices.flat.map(function (place) { return numbers[place]; }) : arguments, 6);
  }

  getTransform() { return new DOMMatrix(_canvasMatrix(__canvasOf(this))); }

  // MARK: - Rectangles

  fillRect(x, y, width, height) { __drawCanvasRect(this, "fill", arguments); }
  clearRect(x, y, width, height) { __drawCanvasRect(this, "clear", arguments); }
  strokeRect(x, y, width, height) { __drawCanvasRect(this, "stroke", arguments); }

  // MARK: - Paths

  // HTML §4.12.5.1.6
  beginPath() { _canvasPath(__canvasOf(this), "begin", []); }
  closePath() { _canvasPath(__canvasOf(this), "close", []); }
  moveTo(x, y) { __addToPath(this, "move", arguments, 2); }
  lineTo(x, y) { __addToPath(this, "line", arguments, 2); }
  quadraticCurveTo(controlX, controlY, x, y) { __addToPath(this, "quadratic", arguments, 4); }
  bezierCurveTo(control1X, control1Y, control2X, control2Y, x, y) { __addToPath(this, "bezier", arguments, 6); }
  rect(x, y, width, height) { __addToPath(this, "rect", arguments, 4); }

  arc(x, y, radius, startAngle, endAngle, counterclockwise) {
    __needArguments(arguments, 5);
    this.ellipse(x, y, radius, radius, 0, startAngle, endAngle, counterclockwise);
  }

  ellipse(x, y, radiusX, radiusY, rotation, startAngle, endAngle, counterclockwise) {
    var handle = __canvasOf(this), numbers = __finiteNumbers(arguments, 7);
    if (!numbers) return;
    if (numbers[2] < 0 || numbers[3] < 0) throw __domException("IndexSizeError", "The radius is negative.");
    _canvasPath(handle, counterclockwise ? "arcBack" : "arc", numbers);
  }

  stroke() { _canvasPaint(__canvasOf(this), "stroke"); }

  fill(rule) {
    if (rule !== undefined && rule !== "nonzero" && rule !== "evenodd") throw new TypeError("'" + rule + "' is not a fill rule");
    _canvasPaint(__canvasOf(this), rule === "evenodd" ? "fillEvenOdd" : "fill");
  }

  // MARK: - Text

  // HTML §4.12.5.1.12
  fillText(text, x, y) { __drawCanvasText(this, "fill", arguments); }
  strokeText(text, x, y) { __drawCanvasText(this, "stroke", arguments); }

  measureText(text) {
    var handle = __canvasOf(this);
    __needArguments(arguments, 1);
    var metrics = Object.create(TextMetrics.prototype);
    __textMetrics.set(metrics, _canvasTextMetrics(handle, __canvasText(text)));
    return metrics;
  }

  // MARK: - Images

  // HTML §4.12.5.1.15
  drawImage(image) {
    var handle = __canvasOf(this), source = __adoption.handleHere(image);
    if (source === -1) return;
    var numbers = Array.prototype.slice.call(arguments, 1).map(Number);
    var mode = { 2: "at", 4: "scale", 8: "crop" }[numbers.length];
    if (mode && numbers.every(isFinite)) _canvasDrawImage(handle, source, mode, numbers);
  }

  // MARK: - Pixels

  // HTML §4.12.5.1.16
  createImageData(first, second) {
    __canvasOf(this);
    __needArguments(arguments, 1);
    if (__imageData.has(first)) return new ImageData(first.width, first.height);
    var size = __wholeNumbers(arguments, 2);
    return new ImageData(Math.abs(size[0]), Math.abs(size[1]));
  }

  getImageData(left, top, width, height) {
    var handle = __canvasOf(this), area = __wholeNumbers(arguments, 4);
    if (area[2] === 0 || area[3] === 0) throw __domException("IndexSizeError", "The area is empty.");
    __needReadable(handle);
    var image = new ImageData(Math.abs(area[2]), Math.abs(area[3]));
    var pixels = _canvasPixels(handle, [Math.min(area[0], area[0] + area[2]), Math.min(area[1], area[1] + area[3]), image.width, image.height]);
    new Uint32Array(image.data.buffer).set(pixels);
    return image;
  }

  putImageData(image, left, top) {
    var handle = __canvasOf(this);
    __needArguments(arguments, 3);
    var state = __imageData.stateOf(image), place = __wholeNumbers([left, top], 2);
    var part = arguments.length < 7 ? [0, 0, state.width, state.height] : __wholeNumbers(Array.prototype.slice.call(arguments, 3, 7), 4);
    var x = __overlap(part[0], part[2], state.width), y = __overlap(part[1], part[3], state.height);
    if (x.size <= 0 || y.size <= 0 || state.data.length === 0) return;
    var all = new Uint32Array(state.data.buffer.slice(state.data.byteOffset, state.data.byteOffset + state.data.byteLength)), pixels = [];
    for (var row = y.start; row < y.start + y.size; row++) {
      for (var column = x.start; column < x.start + x.size; column++) pixels.push(all[row * state.width + column]);
    }
    _canvasPutPixels(handle, [place[0] + x.start, place[1] + y.start, x.size, y.size], pixels);
  }

  get [Symbol.toStringTag]() { return "CanvasRenderingContext2D"; }
});

function __turnCanvas(context, name, values, count) {
  var handle = __canvasOf(context), numbers = __finiteNumbers(values, count);
  if (numbers) _canvasTransform(handle, name, numbers);
}

function __drawCanvasRect(context, name, values) {
  var handle = __canvasOf(context), numbers = __finiteNumbers(values, 4);
  if (numbers) _canvasRect(handle, name, numbers);
}

function __drawCanvasText(context, name, values) {
  var handle = __canvasOf(context);
  __needArguments(values, 3);
  var place = [Number(values[1]), Number(values[2])];
  if (place.every(isFinite)) _canvasText(handle, name, __canvasText(values[0]), place);
}

function __addToPath(context, name, values, count) {
  var handle = __canvasOf(context), numbers = __finiteNumbers(values, count);
  if (numbers) _canvasPath(handle, name, numbers);
}

// HTML §4.12.5.1.12 "text preparation algorithm"
function __canvasText(text) {
  return String(text).replace(/[\t\n\f\r]/g, " ");
}

function __overlap(start, size, limit) {
  var from = Math.max(size < 0 ? start + size : start, 0), to = Math.min(size < 0 ? start : start + size, limit);
  return { start: from, size: to - from };
}

// MARK: - Styles

["fillStyle", "strokeStyle", "lineWidth", "font"].forEach(function (name) {
  __defineOn([CanvasRenderingContext2D], name, {
    get: function () {
      var handle = __canvasOf(this), stored = _canvasStyleGet(handle, name);
      return name === "lineWidth" ? parseFloat(stored) : __paintFromStored(handle, stored);
    },
    set: function (value) { _canvasStyleSet(__canvasOf(this), name, String(value)); },
  });
});

// MARK: - CanvasGradient

// HTML §4.12.5.1.10
var __gradients = new WeakMap();

__exposeClass(class CanvasGradient {
  constructor() { throw new TypeError("Illegal constructor"); }

  addColorStop(offset, color) {
    var own = __gradients.get(this);
    if (!own) throw new TypeError("Not a CanvasGradient");
    __needArguments(arguments, 2);
    var error = _canvasGradientStop(own.handle, own.id, Number(offset), String(color));
    if (error) throw __domException(error, "The color stop cannot be used.");
  }

  toString() {
    var own = __gradients.get(this);
    return own ? "--gradient--" + own.id : "[object CanvasGradient]";
  }

  get [Symbol.toStringTag]() { return "CanvasGradient"; }
});

function __makeGradient(handle, id) {
  var gradient = Object.create(CanvasGradient.prototype);
  __gradients.set(gradient, { handle: handle, id: id });
  return gradient;
}

function __paintFromStored(handle, stored) {
  return stored.indexOf("--gradient--") === 0 ? __makeGradient(handle, parseInt(stored.slice(12), 10)) : stored;
}

[["createLinearGradient", "linear", 4], ["createRadialGradient", "radial", 6]].forEach(function (item) {
  __defineOn([CanvasRenderingContext2D], item[0], {
    writable: true,
    value: function () {
      var handle = __canvasOf(this), numbers = __finiteNumbers(arguments, item[2]);
      if (!numbers) throw new TypeError("The place of a gradient must be finite");
      return __makeGradient(handle, _canvasCreateGradient(handle, item[1], numbers));
    },
  });
});

// MARK: - TextMetrics

// HTML §4.12.5.1.12
var __textMetrics = new WeakMap();

__exposeClass(class TextMetrics {
  constructor() { throw new TypeError("Illegal constructor"); }
  get [Symbol.toStringTag]() { return "TextMetrics"; }
});

["width", "actualBoundingBoxLeft", "actualBoundingBoxRight", "fontBoundingBoxAscent", "fontBoundingBoxDescent", "actualBoundingBoxAscent", "actualBoundingBoxDescent", "emHeightAscent", "emHeightDescent",
  "hangingBaseline", "alphabeticBaseline", "ideographicBaseline"].forEach(function (name, index) {
  __defineOn([TextMetrics], name, {
    get: function () {
      var numbers = __textMetrics.get(this);
      if (!numbers) throw new TypeError("Not a TextMetrics");
      return numbers[index];
    },
  });
});
