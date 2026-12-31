// MARK: - WebKitCSSMatrix

// Geometry Interfaces 1 §6
Object.defineProperty(__globalThis, "WebKitCSSMatrix", { configurable: true, writable: true, value: DOMMatrix });

// MARK: - HTMLCanvasElement

// HTML §4.12.5: a canvas has one context, which it keeps when it moves to another page. The record of a
// context says which page has the canvas now, and all pages it was in share that record.
var __canvases = (function () {
  var contexts = new WeakMap();
  var records = new WeakMap();
  var calls = {
    createGradient: _canvasCreateGradient,
    drawImage: _canvasDrawImage,
    gradientStop: _canvasGradientStop,
    isClean: _canvasIsClean,
    matrix: _canvasMatrix,
    paint: _canvasPaint,
    path: _canvasPath,
    pixels: _canvasPixels,
    putPixels: _canvasPutPixels,
    rect: _canvasRect,
    state: _canvasState,
    styleGet: _canvasStyleGet,
    styleSet: _canvasStyleSet,
    text: _canvasText,
    textMetrics: _canvasTextMetrics,
    transform: _canvasTransform,
  };

  function place(record, handle) {
    record.handle = handle;
    record.calls = calls;
    record.imageHandle = __adoption.handleHere;
  }

  function recordOf(context) {
    var record = records.get(context);
    if (!record) throw new TypeError("Not a CanvasRenderingContext2D");
    return record;
  }

  return {
    recordOf: recordOf,
    contextOf: function (canvas) {
      if (!contexts.has(canvas)) {
        var context = Object.create(CanvasRenderingContext2D.prototype), record = { canvas: canvas };
        place(record, __handleOf(canvas));
        records.set(context, record);
        contexts.set(canvas, context);
      }
      return contexts.get(canvas);
    },
    release: function (canvas) {
      var context = contexts.get(canvas);
      contexts.delete(canvas);
      return context && { context: context, record: recordOf(context) };
    },
    receive: function (canvas, handle, source) {
      var moved = source.__canvases.release(canvas);
      if (!moved) return;
      place(moved.record, handle);
      records.set(moved.context, moved.record);
      contexts.set(canvas, moved.context);
    },
  };
})();

HTMLCanvasElement.prototype.getContext = function getContext(type) {
  __needArguments(arguments, 1);
  if (String(type) !== "2d" || !_canvasContext(__handleOf(this), "2d")) return null;
  return __canvases.contextOf(this);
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
  var handle = __handleOf(this);
  __needReadable(_canvasIsClean(handle));
  return _canvasDataURL(handle, type === undefined ? "" : String(type), typeof quality === "number" ? quality : -1);
};

// HTML §4.12.5.6
function __needReadable(isClean) {
  if (!isClean) throw __domException("SecurityError", "The canvas holds an image of another site.");
}

// MARK: - CanvasRenderingContext2D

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
    return __canvases.recordOf(this).canvas;
  }

  // HTML §4.12.5.1: Saka takes no settings from the page, so every canvas has these.
  getContextAttributes() {
    __canvases.recordOf(this);
    return { alpha: true, colorSpace: "srgb", colorType: "unorm8", desynchronized: false, toneMapping: { mode: "standard" }, willReadFrequently: false };
  }

  save() { __changeCanvasState(this, "save"); }
  restore() { __changeCanvasState(this, "restore"); }

  // MARK: - Transform

  // HTML §4.12.5.1.8
  translate(x, y) { __turnCanvas(this, "translate", arguments, 2); }
  scale(x, y) { __turnCanvas(this, "scale", arguments, 2); }
  rotate(angle) { __turnCanvas(this, "rotate", arguments, 1); }
  transform(a, b, c, d, e, f) { __turnCanvas(this, "transform", arguments, 6); }
  resetTransform() { __turnCanvas(this, "reset", [], 0); }

  setTransform(a, b, c, d, e, f) {
    var numbers = arguments.length < 2 ? __matrices.fromInit(a).numbers : null;
    __turnCanvas(this, "setTransform", numbers ? __matrices.flat.map(function (place) { return numbers[place]; }) : arguments, 6);
  }

  getTransform() {
    var own = __canvases.recordOf(this);
    return new DOMMatrix(own.calls.matrix(own.handle));
  }

  // MARK: - Rectangles

  fillRect(x, y, width, height) { __drawCanvasRect(this, "fill", arguments); }
  clearRect(x, y, width, height) { __drawCanvasRect(this, "clear", arguments); }
  strokeRect(x, y, width, height) { __drawCanvasRect(this, "stroke", arguments); }

  // MARK: - Paths

  // HTML §4.12.5.1.6
  beginPath() { __addToPath(this, "begin", [], 0); }
  closePath() { __addToPath(this, "close", [], 0); }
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
    var own = __canvases.recordOf(this), numbers = __finiteNumbers(arguments, 7);
    if (!numbers) return;
    if (numbers[2] < 0 || numbers[3] < 0) throw __domException("IndexSizeError", "The radius is negative.");
    own.calls.path(own.handle, counterclockwise ? "arcBack" : "arc", numbers);
  }

  stroke() { __paintCanvasPath(this, "stroke"); }

  fill(rule) {
    if (rule !== undefined && rule !== "nonzero" && rule !== "evenodd") throw new TypeError("'" + rule + "' is not a fill rule");
    __paintCanvasPath(this, rule === "evenodd" ? "fillEvenOdd" : "fill");
  }

  // MARK: - Text

  // HTML §4.12.5.1.12
  fillText(text, x, y) { __drawCanvasText(this, "fill", arguments); }
  strokeText(text, x, y) { __drawCanvasText(this, "stroke", arguments); }

  measureText(text) {
    var own = __canvases.recordOf(this);
    __needArguments(arguments, 1);
    var metrics = Object.create(TextMetrics.prototype);
    __textMetrics.set(metrics, own.calls.textMetrics(own.handle, __canvasText(text)));
    return metrics;
  }

  // MARK: - Images

  // HTML §4.12.5.1.15
  drawImage(image) {
    var own = __canvases.recordOf(this), source = own.imageHandle(image);
    if (source === -1) return;
    var numbers = Array.prototype.slice.call(arguments, 1).map(Number);
    var mode = { 2: "at", 4: "scale", 8: "crop" }[numbers.length];
    if (mode && numbers.every(isFinite)) own.calls.drawImage(own.handle, source, mode, numbers);
  }

  // MARK: - Pixels

  // HTML §4.12.5.1.16
  createImageData(first, second) {
    __canvases.recordOf(this);
    __needArguments(arguments, 1);
    if (__imageData.has(first)) return new ImageData(first.width, first.height);
    var size = __wholeNumbers(arguments, 2);
    return new ImageData(Math.abs(size[0]), Math.abs(size[1]));
  }

  getImageData(left, top, width, height) {
    var own = __canvases.recordOf(this), area = __wholeNumbers(arguments, 4);
    if (area[2] === 0 || area[3] === 0) throw __domException("IndexSizeError", "The area is empty.");
    __needReadable(own.calls.isClean(own.handle));
    var image = new ImageData(Math.abs(area[2]), Math.abs(area[3]));
    var pixels = own.calls.pixels(own.handle, [Math.min(area[0], area[0] + area[2]), Math.min(area[1], area[1] + area[3]), image.width, image.height]);
    new Uint32Array(image.data.buffer).set(pixels);
    return image;
  }

  putImageData(image, left, top) {
    var own = __canvases.recordOf(this);
    __needArguments(arguments, 3);
    var state = __imageData.stateOf(image), place = __wholeNumbers([left, top], 2);
    var part = arguments.length < 7 ? [0, 0, state.width, state.height] : __wholeNumbers(Array.prototype.slice.call(arguments, 3, 7), 4);
    var x = __overlap(part[0], part[2], state.width), y = __overlap(part[1], part[3], state.height);
    if (x.size <= 0 || y.size <= 0 || state.data.length === 0) return;
    var all = new Uint32Array(state.data.buffer.slice(state.data.byteOffset, state.data.byteOffset + state.data.byteLength)), pixels = [];
    for (var row = y.start; row < y.start + y.size; row++) {
      for (var column = x.start; column < x.start + x.size; column++) pixels.push(all[row * state.width + column]);
    }
    own.calls.putPixels(own.handle, [place[0] + x.start, place[1] + y.start, x.size, y.size], pixels);
  }

  get [Symbol.toStringTag]() { return "CanvasRenderingContext2D"; }
});

function __changeCanvasState(context, name) {
  var own = __canvases.recordOf(context);
  own.calls.state(own.handle, name);
}

function __paintCanvasPath(context, name) {
  var own = __canvases.recordOf(context);
  own.calls.paint(own.handle, name);
}

function __turnCanvas(context, name, values, count) {
  var own = __canvases.recordOf(context), numbers = __finiteNumbers(values, count);
  if (numbers) own.calls.transform(own.handle, name, numbers);
}

function __drawCanvasRect(context, name, values) {
  var own = __canvases.recordOf(context), numbers = __finiteNumbers(values, 4);
  if (numbers) own.calls.rect(own.handle, name, numbers);
}

function __drawCanvasText(context, name, values) {
  var own = __canvases.recordOf(context);
  __needArguments(values, 3);
  var place = [Number(values[1]), Number(values[2])];
  if (place.every(isFinite)) own.calls.text(own.handle, name, __canvasText(values[0]), place);
}

function __addToPath(context, name, values, count) {
  var own = __canvases.recordOf(context), numbers = __finiteNumbers(values, count);
  if (numbers) own.calls.path(own.handle, name, numbers);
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
      var own = __canvases.recordOf(this), stored = own.calls.styleGet(own.handle, name);
      return name === "lineWidth" ? parseFloat(stored) : __paintFromStored(own, stored);
    },
    set: function (value) {
      var own = __canvases.recordOf(this);
      own.calls.styleSet(own.handle, name, String(value));
    },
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
    var error = own.canvas.calls.gradientStop(own.canvas.handle, own.id, Number(offset), String(color));
    if (error) throw __domException(error, "The color stop cannot be used.");
  }

  toString() {
    var own = __gradients.get(this);
    return own ? "--gradient--" + own.id : "[object CanvasGradient]";
  }

  get [Symbol.toStringTag]() { return "CanvasGradient"; }
});

function __makeGradient(canvas, id) {
  var gradient = Object.create(CanvasGradient.prototype);
  __gradients.set(gradient, { canvas: canvas, id: id });
  return gradient;
}

function __paintFromStored(canvas, stored) {
  return stored.indexOf("--gradient--") === 0 ? __makeGradient(canvas, parseInt(stored.slice(12), 10)) : stored;
}

[["createLinearGradient", "linear", 4], ["createRadialGradient", "radial", 6]].forEach(function (item) {
  __defineOn([CanvasRenderingContext2D], item[0], {
    writable: true,
    value: function () {
      var own = __canvases.recordOf(this), numbers = __finiteNumbers(arguments, item[2]);
      if (!numbers) throw new TypeError("The place of a gradient must be finite");
      return __makeGradient(own, own.calls.createGradient(own.handle, item[1], numbers));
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
