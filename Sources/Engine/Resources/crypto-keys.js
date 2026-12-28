// MARK: - CryptoKey

// Web Cryptography Level 2 §13.4
__exposeClass(class CryptoKey {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get type() { return __cryptoKeys.stateOf(this).type; }

  get extractable() { return __cryptoKeys.stateOf(this).extractable; }

  get algorithm() { return __cryptoKeys.stateOf(this).shownAlgorithm; }

  get usages() { return __cryptoKeys.stateOf(this).shownUsages; }

  get [Symbol.toStringTag]() { return "CryptoKey"; }
});

// MARK: - Key material

// Web Cryptography Level 2 §13.2 "[[handle]]": the bytes stay in the engine, and scripts only know their number.
var __KeyMaterial = (function () {
  var registry = new FinalizationRegistry(function (id) { _forgetKey(id); });

  return class KeyMaterial {
    constructor(id, length) {
      this.id = id;
      this.length = length;
      registry.register(this, id);
    }
  };
})();

// MARK: - Keys

var __cryptoKeys = (function () {
  var states = new WeakMap();
  var allUsages = ["encrypt", "decrypt", "sign", "verify", "deriveKey", "deriveBits", "wrapKey", "unwrapKey"];
  var fail = __cryptoAlgorithms.fail;

  function copyOf(algorithm) {
    return Object.assign({}, algorithm, algorithm.hash ? { hash: { name: algorithm.hash.name } } : {});
  }

  function make(type, algorithm, material, access) {
    var key = Object.create(CryptoKey.prototype);
    var usages = allUsages.filter(function (usage) { return access.usages.indexOf(usage) !== -1; });
    states.set(key, {
      type: type, algorithm: algorithm, material: material, extractable: access.extractable, usages: usages,
      shownAlgorithm: copyOf(algorithm), shownUsages: usages.slice(),
    });
    return key;
  }

  function stateOf(key) {
    var state = states.get(key);
    if (!state) throw new TypeError("Not a CryptoKey");
    return state;
  }

  function usagesOf(value) {
    if (value === null || typeof value !== "object" && typeof value !== "function" || !value[Symbol.iterator]) throw new TypeError("The usages must be a list");
    return Array.from(value, function (usage) {
      if (allUsages.indexOf(String(usage)) === -1) throw new TypeError(usage + " is not a key usage");
      return String(usage);
    });
  }

  function allowed(name, type) {
    switch (name) {
    case "HMAC": return ["sign", "verify"];
    case "ECDSA": return type === "public" ? ["verify"] : type === "private" ? ["sign"] : ["sign", "verify"];
    case "ECDH": return type === "public" ? [] : ["deriveKey", "deriveBits"];
    case "HKDF": case "PBKDF2": return ["deriveKey", "deriveBits"];
    default: return ["encrypt", "decrypt", "wrapKey", "unwrapKey"];
    }
  }

  return {
    make: make,
    stateOf: stateOf,
    usagesOf: usagesOf,
    has: function (value) { return states.has(value); },

    checkUsages: function (usages, name, type) {
      var names = allowed(name, type);
      if (!usages.every(function (usage) { return names.indexOf(usage) !== -1; })) fail("SyntaxError", "A key for " + name + " cannot have these usages.");
    },

    needUsages: function (usages) {
      if (!usages.length) fail("SyntaxError", "The key needs a usage.");
    },

    // Web Cryptography Level 2 §14.3.1: every operation checks the algorithm of its key and then its usages.
    forUse: function (key, algorithm, usage) {
      var state = stateOf(key);
      if (state.algorithm.name !== algorithm.name) fail("InvalidAccessError", "The key is for " + state.algorithm.name + ".");
      if (state.usages.indexOf(usage) === -1) fail("InvalidAccessError", "The key must not be used for " + usage + ".");
      return state;
    },
  };
})();
