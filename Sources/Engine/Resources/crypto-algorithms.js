// MARK: - Crypto algorithms

// Web Cryptography Level 2 §18.4.4 "normalize an algorithm"
var __cryptoAlgorithms = (function () {
  var hashes = { "SHA-1": 20, "SHA-256": 32, "SHA-384": 48, "SHA-512": 64 };
  var ciphers = ["AES-CTR", "AES-CBC", "AES-GCM"];

  function fail(name, message) {
    throw __domException(name, message);
  }

  // MARK: - Members

  function bytes(value) {
    if (value instanceof ArrayBuffer) return new Uint8Array(value.slice(0));
    if (!ArrayBuffer.isView(value)) throw new TypeError("The value must be a buffer");
    return new Uint8Array(new Uint8Array(value.buffer, value.byteOffset, value.byteLength));
  }

  function whole(limit) {
    return function (value) {
      value = Number(value);
      if (!isFinite(value) || Math.trunc(value) < 0 || Math.trunc(value) > limit) throw new TypeError("The number is out of range");
      return Math.trunc(value);
    };
  }

  function hash(value) {
    return { name: normalize(value, "digest").name };
  }

  function key(value) {
    __cryptoKeys.stateOf(value);
    return value;
  }

  var octet = whole(255), short = whole(65535), long = whole(4294967295);

  // MARK: - Registered algorithms

  function forEach(names, members) {
    return names.reduce(function (found, name) {
      found[name] = members;
      return found;
    }, {});
  }

  var curve = { namedCurve: [String, true] };
  var hmac = { hash: [hash, true], length: [long, false] };
  var cipherMembers = {
    "AES-CTR": { counter: [bytes, true], length: [octet, true] },
    "AES-CBC": { iv: [bytes, true] },
    "AES-GCM": { iv: [bytes, true], additionalData: [bytes, false], tagLength: [octet, false] },
  };
  var signers = { "HMAC": {}, "ECDSA": { hash: [hash, true] } };

  var registered = {
    digest: forEach(Object.keys(hashes), {}),
    encrypt: cipherMembers,
    decrypt: cipherMembers,
    sign: signers,
    verify: signers,
    deriveBits: {
      "HKDF": { hash: [hash, true], info: [bytes, true], salt: [bytes, true] },
      "PBKDF2": { hash: [hash, true], iterations: [long, true], salt: [bytes, true] },
      "ECDH": { public: [key, true] },
    },
    generateKey: Object.assign(forEach(ciphers, { length: [short, true] }), { "HMAC": hmac }, forEach(["ECDSA", "ECDH"], curve)),
    importKey: Object.assign(forEach(ciphers, {}), { "HMAC": hmac }, forEach(["ECDSA", "ECDH"], curve), forEach(["HKDF", "PBKDF2"], {})),
    "get key length": Object.assign(forEach(ciphers, { length: [short, true] }), { "HMAC": hmac }, forEach(["HKDF", "PBKDF2"], {})),
  };

  function normalize(algorithm, operation) {
    if (algorithm === null || (typeof algorithm !== "object" && typeof algorithm !== "function")) algorithm = { name: String(algorithm) };
    if (algorithm.name === undefined) throw new TypeError("The algorithm needs a name");
    var wanted = String(algorithm.name).toUpperCase();
    var name = Object.keys(registered[operation]).find(function (known) { return known === wanted; });
    if (!name) fail("NotSupportedError", "The algorithm " + algorithm.name + " cannot be used here.");
    var members = registered[operation][name], result = { name: name };
    Object.keys(members).sort().forEach(function (member) {
      var value = algorithm[member];
      if (value !== undefined) result[member] = members[member][0](value);
      else if (members[member][1]) throw new TypeError(name + " needs " + member);
    });
    return result;
  }

  return {
    normalize: normalize,
    bytes: bytes,
    long: long,
    fail: fail,
    isCipher: function (name) { return ciphers.indexOf(name) !== -1; },
    hashBytes: function (name) { return hashes[name]; },

    // Web Cryptography Level 2 §27.7.6, §31.6.6, §33.4.3 and §34.4.3 "get key length"
    keyLength: function (algorithm) {
      if (algorithm.name === "HMAC") {
        if (algorithm.length === 0) throw new TypeError("The key length must not be zero");
        return algorithm.length === undefined ? (hashes[algorithm.hash.name] > 32 ? 1024 : 512) : algorithm.length;
      }
      if (algorithm.length === undefined) return null;
      if ([128, 192, 256].indexOf(algorithm.length) === -1) fail("OperationError", "An AES key has 128, 192 or 256 bits.");
      return algorithm.length;
    },
  };
})();
