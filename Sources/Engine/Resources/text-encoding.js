// MARK: - Encodings

var __textEncodings = (function () {
  // Encoding Standard §4.2. Saka reads only these encodings and refuses the older ones.
  var labels = {
    "utf-8": ["unicode-1-1-utf-8", "unicode11utf8", "unicode20utf8", "utf-8", "utf8", "x-unicode20utf8"],
    "utf-16le": ["csunicode", "iso-10646-ucs-2", "ucs-2", "unicode", "unicodefeff", "utf-16", "utf-16le"],
    "utf-16be": ["unicodefffe", "utf-16be"],
    "windows-1252": ["ansi_x3.4-1968", "ascii", "cp1252", "cp819", "csisolatin1", "ibm819", "iso-8859-1", "iso-ir-100", "iso8859-1", "iso88591",
      "iso_8859-1", "iso_8859-1:1987", "l1", "latin1", "us-ascii", "windows-1252", "x-cp1252"],
  };

  // Encoding Standard §5 "index windows-1252", bytes 0x80 to 0x9F
  var upperControls = [0x20ac, 0x81, 0x201a, 0x192, 0x201e, 0x2026, 0x2020, 0x2021, 0x2c6, 0x2030, 0x160, 0x2039, 0x152, 0x8d, 0x17d, 0x8f, 0x90,
    0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014, 0x2dc, 0x2122, 0x161, 0x203a, 0x153, 0x9d, 0x17e, 0x178];

  // Encoding Standard §8.1.1 "UTF-8 decoder"
  function utf8(emit, fail) {
    var point = 0, needed = 0, lower = 0x80, upper = 0xbf;

    function reset() {
      point = needed = 0;
      lower = 0x80;
      upper = 0xbf;
    }

    function start(byte) {
      if (byte <= 0x7f) return emit(byte);
      if (byte < 0xc2 || byte > 0xf4) return fail();
      needed = byte < 0xe0 ? 1 : byte < 0xf0 ? 2 : 3;
      point = byte & (0x3f >> needed);
      if (byte === 0xe0) lower = 0xa0;
      if (byte === 0xed) upper = 0x9f;
      if (byte === 0xf0) lower = 0x90;
      if (byte === 0xf4) upper = 0x8f;
    }

    return {
      push: function (byte) {
        if (needed === 0) return start(byte);
        if (byte < lower || byte > upper) {
          reset();
          fail();
          return start(byte);
        }
        lower = 0x80;
        upper = 0xbf;
        point = (point << 6) | (byte & 0x3f);
        needed -= 1;
        if (needed === 0) emit(point);
      },
      end: function () {
        if (needed === 0) return;
        reset();
        fail();
      },
    };
  }

  // Encoding Standard §14.2.1 "shared UTF-16 decoder"
  function utf16(isBigEndian) {
    return function (emit, fail) {
      var first = -1, high = -1;
      return {
        push: function (byte) {
          if (first === -1) {
            first = byte;
            return;
          }
          var unit = isBigEndian ? (first << 8) | byte : (byte << 8) | first;
          first = -1;
          var isLow = unit >= 0xdc00 && unit <= 0xdfff;
          if (high !== -1) {
            var pair = 0x10000 + ((high - 0xd800) << 10) + (unit - 0xdc00);
            high = -1;
            if (isLow) return emit(pair);
            fail();
          }
          if (unit >= 0xd800 && unit <= 0xdbff) high = unit;
          else if (isLow) fail();
          else emit(unit);
        },
        end: function () {
          if (first === -1 && high === -1) return;
          first = high = -1;
          fail();
        },
      };
    };
  }

  function windows1252(emit) {
    return {
      push: function (byte) { emit(byte >= 0x80 && byte <= 0x9f ? upperControls[byte - 0x80] : byte); },
      end: function () {},
    };
  }

  return {
    nameOf: function (label) {
      label = label.replace(/^[\t\n\f\r ]+|[\t\n\f\r ]+$/g, "").toLowerCase();
      return Object.keys(labels).find(function (name) { return labels[name].indexOf(label) !== -1; });
    },
    decoders: { "utf-8": utf8, "utf-16le": utf16(false), "utf-16be": utf16(true), "windows-1252": windows1252 },
  };
})();

// MARK: - TextDecoder

var __textDecoders = new WeakMap();

function __textDecoder(object) {
  var state = __textDecoders.get(object);
  if (!state) throw new TypeError("Not a TextDecoder");
  return state;
}

function __bytesOf(input) {
  if (input === undefined) return new Uint8Array(0);
  if (ArrayBuffer.isView(input)) return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  if (__structured.isBuffer(input)) return new Uint8Array(input);
  throw new TypeError("The input is not a buffer");
}

// Encoding Standard §7.2
__exposeClass(class TextDecoder {
  constructor(label, options) {
    var name = __textEncodings.nameOf(label === undefined ? "utf-8" : String(label));
    if (!name) throw new RangeError("Saka does not know the encoding '" + label + "'");
    __textDecoders.set(this, {
      encoding: name, fatal: !!(options && options.fatal), ignoreBOM: !!(options && options.ignoreBOM), decoder: null, units: [], isStarted: false,
    });
  }

  get encoding() { return __textDecoder(this).encoding; }
  get fatal() { return __textDecoder(this).fatal; }
  get ignoreBOM() { return __textDecoder(this).ignoreBOM; }

  decode(input, options) {
    var state = __textDecoder(this);
    var bytes = __bytesOf(input);

    function emit(point) {
      var isMark = !state.isStarted && point === 0xfeff && !state.ignoreBOM && state.encoding !== "windows-1252";
      state.isStarted = true;
      if (isMark) return;
      if (point > 0xffff) state.units.push(0xd800 + ((point - 0x10000) >> 10), 0xdc00 + ((point - 0x10000) & 0x3ff));
      else state.units.push(point);
    }

    function fail() {
      if (state.fatal) throw new TypeError("The bytes are not valid " + state.encoding);
      emit(0xfffd);
    }

    var decoder = state.decoder || __textEncodings.decoders[state.encoding](emit, fail);
    if (!state.decoder) state.isStarted = false;
    state.decoder = null;
    state.units = [];
    for (var i = 0; i < bytes.length; i++) decoder.push(bytes[i]);
    if (options && options.stream) state.decoder = decoder;
    else decoder.end();

    var parts = [];
    for (var j = 0; j < state.units.length; j += 8192) parts.push(String.fromCharCode.apply(null, state.units.slice(j, j + 8192)));
    state.units = [];
    return parts.join("");
  }
});

var __TextDecoder = TextDecoder;

// MARK: - TextEncoder

// Encoding Standard §8.1.2 "UTF-8 encoder". Half of a surrogate pair is written as U+FFFD (Web IDL
// §3.2.12). It stops before a character that does not fit.
function __encodeUTF8(text, bytes) {
  var read = 0, written = 0;
  while (read < text.length) {
    var point = text.codePointAt(read);
    var length = point > 0xffff ? 2 : 1;
    if (point >= 0xd800 && point <= 0xdfff) point = 0xfffd;
    var count = point < 0x80 ? 0 : point < 0x800 ? 1 : point < 0x10000 ? 2 : 3;
    if (written + count >= bytes.length) break;
    bytes[written++] = count === 0 ? point : (point >> (6 * count)) + [0, 0xc0, 0xe0, 0xf0][count];
    for (var i = count - 1; i >= 0; i--) bytes[written++] = 0x80 | ((point >> (6 * i)) & 0x3f);
    read += length;
  }
  return { read: read, written: written };
}

function __utf8Bytes(text) {
  var bytes = new Uint8Array(text.length * 3);
  return bytes.slice(0, __encodeUTF8(text, bytes).written);
}

// Encoding Standard §7.4
__exposeClass(class TextEncoder {
  get encoding() { return "utf-8"; }

  encode(input) {
    return __utf8Bytes(input === undefined ? "" : String(input));
  }

  encodeInto(source, destination) {
    if (__typedArrayName.call(destination) !== "Uint8Array") throw new TypeError("The destination is not a Uint8Array");
    return __encodeUTF8(String(source), destination);
  }
});
