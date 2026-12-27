// MARK: - Bytes of a Blob

var __blobs = (function () {
  var states = new WeakMap();
  var Decoder = TextDecoder;
  var decode = TextDecoder.prototype.decode;

  // File API §3.1: a type with other characters than printable ASCII is left out.
  function normalizedType(type) {
    return /^[ -~]*$/.test(type) ? type.toLowerCase() : "";
  }

  function check(blob) {
    var state = states.get(blob);
    if (!state) throw new TypeError("Not a Blob");
    return state;
  }

  function bytesOfPart(part, isNative) {
    var state = states.get(part);
    if (state) return state.bytes;
    if (ArrayBuffer.isView(part) || __structured.isBuffer(part)) return __bytesOf(part);
    var text = part + "";
    return __utf8Bytes(isNative ? text.replace(/\r\n?/g, "\n") : text);
  }

  function hold(blob, bytes, type) {
    states.set(blob, { bytes: bytes, type: type });
    return blob;
  }

  return {
    has: function (value) { return states.has(value); },
    check: check,
    hold: hold,
    normalizedType: normalizedType,

    make: function (bytes, type) {
      return hold(Object.create(Blob.prototype), bytes, type);
    },

    // File API §3.1 "process blob parts"
    join: function (parts, isNative) {
      var pieces = parts.map(function (part) { return bytesOfPart(part, isNative); });
      var joined = new Uint8Array(pieces.reduce(function (size, piece) { return size + piece.length; }, 0));
      var offset = 0;
      pieces.forEach(function (piece) {
        joined.set(piece, offset);
        offset += piece.length;
      });
      return joined;
    },

    // File API §3 "get stream"
    stream: function (bytes) {
      var offset = 0;
      var controller;
      return __streams.create({
        start: function (made) {
          controller = made;
          if (bytes.length === 0) controller.close();
        },
        pull: function () {
          controller.enqueue(bytes.slice(offset, offset += 65536));
          if (offset >= bytes.length) controller.close();
          return __streams.resolved(undefined);
        },
        cancel: function () { return __streams.resolved(undefined); },
      }, 0);
    },

    text: function (bytes) { return decode.call(new Decoder(), bytes); },

    promise: function (blob, read) {
      return new Promise(function (resolve) { resolve(read(check(blob).bytes)); });
    },
  };
})();

// MARK: - Blob

// File API §3
__exposeClass(class Blob {
  constructor(parts, options) {
    if (parts === undefined) parts = [];
    if (Object(parts) !== parts || typeof parts[Symbol.iterator] !== "function") throw new TypeError("The parts are not a list");
    if (options === undefined || options === null) options = {};
    if (Object(options) !== options) throw new TypeError("The options are not an object");
    parts = Array.from(parts);
    var endings = options.endings === undefined ? "transparent" : String(options.endings);
    if (endings !== "transparent" && endings !== "native") throw new TypeError("'" + endings + "' is not a kind of line ending");
    var type = options.type === undefined ? "" : String(options.type);
    __blobs.hold(this, __blobs.join(parts, endings === "native"), __blobs.normalizedType(type));
  }

  get size() { return __blobs.check(this).bytes.length; }
  get type() { return __blobs.check(this).type; }
  get [Symbol.toStringTag]() { return "Blob"; }

  // File API §3.3.1. The bytes of a blob never change, so Saka lets the part share them.
  slice(start, end, type) {
    var bytes = __blobs.check(this).bytes;

    // Web IDL §3.3.3: [Clamp] rounds to the nearest whole number, and to the even one of two.
    function position(value, missing) {
      if (value === undefined) return missing;
      var number = Number(value) || 0;
      var rounded = Math.round(number);
      if (rounded - number === 0.5 && rounded % 2 !== 0) rounded -= 1;
      return rounded < 0 ? Math.max(bytes.length + rounded, 0) : Math.min(rounded, bytes.length);
    }

    var from = position(start, 0);
    var to = position(end, bytes.length);
    return __blobs.make(bytes.subarray(from, Math.max(from, to)), type === undefined ? "" : __blobs.normalizedType(String(type)));
  }

  stream() { return __blobs.stream(__blobs.check(this).bytes); }

  text() {
    return __blobs.promise(this, __blobs.text);
  }

  arrayBuffer() {
    return __blobs.promise(this, function (bytes) { return bytes.slice().buffer; });
  }
});

// MARK: - Addresses

// File API §8.4
URL.createObjectURL = function createObjectURL(blob) {
  __needArguments(arguments, 1);
  var state = __blobs.check(blob);
  return _makeBlobURL(__structured.bytesText(state.bytes), state.type);
};

URL.revokeObjectURL = function revokeObjectURL(address) {
  __needArguments(arguments, 1);
  _revokeBlobURL(String(address));
};
