// MARK: - DOMPoint

// Geometry Interfaces 1 §2
var __points = new WeakMap();

function __pointValues(point) {
  var values = __points.get(point);
  if (!values) throw new TypeError("Not a DOMPoint");
  return values;
}

function __pointFrom(constructor, other) {
  other = other || {};
  return new constructor(other.x, other.y, other.z, other.w);
}

__exposeClass(class DOMPointReadOnly {
  constructor(x, y, z, w) {
    __points.set(this, [x, y, z, w].map(function (value, index) { return value === undefined ? (index === 3 ? 1 : 0) : Number(value); }));
  }

  static fromPoint(other) { return __pointFrom(DOMPointReadOnly, other); }

  matrixTransform(matrix) { return DOMMatrixReadOnly.fromMatrix(matrix).transformPoint(this); }

  toJSON() { return { x: this.x, y: this.y, z: this.z, w: this.w }; }
});

__exposeClass(class DOMPoint extends DOMPointReadOnly {
  static fromPoint(other) { return __pointFrom(DOMPoint, other); }
});

["x", "y", "z", "w"].forEach(function (name, index) {
  function get() { return __pointValues(this)[index]; }
  Object.defineProperty(DOMPointReadOnly.prototype, name, { configurable: true, enumerable: true, get: get });
  Object.defineProperty(DOMPoint.prototype, name, { configurable: true, enumerable: true, get: get, set: function (value) { __pointValues(this)[index] = Number(value); } });
});

// MARK: - Matrix numbers

// Geometry Interfaces 1 §5: 16 numbers, one column after another.
var __matrices = (function () {
  var states = new WeakMap();
  var flat = [0, 1, 4, 5, 12, 13];

  function identity() { return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]; }

  function full(six) {
    var all = identity();
    flat.forEach(function (place, index) { all[place] = six[index]; });
    return all;
  }

  function stateOf(matrix) {
    var state = states.get(matrix);
    if (!state) throw new TypeError("Not a DOMMatrix");
    return state;
  }

  function multiply(a, b) {
    var product = [];
    for (var column = 0; column < 4; column++) {
      for (var row = 0; row < 4; row++) {
        var sum = 0;
        for (var i = 0; i < 4; i++) sum += a[i * 4 + row] * b[column * 4 + i];
        product.push(sum);
      }
    }
    return product;
  }

  function inverse(numbers) {
    var rows = [0, 1, 2, 3].map(function (row) {
      return [0, 1, 2, 3].map(function (column) { return numbers[column * 4 + row]; }).concat([0, 1, 2, 3].map(function (column) { return column === row ? 1 : 0; }));
    });
    for (var i = 0; i < 4; i++) {
      var best = i;
      for (var row = i + 1; row < 4; row++) if (Math.abs(rows[row][i]) > Math.abs(rows[best][i])) best = row;
      var pivot = rows[best];
      rows[best] = rows[i];
      if (!isFinite(pivot[i]) || pivot[i] === 0) return null;
      rows[i] = pivot = pivot.map(function (value) { return value / pivot[i]; });
      rows = rows.map(function (other, index) {
        return index === i ? other : other.map(function (value, column) { return value - other[i] * pivot[column]; });
      });
    }
    var result = [];
    for (var column = 0; column < 4; column++) for (var j = 0; j < 4; j++) result.push(rows[j][column + 4] + 0);
    return result;
  }

  // CSS Transforms 2 §12.1
  function rotation(x, y, z, degrees) {
    var length = Math.hypot(x, y, z);
    if (length === 0) return identity();
    x /= length;
    y /= length;
    z /= length;
    var half = degrees * Math.PI / 360, sine = Math.sin(half), sc = sine * Math.cos(half), sq = sine * sine;
    return [
      1 - 2 * (y * y + z * z) * sq, 2 * (x * y * sq + z * sc), 2 * (x * z * sq - y * sc), 0,
      2 * (x * y * sq - z * sc), 1 - 2 * (x * x + z * z) * sq, 2 * (y * z * sq + x * sc), 0,
      2 * (x * z * sq + y * sc), 2 * (y * z * sq - x * sc), 1 - 2 * (x * x + y * y) * sq, 0,
      0, 0, 0, 1,
    ];
  }

  function translation(x, y, z) { return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1]; }
  function scaling(x, y, z) { return [x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0, 0, 0, 0, 1]; }
  function skewing(x, y) { return full([1, Math.tan(y * Math.PI / 180), Math.tan(x * Math.PI / 180), 1, 0, 0]); }

  // MARK: - CSS text

  // CSS Transforms 1 §11 and CSS Transforms 2 §12
  function parse(text) {
    text = text.trim().toLowerCase();
    var state = { numbers: identity(), is2D: true };
    if (text === "" || text === "none") return state;
    var rest = text.replace(/([a-z0-9]+)\(([^()]*)\)\s*/g, function (whole, name, list) {
      var step = parseFunction(name, list.trim() === "" ? [] : list.split(",").map(function (item) { return item.trim(); }));
      state.numbers = multiply(state.numbers, step.numbers);
      state.is2D = state.is2D && step.is2D;
      return "";
    });
    if (rest !== "") refuse(text);
    return state;
  }

  function refuse(text) { throw __domException("SyntaxError", "'" + text + "' is not a transform."); }

  function read(text, units) {
    var match = /^([-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?)([a-z%]*)$/.exec(text);
    if (!match || !(match[2] in units) && !(match[2] === "" && Number(match[1]) === 0 && !("" in units))) refuse(text);
    return Number(match[1]) * (match[2] === "" ? 1 : units[match[2]]);
  }

  var lengths = { px: 1, "in": 96, cm: 96 / 2.54, mm: 96 / 25.4, pt: 4 / 3, pc: 16 }, plain = { "": 1 };
  var degrees = { deg: 1, grad: 0.9, rad: 180 / Math.PI, turn: 360 };

  function parseFunction(name, list) {
    function values(units, least, most) {
      if (list.length < least || list.length > most) refuse(name);
      return list.map(function (item) { return read(item, units); });
    }
    function made(numbers, is2D) { return { numbers: numbers, is2D: is2D }; }
    var v;
    switch (name) {
      case "matrix": return made(full(values(plain, 6, 6)), true);
      case "matrix3d": return made(values(plain, 16, 16), false);
      case "translate": v = values(lengths, 1, 2); return made(translation(v[0], v[1] || 0, 0), true);
      case "translatex": return made(translation(values(lengths, 1, 1)[0], 0, 0), true);
      case "translatey": return made(translation(0, values(lengths, 1, 1)[0], 0), true);
      case "translatez": return made(translation(0, 0, values(lengths, 1, 1)[0]), false);
      case "translate3d": return made(translation(...values(lengths, 3, 3)), false);
      case "scale": v = values(plain, 1, 2); return made(scaling(v[0], v.length > 1 ? v[1] : v[0], 1), true);
      case "scalex": return made(scaling(values(plain, 1, 1)[0], 1, 1), true);
      case "scaley": return made(scaling(1, values(plain, 1, 1)[0], 1), true);
      case "scalez": return made(scaling(1, 1, values(plain, 1, 1)[0]), false);
      case "scale3d": return made(scaling(...values(plain, 3, 3)), false);
      case "rotate": return made(rotation(0, 0, 1, values(degrees, 1, 1)[0]), true);
      case "rotatex": return made(rotation(1, 0, 0, values(degrees, 1, 1)[0]), false);
      case "rotatey": return made(rotation(0, 1, 0, values(degrees, 1, 1)[0]), false);
      case "rotatez": return made(rotation(0, 0, 1, values(degrees, 1, 1)[0]), false);
      case "rotate3d":
        if (list.length !== 4) refuse(name);
        return made(rotation(read(list[0], plain), read(list[1], plain), read(list[2], plain), read(list[3], degrees)), false);
      case "skew": v = values(degrees, 1, 2); return made(skewing(v[0], v[1] || 0), true);
      case "skewx": return made(skewing(values(degrees, 1, 1)[0], 0), true);
      case "skewy": return made(skewing(0, values(degrees, 1, 1)[0]), true);
      case "perspective":
        v = identity();
        v[11] = -1 / Math.max(values(lengths, 1, 1)[0], 1);
        return made(v, false);
    }
    refuse(name);
  }

  // MARK: - Dictionaries

  var names = ["a", "b", "c", "d", "e", "f"], longNames = ["m11", "m12", "m21", "m22", "m41", "m42"];
  var deepNames = { m13: 2, m14: 3, m23: 6, m24: 7, m31: 8, m32: 9, m34: 11, m43: 14, m33: 10, m44: 15 };

  // Geometry Interfaces 1 §5 "validate and fixup"
  function fromInit(init) {
    init = init === undefined || init === null ? {} : init;
    if (Object(init) !== init) throw new TypeError("Not a matrix");
    if (states.has(init)) return { numbers: states.get(init).numbers.slice(), is2D: states.get(init).is2D };
    var numbers = identity(), isDeep = false;
    names.forEach(function (name, index) {
      var short = init[name], long = init[longNames[index]];
      if (short !== undefined && long !== undefined && !Object.is(Number(short) + 0, Number(long) + 0)) throw new TypeError("'" + name + "' and '" + longNames[index] + "' differ");
      if (short !== undefined || long !== undefined) numbers[flat[index]] = Number(long === undefined ? short : long);
    });
    Object.keys(deepNames).forEach(function (name) {
      if (init[name] === undefined) return;
      var value = Number(init[name]);
      if (value !== numbers[deepNames[name]]) isDeep = true;
      numbers[deepNames[name]] = value;
    });
    if (init.is2D && isDeep) throw new TypeError("The matrix is not flat");
    return { numbers: numbers, is2D: init.is2D === undefined ? !isDeep : !!init.is2D };
  }

  return {
    stateOf: stateOf, multiply: multiply, inverse: inverse, rotation: rotation, translation: translation, scaling: scaling, skewing: skewing, parse: parse, fromInit: fromInit, full: full,
    flat: flat, names: names, longNames: longNames, deepNames: deepNames,

    hold: function (matrix, state) { states.set(matrix, state); },

    make: function (constructor, state) {
      var matrix = new constructor();
      states.set(matrix, state);
      return matrix;
    },

    fromList: function (list) {
      var numbers = Array.from(list, Number);
      if (numbers.length !== 6 && numbers.length !== 16) throw new TypeError("A matrix has 6 or 16 numbers");
      return { numbers: numbers.length === 6 ? full(numbers) : numbers, is2D: numbers.length === 6 };
    },
  };
})();

// MARK: - DOMMatrixReadOnly

// Geometry Interfaces 1 §5
__exposeClass(class DOMMatrixReadOnly {
  constructor(init) {
    if (init === undefined) return __matrices.hold(this, { numbers: __matrices.full([1, 0, 0, 1, 0, 0]), is2D: true });
    if (Object(init) === init && init[Symbol.iterator]) return __matrices.hold(this, __matrices.fromList(init));
    if (!__globalThis.document) throw new TypeError("A worker cannot read a transform from text");
    __matrices.hold(this, __matrices.parse(String(init)));
  }

  static fromMatrix(other) { return __matrices.make(DOMMatrixReadOnly, __matrices.fromInit(other)); }
  static fromFloat32Array(list) { return __matrixFromArray(DOMMatrixReadOnly, Float32Array, list); }
  static fromFloat64Array(list) { return __matrixFromArray(DOMMatrixReadOnly, Float64Array, list); }

  get is2D() { return __matrices.stateOf(this).is2D; }
  get isIdentity() { return __matrices.stateOf(this).numbers.every(function (value, index) { return value === (index % 5 === 0 ? 1 : 0); }); }

  inverse() { return __changeableCopy(this).invertSelf(); }

  transformPoint(point) {
    var numbers = __matrices.stateOf(this).numbers, from = DOMPointReadOnly.fromPoint(point);
    var values = [from.x, from.y, from.z, from.w];
    return new DOMPoint(...[0, 1, 2, 3].map(function (row) {
      return values.reduce(function (sum, value, column) { return sum + value * numbers[column * 4 + row]; }, 0);
    }));
  }

  toFloat32Array() { return new Float32Array(__matrices.stateOf(this).numbers); }
  toFloat64Array() { return new Float64Array(__matrices.stateOf(this).numbers); }

  toString() {
    var state = __matrices.stateOf(this);
    if (!state.numbers.every(isFinite)) throw __domException("InvalidStateError", "The matrix has a number that is not finite.");
    return state.is2D ? "matrix(" + __matrices.flat.map(function (place) { return state.numbers[place] + 0; }).join(", ") + ")" : "matrix3d(" + state.numbers.map(function (value) { return value + 0; }).join(", ") + ")";
  }

  toJSON() {
    var matrix = this, result = {};
    __matrices.names.concat(__matrixNames, "is2D", "isIdentity").forEach(function (name) { result[name] = matrix[name]; });
    return result;
  }
});

function __matrixFromArray(constructor, type, list) {
  if (!(list instanceof type)) throw new TypeError("Not a " + type.name);
  return __matrices.make(constructor, __matrices.fromList(list));
}

function __changeableCopy(matrix) {
  var state = __matrices.stateOf(matrix);
  return __matrices.make(DOMMatrix, { numbers: state.numbers.slice(), is2D: state.is2D });
}

// MARK: - DOMMatrix

function __changeMatrix(matrix, step, is2D) {
  var state = __matrices.stateOf(matrix);
  state.numbers = __matrices.multiply(state.numbers, step);
  state.is2D = state.is2D && is2D;
  return matrix;
}

function __numberOr(value, other) {
  return value === undefined ? other : Number(value);
}

// Geometry Interfaces 1 §6
__exposeClass(class DOMMatrix extends DOMMatrixReadOnly {
  static fromMatrix(other) { return __matrices.make(DOMMatrix, __matrices.fromInit(other)); }
  static fromFloat32Array(list) { return __matrixFromArray(DOMMatrix, Float32Array, list); }
  static fromFloat64Array(list) { return __matrixFromArray(DOMMatrix, Float64Array, list); }

  multiplySelf(other) {
    var by = __matrices.fromInit(other);
    return __changeMatrix(this, by.numbers, by.is2D);
  }

  preMultiplySelf(other) {
    var by = __matrices.fromInit(other), state = __matrices.stateOf(this);
    state.numbers = __matrices.multiply(by.numbers, state.numbers);
    state.is2D = state.is2D && by.is2D;
    return this;
  }

  translateSelf(x, y, z) {
    z = __numberOr(z, 0);
    return __changeMatrix(this, __matrices.translation(__numberOr(x, 0), __numberOr(y, 0), z), z === 0);
  }

  scaleSelf(x, y, z, originX, originY, originZ) {
    x = __numberOr(x, 1);
    z = __numberOr(z, 1);
    originX = __numberOr(originX, 0);
    originY = __numberOr(originY, 0);
    originZ = __numberOr(originZ, 0);
    this.translateSelf(originX, originY, originZ);
    __changeMatrix(this, __matrices.scaling(x, __numberOr(y, x), z), z === 1);
    return this.translateSelf(-originX, -originY, -originZ);
  }

  scale3dSelf(scale, originX, originY, originZ) {
    scale = __numberOr(scale, 1);
    return this.scaleSelf(scale, scale, scale, originX, originY, originZ);
  }

  rotateSelf(x, y, z) {
    x = __numberOr(x, 0);
    if (y === undefined && z === undefined) {
      z = x;
      x = y = 0;
    }
    y = __numberOr(y, 0);
    z = __numberOr(z, 0);
    __changeMatrix(this, __matrices.rotation(0, 0, 1, z), true);
    __changeMatrix(this, __matrices.rotation(0, 1, 0, y), y === 0);
    return __changeMatrix(this, __matrices.rotation(1, 0, 0, x), x === 0);
  }

  rotateFromVectorSelf(x, y) {
    return __changeMatrix(this, __matrices.rotation(0, 0, 1, Math.atan2(__numberOr(y, 0), __numberOr(x, 0)) * 180 / Math.PI), true);
  }

  rotateAxisAngleSelf(x, y, z, angle) {
    x = __numberOr(x, 0);
    y = __numberOr(y, 0);
    return __changeMatrix(this, __matrices.rotation(x, y, __numberOr(z, 0), __numberOr(angle, 0)), x === 0 && y === 0);
  }

  skewXSelf(angle) { return __changeMatrix(this, __matrices.skewing(__numberOr(angle, 0), 0), true); }
  skewYSelf(angle) { return __changeMatrix(this, __matrices.skewing(0, __numberOr(angle, 0)), true); }

  invertSelf() {
    var state = __matrices.stateOf(this), inverse = __matrices.inverse(state.numbers);
    state.numbers = inverse || state.numbers.map(function () { return NaN; });
    state.is2D = state.is2D && inverse !== null;
    return this;
  }

  setMatrixValue(text) {
    if (!__globalThis.document) throw new TypeError("A worker cannot read a transform from text");
    __matrices.hold(this, __matrices.parse(String(text)));
    return this;
  }
});

["multiply", "translate", "scale", "scale3d", "rotate", "rotateFromVector", "rotateAxisAngle", "skewX", "skewY"].forEach(function (name) {
  Object.defineProperty(DOMMatrixReadOnly.prototype, name, {
    configurable: true, writable: true, value: function () { return __changeableCopy(this)[name + "Self"](...arguments); },
  });
});
[["flipX", [-1, 0, 0, 1, 0, 0]], ["flipY", [1, 0, 0, -1, 0, 0]]].forEach(function (pair) {
  Object.defineProperty(DOMMatrixReadOnly.prototype, pair[0], {
    configurable: true, writable: true, value: function () { return __changeMatrix(__changeableCopy(this), __matrices.full(pair[1]), true); },
  });
});

var __matrixNames = [];
for (var __column = 1; __column < 5; __column++) for (var __row = 1; __row < 5; __row++) __matrixNames.push("m" + __column + __row);

__matrixNames.concat(__matrices.names).forEach(function (name, index) {
  var place = index < 16 ? index : __matrices.flat[index - 16], isDeep = name in __matrices.deepNames;
  function get() { return __matrices.stateOf(this).numbers[place]; }
  Object.defineProperty(DOMMatrixReadOnly.prototype, name, { configurable: true, enumerable: true, get: get });
  Object.defineProperty(DOMMatrix.prototype, name, {
    configurable: true, enumerable: true, get: get, set: function (value) {
      var state = __matrices.stateOf(this);
      value = Number(value);
      if (isDeep && value !== (place % 5 === 0 ? 1 : 0)) state.is2D = false;
      state.numbers[place] = value;
    },
  });
});

[DOMPointReadOnly, DOMPoint, DOMMatrixReadOnly, DOMMatrix].forEach(function (constructor) {
  Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: constructor.name });
});
