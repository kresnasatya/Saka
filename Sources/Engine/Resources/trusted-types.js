// MARK: - Trusted values

// Trusted Types §2.2.1
__exposeClass(class TrustedHTML {
  constructor() { throw new TypeError("Illegal constructor"); }
  toString() { return __trustedTypes.textOf("TrustedHTML", this); }
  toJSON() { return __trustedTypes.textOf("TrustedHTML", this); }
  get [Symbol.toStringTag]() { return "TrustedHTML"; }
});

// Trusted Types §2.2.2
__exposeClass(class TrustedScript {
  constructor() { throw new TypeError("Illegal constructor"); }
  toString() { return __trustedTypes.textOf("TrustedScript", this); }
  toJSON() { return __trustedTypes.textOf("TrustedScript", this); }
  get [Symbol.toStringTag]() { return "TrustedScript"; }
});

// Trusted Types §2.2.3
__exposeClass(class TrustedScriptURL {
  constructor() { throw new TypeError("Illegal constructor"); }
  toString() { return __trustedTypes.textOf("TrustedScriptURL", this); }
  toJSON() { return __trustedTypes.textOf("TrustedScriptURL", this); }
  get [Symbol.toStringTag]() { return "TrustedScriptURL"; }
});

// MARK: - TrustedTypePolicy

// Trusted Types §2.3.3
__exposeClass(class TrustedTypePolicy {
  constructor() { throw new TypeError("Illegal constructor"); }
  get name() { return __trustedTypes.policy(this).name; }
  createHTML(input) { return __trustedTypes.create(this, "TrustedHTML", "createHTML", arguments); }
  createScript(input) { return __trustedTypes.create(this, "TrustedScript", "createScript", arguments); }
  createScriptURL(input) { return __trustedTypes.create(this, "TrustedScriptURL", "createScriptURL", arguments); }
  get [Symbol.toStringTag]() { return "TrustedTypePolicy"; }
});

// MARK: - TrustedTypePolicyFactory

// Trusted Types §2.3.2
__exposeClass(class TrustedTypePolicyFactory {
  constructor() { throw new TypeError("Illegal constructor"); }

  createPolicy(policyName, policyOptions) {
    __needArguments(arguments, 1);
    return __trustedTypes.createPolicy(this, policyName, policyOptions);
  }

  isHTML(value) { return __trustedTypes.is("TrustedHTML", value); }
  isScript(value) { return __trustedTypes.is("TrustedScript", value); }
  isScriptURL(value) { return __trustedTypes.is("TrustedScriptURL", value); }
  get emptyHTML() { return __trustedTypes.factory(this).emptyHTML; }
  get emptyScript() { return __trustedTypes.factory(this).emptyScript; }
  get defaultPolicy() { return __trustedTypes.factory(this).defaultPolicy; }

  // Trusted Types §3.10
  getAttributeType(tagName, attribute, elementNs, attrNs) {
    __needArguments(arguments, 2);
    var tag = String(tagName).toLowerCase(), name = String(attribute).toLowerCase();
    var namespace = elementNs || __trustedNamespaces.html;
    var isKnown = Object.values(__trustedNamespaces).indexOf(namespace) !== -1;
    if (!attrNs && isKnown && /^on/.test(name) && typeof HTMLElement === "function" && name in HTMLElement.prototype) return "TrustedScript";
    if (namespace === __trustedNamespaces.svg) return tag === "script" && name === "href" && (!attrNs || attrNs === "http://www.w3.org/1999/xlink") ? "TrustedScriptURL" : null;
    if (attrNs || namespace !== __trustedNamespaces.html) return null;
    return tag === "iframe" && name === "srcdoc" ? "TrustedHTML" : tag === "script" && name === "src" ? "TrustedScriptURL" : null;
  }

  getPropertyType(tagName, property, elementNs) {
    __needArguments(arguments, 2);
    var tag = String(tagName).toLowerCase(), name = String(property);
    if (name === "innerHTML" || name === "outerHTML") return "TrustedHTML";
    if (elementNs && elementNs !== __trustedNamespaces.html) return null;
    if (tag === "iframe" && name === "srcdoc") return "TrustedHTML";
    if (tag !== "script") return null;
    return name === "src" ? "TrustedScriptURL" : ["innerText", "text", "textContent"].indexOf(name) !== -1 ? "TrustedScript" : null;
  }

  get [Symbol.toStringTag]() { return "TrustedTypePolicyFactory"; }
});

var __trustedNamespaces = { html: "http://www.w3.org/1999/xhtml", svg: "http://www.w3.org/2000/svg", mathml: "http://www.w3.org/1998/Math/MathML" };

// MARK: - Policies and values

var __trustedTypes = (function () {
  var values = new WeakMap();
  var policies = new WeakMap();
  var factories = new WeakMap();
  var prototypes = {
    TrustedHTML: TrustedHTML.prototype, TrustedScript: TrustedScript.prototype, TrustedScriptURL: TrustedScriptURL.prototype,
    TrustedTypePolicy: TrustedTypePolicy.prototype, TrustedTypePolicyFactory: TrustedTypePolicyFactory.prototype,
  };

  function make(kind, text) {
    var value = Object.create(prototypes[kind]);
    values.set(value, { kind: kind, text: text });
    return value;
  }

  function check(map, object, name) {
    if (!map.has(object)) throw new TypeError("Not a " + name);
    return map.get(object);
  }

  function is(kind, value) {
    return values.has(value) && values.get(value).kind === kind;
  }

  // Trusted Types §2.3.4
  function readOptions(options) {
    if (options === undefined || options === null) options = {};
    if (Object(options) !== options) throw new TypeError("The options of a policy must be an object");
    var read = {};
    ["createHTML", "createScript", "createScriptURL"].forEach(function (name) {
      var callback = options[name];
      if (callback !== undefined && typeof callback !== "function") throw new TypeError(name + " must be a function");
      read[name] = callback;
    });
    return read;
  }

  return {
    is: is,
    has: function (object) { return values.has(object) || policies.has(object) || factories.has(object); },

    textOf: function (kind, value) {
      if (!is(kind, value)) throw new TypeError("Not a " + kind);
      return values.get(value).text;
    },

    factory: function (object) { return check(factories, object, "TrustedTypePolicyFactory"); },
    policy: function (object) { return check(policies, object, "TrustedTypePolicy"); },

    makeFactory: function () {
      var factory = Object.create(prototypes.TrustedTypePolicyFactory);
      factories.set(factory, { names: new Set(), defaultPolicy: null, emptyHTML: make("TrustedHTML", ""), emptyScript: make("TrustedScript", "") });
      return factory;
    },

    // Trusted Types §3.1
    createPolicy: function (factory, name, options) {
      var state = check(factories, factory, "TrustedTypePolicyFactory");
      name = `${name}`;
      options = readOptions(options);
      if (!_allowsTrustedTypePolicy(name, state.names.has(name))) throw new TypeError("The page's Content Security Policy does not allow the policy '" + name + "'");
      if (name === "default" && state.defaultPolicy) throw new TypeError("There is already a default policy");
      var policy = Object.create(prototypes.TrustedTypePolicy);
      policies.set(policy, { name: name, options: options });
      if (name === "default") state.defaultPolicy = policy;
      state.names.add(name);
      if (options.createScript) __runTrustedScriptsInEval();
      return policy;
    },

    // Trusted Types §3.2 and §3.3
    create: function (policy, kind, functionName, args) {
      var state = check(policies, policy, "TrustedTypePolicy");
      __needArguments(args, 1);
      args = Array.from(args);
      args[0] = `${args[0]}`;
      var callback = state.options[functionName];
      if (!callback) throw new TypeError("The policy '" + state.name + "' has no " + functionName);
      var value = Reflect.apply(callback, undefined, args);
      return make(kind, value === null || value === undefined ? "" : `${value}`);
    },
  };
})();

// Trusted Types §4.1.1
(function () {
  var factory = __trustedTypes.makeFactory();
  Object.defineProperty(__globalThis, "trustedTypes", { configurable: true, enumerable: true, get: function () { return factory; } });
})();
