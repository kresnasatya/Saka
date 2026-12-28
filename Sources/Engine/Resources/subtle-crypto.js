// MARK: - SubtleCrypto

// Web Cryptography Level 2 §14
if (isSecureContext) (function () {
  var algorithms = __cryptoAlgorithms, keys = __cryptoKeys, formats = __cryptoKeyFormats, run = __cryptoWork.run;
  var normalize = algorithms.normalize, bytes = algorithms.bytes, fail = algorithms.fail;
  var instance = null, kept = __cryptoWork.kept;

  function check(self, args, count) {
    if (self !== instance) throw new TypeError("Not a SubtleCrypto");
    __needArguments(args, count);
  }

  function formatOf(value) {
    value = String(value);
    if (["raw", "spki", "pkcs8", "jwk"].indexOf(value) === -1) throw new TypeError(value + " is not a key format");
    return value;
  }

  // Web Cryptography Level 2 §29.4.1, §28.4.1 and §27.7.1
  function cipher(direction, given, data, more) {
    var algorithm = given.algorithm, state = given.state;
    var request = Object.assign({ op: direction + algorithm.name.slice(3), key: state.material, data: data }, more);
    if (algorithm.name === "AES-GCM") {
      var tagLength = algorithm.tagLength === undefined ? 128 : algorithm.tagLength;
      if ([32, 64, 96, 104, 112, 120, 128].indexOf(tagLength) === -1) fail("OperationError", "The tag cannot have this length.");
      return run(Object.assign(request, { iv: algorithm.iv, additionalData: algorithm.additionalData, tagBytes: tagLength / 8 }));
    }
    if (algorithm.name === "AES-CBC") {
      if (algorithm.iv.length !== 16) fail("OperationError", "The iv must have 16 bytes.");
      return run(Object.assign(request, { iv: algorithm.iv }));
    }
    if (algorithm.counter.length !== 16) fail("OperationError", "The counter must have 16 bytes.");
    if (algorithm.length === 0 || algorithm.length > 128) fail("OperationError", "The counter has between 1 and 128 bits.");
    return run(Object.assign(request, { iv: algorithm.counter, counterBits: algorithm.length }));
  }

  function sign(operation, algorithm, state, more) {
    var request = Object.assign({ op: operation + "-" + algorithm.name, key: state.material }, more);
    if (algorithm.name === "HMAC") return run(Object.assign(request, { hash: state.algorithm.hash.name }));
    if (state.type !== (operation === "sign" ? "private" : "public")) fail("InvalidAccessError", "This is the wrong key of the pair.");
    return run(Object.assign(request, { hash: algorithm.hash.name, curve: state.algorithm.namedCurve }));
  }

  // Web Cryptography Level 2 §24.4.2, §33.4.1 and §34.4.1 "derive bits"
  async function derive(algorithm, state, length, keep) {
    if (algorithm.name === "ECDH") {
      var other = keys.stateOf(algorithm.public);
      if (other.type !== "public" || state.type !== "private" || other.algorithm.name !== "ECDH" || other.algorithm.namedCurve !== state.algorithm.namedCurve) {
        fail("InvalidAccessError", "The two keys do not fit together.");
      }
      return run({ op: "agree", key: state.material, publicKey: other.material, curve: state.algorithm.namedCurve, bits: length === null ? undefined : length, keep: keep });
    }
    if (length === null || length % 8) fail("OperationError", "The length must be a multiple of 8.");
    if (algorithm.name === "HKDF" && length > 255 * 8 * algorithms.hashBytes(algorithm.hash.name)) fail("OperationError", "There are not so many bits.");
    if (algorithm.name === "PBKDF2" && algorithm.iterations === 0) fail("OperationError", "There must be an iteration.");
    if (length === 0) return new Uint8Array(0);
    return run({
      op: algorithm.name, key: state.material, salt: algorithm.salt, info: algorithm.info, iterations: algorithm.iterations, hash: algorithm.hash.name, length: length / 8, keep: keep,
    });
  }

  function importedData(format, data) {
    if (format !== "jwk") return bytes(data);
    if (data === null || typeof data !== "object" || data instanceof ArrayBuffer || ArrayBuffer.isView(data)) throw new TypeError("The key must be a JSON Web Key");
    return data;
  }

  // MARK: - New keys

  async function generate(algorithm, access) {
    var name = algorithm.name;
    keys.checkUsages(access.usages, name, "secret");
    if (name !== "ECDSA" && name !== "ECDH") {
      if (name === "HMAC" && algorithm.length === 0) fail("OperationError", "The key must not be empty.");
      var length = algorithms.keyLength(algorithm);
      var secret = await run({ op: "random", length: Math.ceil(length / 8), bits: length, keep: kept(access.extractable) });
      keys.needUsages(access.usages);
      return keys.make("secret", name === "HMAC" ? { name: name, hash: algorithm.hash, length: length } : { name: name, length: length }, secret, access);
    }
    if (!formats.isCurve(algorithm.namedCurve)) fail("NotSupportedError", "The curve is not known.");
    var scalar = await run({ op: "newCurveKey", curve: algorithm.namedCurve, keep: kept(access.extractable) });
    var point = await run({ op: "publicKey", curve: algorithm.namedCurve, key: scalar, keep: kept(true) });
    var own = { name: name, namedCurve: algorithm.namedCurve };
    function chosen(names) { return access.usages.filter(function (usage) { return names.indexOf(usage) !== -1; }); }
    var secretUsages = chosen(name === "ECDSA" ? ["sign"] : ["deriveKey", "deriveBits"]);
    keys.needUsages(secretUsages);
    return {
      publicKey: keys.make("public", own, point, { usages: chosen(name === "ECDSA" ? ["verify"] : []), extractable: true }),
      privateKey: keys.make("private", own, scalar, { usages: secretUsages, extractable: access.extractable }),
    };
  }

  // MARK: - Methods

  __exposeClass(class SubtleCrypto {
    constructor() {
      throw new TypeError("Illegal constructor");
    }

    async encrypt(algorithm, key, data) {
      check(this, arguments, 3);
      keys.stateOf(key);
      data = bytes(data);
      algorithm = normalize(algorithm, "encrypt");
      return (await cipher("encrypt", { algorithm: algorithm, state: keys.forUse(key, algorithm, "encrypt") }, data)).buffer;
    }

    async decrypt(algorithm, key, data) {
      check(this, arguments, 3);
      keys.stateOf(key);
      data = bytes(data);
      algorithm = normalize(algorithm, "decrypt");
      return (await cipher("decrypt", { algorithm: algorithm, state: keys.forUse(key, algorithm, "decrypt") }, data)).buffer;
    }

    async sign(algorithm, key, data) {
      check(this, arguments, 3);
      keys.stateOf(key);
      data = bytes(data);
      algorithm = normalize(algorithm, "sign");
      return (await sign("sign", algorithm, keys.forUse(key, algorithm, "sign"), { data: data })).buffer;
    }

    async verify(algorithm, key, signature, data) {
      check(this, arguments, 4);
      keys.stateOf(key);
      signature = bytes(signature);
      data = bytes(data);
      algorithm = normalize(algorithm, "verify");
      return (await sign("verify", algorithm, keys.forUse(key, algorithm, "verify"), { data: data, signature: signature }))[0] === 1;
    }

    async digest(algorithm, data) {
      check(this, arguments, 2);
      data = bytes(data);
      return (await run({ op: "digest", hash: normalize(algorithm, "digest").name, data: data })).buffer;
    }

    async generateKey(algorithm, extractable, keyUsages) {
      check(this, arguments, 3);
      var usages = keys.usagesOf(keyUsages);
      return generate(normalize(algorithm, "generateKey"), { usages: usages, extractable: !!extractable });
    }

    async deriveKey(algorithm, baseKey, derivedKeyType, extractable, keyUsages) {
      check(this, arguments, 5);
      keys.stateOf(baseKey);
      var access = { usages: keys.usagesOf(keyUsages), extractable: !!extractable };
      algorithm = normalize(algorithm, "deriveBits");
      var wanted = normalize(derivedKeyType, "importKey"), sized = normalize(derivedKeyType, "get key length");
      var state = keys.forUse(baseKey, algorithm, "deriveKey");
      var secret = await derive(algorithm, state, algorithms.keyLength(sized), kept(access.extractable));
      return formats.import(run, { format: "raw", secret: secret, algorithm: wanted, access: access });
    }

    async deriveBits(algorithm, baseKey, length) {
      check(this, arguments, 2);
      keys.stateOf(baseKey);
      length = length === undefined || length === null ? null : algorithms.long(length);
      algorithm = normalize(algorithm, "deriveBits");
      return (await derive(algorithm, keys.forUse(baseKey, algorithm, "deriveBits"), length)).buffer;
    }

    async importKey(format, keyData, algorithm, extractable, keyUsages) {
      check(this, arguments, 5);
      format = formatOf(format);
      var access = { usages: keys.usagesOf(keyUsages), extractable: !!extractable };
      var data = importedData(format, keyData);
      return formats.import(run, { format: format, data: data, algorithm: normalize(algorithm, "importKey"), access: access });
    }

    async exportKey(format, key) {
      check(this, arguments, 2);
      format = formatOf(format);
      var result = await formats.export(run, format, key);
      return format === "jwk" ? result : new Uint8Array(result).buffer;
    }

    // Web Cryptography Level 2 §14.3.11: a cipher that cannot wrap keys itself encrypts the exported key.
    async wrapKey(format, key, wrappingKey, wrapAlgorithm) {
      check(this, arguments, 4);
      format = formatOf(format);
      keys.stateOf(key);
      keys.stateOf(wrappingKey);
      var algorithm = normalize(wrapAlgorithm, "encrypt");
      var state = keys.forUse(wrappingKey, algorithm, "wrapKey");
      var plain = await formats.export(run, format, key);
      return (await cipher("encrypt", { algorithm: algorithm, state: state }, format === "jwk" ? new TextEncoder().encode(JSON.stringify(plain)) : plain)).buffer;
    }

    // Web Cryptography Level 2 §14.3.12
    async unwrapKey(format, wrappedKey, unwrappingKey, unwrapAlgorithm, unwrappedKeyAlgorithm, extractable, keyUsages) {
      check(this, arguments, 7);
      format = formatOf(format);
      keys.stateOf(unwrappingKey);
      var data = bytes(wrappedKey), access = { usages: keys.usagesOf(keyUsages), extractable: !!extractable };
      var algorithm = normalize(unwrapAlgorithm, "decrypt"), wanted = normalize(unwrappedKeyAlgorithm, "importKey");
      var state = keys.forUse(unwrappingKey, algorithm, "unwrapKey");
      var plain = await cipher("decrypt", { algorithm: algorithm, state: state }, data, { keep: kept(access.extractable), shape: format === "jwk" ? "jwk" : undefined });
      if (format !== "jwk") return formats.import(run, { format: format, secret: plain, algorithm: wanted, access: access });
      if (plain.members === null) fail("DataError", "The wrapped key is not a JSON Web Key.");
      return formats.import(run, { format: format, data: plain.members, secret: plain.secret, algorithm: wanted, access: access });
    }

    get [Symbol.toStringTag]() { return "SubtleCrypto"; }
  });

  instance = Object.create(SubtleCrypto.prototype);

  Object.defineProperty(Crypto.prototype, "subtle", {
    configurable: true,
    enumerable: true,
    get: function () {
      if (this !== __crypto) throw new TypeError("Not a Crypto");
      return instance;
    },
  });
})();
