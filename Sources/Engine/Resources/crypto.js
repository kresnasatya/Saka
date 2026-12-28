// MARK: - Crypto

function Crypto() {
  throw new TypeError("Illegal constructor");
}

__exposeClass(Crypto);

var __typedArrayName = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(Uint8Array.prototype), Symbol.toStringTag).get;

// Web Cryptography Level 2 §10.1.1: only integer arrays of at most 65536 bytes are filled.
Crypto.prototype.getRandomValues = function getRandomValues(array) {
  if (!ArrayBuffer.isView(array)) throw new TypeError("getRandomValues needs a typed array");
  if (!/^(Big)?(Int|Uint)\d+(Clamped)?Array$/.test(__typedArrayName.call(array))) {
    throw __domException("TypeMismatchError", "The array must hold integers.");
  }
  if (array.byteLength > 65536) {
    throw __domException("QuotaExceededError", "The array must not be larger than 65536 bytes.");
  }
  new Uint8Array(array.buffer, array.byteOffset, array.byteLength).set(_randomBytes(array.byteLength));
  return array;
};

// Web Cryptography Level 2 §10.1.2: byte 6 carries the version and byte 8 the variant.
Crypto.prototype.randomUUID = function randomUUID() {
  var bytes = _randomBytes(16);
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  var hex = bytes.map(function (byte) { return byte.toString(16).padStart(2, "0"); }).join("");
  return [hex.slice(0, 8), hex.slice(8, 12), hex.slice(12, 16), hex.slice(16, 20), hex.slice(20)].join("-");
};

var __crypto = Object.create(Crypto.prototype);

Object.defineProperty(__globalThis, "crypto", {
  configurable: true,
  enumerable: true,
  get: function () {
    return __crypto;
  },
});
