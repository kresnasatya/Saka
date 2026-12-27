// MARK: - Token lists

var __tokenLists = (function () {
  var elements = new WeakMap();

  function elementOf(list) {
    var element = elements.get(list);
    if (!element) throw new TypeError("Not a DOMTokenList");
    return element;
  }

  function tokensOf(list) {
    return Array.from(new Set((elementOf(list).getAttribute("class") || "").split(/[\t\n\f\r ]+/).filter(Boolean)));
  }

  function tokenAt(target, name) {
    return typeof name === "string" && /^(0|[1-9]\d*)$/.test(name) ? tokensOf(target)[name] : undefined;
  }

  var traps = {
    get: function (target, name, list) {
      var token = tokenAt(target, name);
      return token === undefined ? Reflect.get(target, name, list) : token;
    },
    has: function (target, name) { return name in target || tokenAt(target, name) !== undefined; },
    set: function (target, name, value, list) { return typeof name === "string" && /^\d+$/.test(name) || Reflect.set(target, name, value, list); },
    getOwnPropertyDescriptor: function (target, name) {
      var token = tokenAt(target, name);
      return token === undefined ? Reflect.getOwnPropertyDescriptor(target, name) : { value: token, writable: false, enumerable: true, configurable: true };
    },
    ownKeys: function (target) { return tokensOf(target).map(function (_, index) { return String(index); }).concat(Reflect.ownKeys(target)); },
  };

  return {
    elementOf: elementOf,
    tokensOf: tokensOf,

    of: function (element) {
      return __nodeLists.ownedBy(element, "classList", function () {
        var target = Object.create(DOMTokenList.prototype), list = new Proxy(target, traps);
        elements.set(target, element);
        elements.set(list, element);
        return list;
      });
    },

    // DOM §7.1 "update steps": an element with no class attribute and nothing to write
    // keeps having no class attribute.
    update: function (list, tokens) {
      var element = elementOf(list);
      if (tokens.length > 0 || element.hasAttribute("class")) element.setAttribute("class", tokens.join(" "));
    },

    checked: function (token) {
      token = String(token);
      if (token === "") throw __domException("SyntaxError", "The token must not be empty.");
      if (/[\t\n\f\r ]/.test(token)) throw __domException("InvalidCharacterError", "The token must not contain whitespace.");
      return token;
    },
  };
})();

// MARK: - DOMTokenList

// DOM §7.1
__exposeClass(class DOMTokenList {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get length() { return __tokenLists.tokensOf(this).length; }
  get value() { return __tokenLists.elementOf(this).getAttribute("class") || ""; }
  set value(value) { __tokenLists.elementOf(this).setAttribute("class", value); }
  get [Symbol.toStringTag]() { return "DOMTokenList"; }

  item(index) {
    var tokens = __tokenLists.tokensOf(this);
    __needArguments(arguments, 1);
    return index >>> 0 < tokens.length ? tokens[index >>> 0] : null;
  }

  contains(token) {
    var tokens = __tokenLists.tokensOf(this);
    __needArguments(arguments, 1);
    return tokens.indexOf(String(token)) !== -1;
  }

  add() {
    var tokens = __tokenLists.tokensOf(this);
    __tokenLists.update(this, Array.from(new Set(tokens.concat(Array.from(arguments, __tokenLists.checked)))));
  }

  remove() {
    var tokens = __tokenLists.tokensOf(this), removed = Array.from(arguments, __tokenLists.checked);
    __tokenLists.update(this, tokens.filter(function (token) { return removed.indexOf(token) === -1; }));
  }

  toggle(token, force) {
    var tokens = __tokenLists.tokensOf(this);
    __needArguments(arguments, 1);
    token = __tokenLists.checked(token);
    var isThere = tokens.indexOf(token) !== -1;
    if (force !== undefined && !!force === isThere) return isThere;
    __tokenLists.update(this, isThere ? tokens.filter(function (item) { return item !== token; }) : tokens.concat(token));
    return !isThere;
  }

  // DOM §7.1 and Infra §5.1.3 "replace"
  replace(token, newToken) {
    var tokens = __tokenLists.tokensOf(this);
    __needArguments(arguments, 2);
    token = String(token);
    newToken = String(newToken);
    if (token === "" || newToken === "") throw __domException("SyntaxError", "The token must not be empty.");
    __tokenLists.checked(token);
    __tokenLists.checked(newToken);
    if (tokens.indexOf(token) === -1) return false;
    var place = tokens.findIndex(function (item) { return item === token || item === newToken; });
    __tokenLists.update(this, tokens.map(function (item, index) { return index === place ? newToken : item; }).filter(function (item, index) {
      return index === place || item !== token && item !== newToken;
    }));
    return true;
  }

  supports(token) {
    __tokenLists.elementOf(this);
    __needArguments(arguments, 1);
    throw new TypeError("The class attribute has no list of supported tokens");
  }

  toString() { return this.value; }
});

// Web IDL §3.7.9
["entries", "keys", "values", "forEach"].forEach(function (name) {
  __defineOn([DOMTokenList], name, { writable: true, value: Array.prototype[name] });
});
__defineOn([DOMTokenList], Symbol.iterator, { writable: true, enumerable: false, value: Array.prototype.values });

__defineOn([Element], "classList", {
  get: function () {
    __handleOf(this);
    return __tokenLists.of(this);
  },
  set: function (value) { this.classList.value = value; },
});
