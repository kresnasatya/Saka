// MARK: - Key formats

// Web Cryptography Level 2 §27.7.4, §31.6.4, §23.7.4, §24.4.3, §33.4.2 and §34.4.2 "import key"
var __cryptoKeyFormats = (function () {
  var algorithms = __cryptoAlgorithms, keys = __cryptoKeys, fail = algorithms.fail;
  var curves = { "P-256": 32, "P-384": 48, "P-521": 66 };
  var signatures = { "P-256": "ES256", "P-384": "ES384", "P-521": "ES512" };
  var encode = btoa, decode = atob, now = __cryptoWork.now, kept = __cryptoWork.kept;

  // RFC 4648 §5
  function text(bytes) {
    return encode(String.fromCharCode.apply(null, bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }

  function read(value, length, secret) {
    if (secret) {
      if (length !== undefined && secret.length !== length) fail("DataError", "A part of the key has the wrong length.");
      return secret;
    }
    if (typeof value !== "string" || !/^[A-Za-z0-9_-]*$/.test(value) || value.length % 4 === 1) fail("DataError", "The key holds no valid text.");
    var bytes = Uint8Array.from(decode(value.replace(/-/g, "+").replace(/_/g, "/")), function (letter) { return letter.charCodeAt(0); });
    if (length !== undefined && bytes.length !== length) fail("DataError", "A part of the key has the wrong length.");
    return bytes;
  }

  function joined(parts) {
    var result = new Uint8Array(parts.reduce(function (sum, part) { return sum + part.length; }, 0)), at = 0;
    parts.forEach(function (part) {
      result.set(part, at);
      at += part.length;
    });
    return result;
  }

  // MARK: - JSON Web Key

  // RFC 7517 §4
  function checkWebKey(jwk, wanted) {
    if (jwk.kty !== wanted.kty) fail("DataError", "The key must have the type " + wanted.kty + ".");
    if (wanted.usages.length && jwk.use !== undefined && jwk.use !== wanted.use) fail("DataError", "The key is for another use.");
    if (jwk.key_ops !== undefined) {
      var named = Array.from(jwk.key_ops, String);
      if (new Set(named).size !== named.length || !wanted.usages.every(function (usage) { return named.indexOf(usage) !== -1; })) fail("DataError", "The key does not allow these usages.");
    }
    if (jwk.ext !== undefined && !jwk.ext && wanted.extractable) fail("DataError", "The key must not be extractable.");
    if (wanted.alg && jwk.alg !== undefined && jwk.alg !== wanted.alg) fail("DataError", "The key is for another algorithm.");
  }

  function algorithmName(algorithm, length) {
    if (algorithm.name === "HMAC") return "HS" + algorithm.hash.name.slice(4);
    return "A" + length * 8 + algorithm.name.slice(4);
  }

  // MARK: - Secret keys

  function hold(data, access, bits) {
    if (data instanceof __KeyMaterial && bits === undefined) return data;
    return now({ op: "keep", data: data, bits: bits, keep: kept(access.extractable) }, "DataError");
  }

  function importSecret(given) {
    var format = given.format, data = given.data, algorithm = given.algorithm, access = given.access;
    var isHMAC = algorithm.name === "HMAC", isSource = algorithm.name === "HKDF" || algorithm.name === "PBKDF2";
    if (isSource && format !== "raw") fail("NotSupportedError", "This key can only be raw.");
    keys.checkUsages(access.usages, algorithm.name, "secret");
    if (isSource) {
      if (access.extractable) fail("SyntaxError", "This key cannot be extractable.");
      return keys.make("secret", { name: algorithm.name }, hold(given.secret || data, access), access);
    }
    if (format !== "raw" && format !== "jwk") fail("NotSupportedError", "A secret key is raw or jwk.");
    if (isHMAC && algorithm.length === 0) fail("DataError", "The key must not be empty.");
    var bytes = given.secret || data;
    if (format === "jwk") {
      if (data.kty !== "oct") fail("DataError", "The key must have the type oct.");
      bytes = read(data.k, undefined, given.secret);
    }
    if (!isHMAC && [16, 24, 32].indexOf(bytes.length) === -1) fail("DataError", "An AES key has 128, 192 or 256 bits.");
    if (format === "jwk") {
      checkWebKey(data, { kty: "oct", use: isHMAC ? "sig" : "enc", usages: access.usages, extractable: access.extractable, alg: algorithmName(algorithm, bytes.length) });
    }
    var length = bytes.length * 8;
    if (!isHMAC) return keys.make("secret", { name: algorithm.name, length: length }, hold(bytes, access), access);
    if (length === 0) fail("DataError", "The key must not be empty.");
    if (algorithm.length !== undefined) {
      if (algorithm.length > length || algorithm.length <= length - 8) fail("DataError", "The key does not have this length.");
      length = algorithm.length;
    }
    return keys.make("secret", { name: "HMAC", hash: algorithm.hash, length: length }, hold(bytes, access, length % 8 ? length : undefined), access);
  }

  // MARK: - Curve keys

  function curveKey(type, algorithm, material, access) {
    return keys.make(type, { name: algorithm.name, namedCurve: algorithm.namedCurve }, material, access);
  }

  async function importCurve(run, given) {
    var algorithm = given.algorithm, access = given.access, data = given.data, format = given.format, size = curves[algorithm.namedCurve];
    var type = format === "pkcs8" || (format === "jwk" && (given.secret || data.d !== undefined)) ? "private" : "public";
    keys.checkUsages(access.usages, algorithm.name, type);
    if (!size) fail(format === "jwk" ? "DataError" : "NotSupportedError", "The curve is not known.");
    if (format !== "jwk") {
      return curveKey(type, algorithm, await run({ op: "readCurveKey", curve: algorithm.namedCurve, format: format, data: given.secret || data, keep: kept(access.extractable) }, "DataError"), access);
    }

    checkWebKey(data, {
      kty: "EC", use: algorithm.name === "ECDSA" ? "sig" : "enc", usages: access.usages, extractable: access.extractable,
      alg: algorithm.name === "ECDSA" ? signatures[algorithm.namedCurve] : null,
    });
    if (data.crv !== algorithm.namedCurve) fail("DataError", "The key is on another curve.");
    var point = joined([new Uint8Array([4]), read(data.x, size), read(data.y, size)]);
    await run({ op: "readCurveKey", curve: algorithm.namedCurve, format: "raw", data: point }, "DataError");
    if (type === "public") return curveKey(type, algorithm, hold(point, access), access);
    var secret = hold(read(data.d, size, given.secret), access);
    var own = await run({ op: "publicKey", curve: algorithm.namedCurve, key: secret }, "DataError");
    if (own.some(function (byte, index) { return byte !== point[index]; })) fail("DataError", "The two parts of the key do not belong together.");
    return curveKey(type, algorithm, secret, access);
  }

  function bytesOf(state) {
    return now({ op: "read", key: state.material });
  }

  async function exportCurve(run, format, state) {
    var curve = state.algorithm.namedCurve, size = curves[curve];
    if (format !== "jwk") {
      if ((format === "pkcs8") !== (state.type === "private")) fail("InvalidAccessError", "The key has no such format.");
      return run({ op: "writeCurveKey", curve: curve, format: format, key: state.material });
    }
    var point = state.type === "public" ? bytesOf(state) : await run({ op: "publicKey", curve: curve, key: state.material });
    var jwk = { crv: curve, ext: state.extractable, key_ops: state.usages.slice(), kty: "EC", x: text(point.subarray(1, size + 1)), y: text(point.subarray(size + 1)) };
    if (state.type === "private") jwk.d = text(bytesOf(state));
    return jwk;
  }

  // MARK: - Any key

  return {
    isCurve: function (name) { return curves[name] !== undefined; },

    import: async function (run, given) {
      var key = given.algorithm.name === "ECDSA" || given.algorithm.name === "ECDH" ? await importCurve(run, given) : importSecret(given);
      if (keys.stateOf(key).type !== "public") keys.needUsages(given.access.usages);
      return key;
    },

    export: async function (run, format, key) {
      var state = keys.stateOf(key), name = state.algorithm.name;
      if (name === "HKDF" || name === "PBKDF2") fail("NotSupportedError", "This key cannot be exported.");
      if (!state.extractable) fail("InvalidAccessError", "The key is not extractable.");
      if (name === "ECDSA" || name === "ECDH") return exportCurve(run, format, state);
      if (format === "raw") return bytesOf(state);
      if (format !== "jwk") fail("NotSupportedError", "A secret key is raw or jwk.");
      return { alg: algorithmName(state.algorithm, state.material.length), ext: state.extractable, k: text(bytesOf(state)), key_ops: state.usages.slice(), kty: "oct" };
    },
  };
})();
