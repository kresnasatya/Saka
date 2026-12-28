// MARK: - CSSStyleDeclaration

// CSSOM §6.6.1
var __styles = (function () {
  var states = new WeakMap();
  var names = new Set(_styleNames().split(" "));

  function state(style) {
    var found = states.get(style);
    if (!found) throw new TypeError("Not a CSSStyleDeclaration");
    return found;
  }

  // CSSOM §6.6.1 "CSS property to IDL attribute", the other way around.
  function cssName(name) {
    if (typeof name !== "string") return null;
    if (name === "cssFloat") return "float";
    var dashed = name.replace(/[A-Z]/g, function (letter) { return "-" + letter.toLowerCase(); });
    return names.has(dashed) ? dashed : null;
  }

  var traps = {
    get: function (target, name, style) {
      var property = cssName(name);
      if (property) return state(style).read(property);
      if (typeof name === "string" && /^\d+$/.test(name)) return state(style).names()[name];
      return Reflect.get(target, name, style);
    },
    set: function (target, name, value, style) {
      var property = cssName(name);
      if (property) state(style).write(property, value === null ? "" : String(value), "");
      else if (name in target) return Reflect.set(target, name, value, style);
      else Object.defineProperty(target, name, { configurable: true, enumerable: true, writable: true, value: value });
      return true;
    },
    has: function (target, name) { return cssName(name) !== null || name in target; },
  };

  return {
    state: state,
    make: function (own) {
      var style = new Proxy(Object.create(CSSStyleDeclaration.prototype), traps);
      states.set(style, own);
      return style;
    },
  };
})();

function __propertyName(name) {
  name = String(name);
  return name.slice(0, 2) === "--" ? name : name.toLowerCase();
}

__exposeClass(class CSSStyleDeclaration {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get cssText() { return __styles.state(this).text(); }
  set cssText(value) { __styles.state(this).setText(String(value)); }
  get length() { return __styles.state(this).names().length; }
  get parentRule() { return null; }

  item(index) {
    return __styles.state(this).names()[index >>> 0] || "";
  }

  getPropertyValue(name) {
    return __styles.state(this).read(__propertyName(name));
  }

  getPropertyPriority(name) {
    return __styles.state(this).priority(__propertyName(name));
  }

  setProperty(name, value, priority) {
    __needArguments(arguments, 2);
    priority = priority === undefined || priority === null ? "" : String(priority).toLowerCase();
    if (priority === "" || priority === "important") __styles.state(this).write(__propertyName(name), value === null ? "" : String(value), priority);
  }

  removeProperty(name) {
    var old = this.getPropertyValue(name);
    __styles.state(this).write(__propertyName(name), "", "");
    return old;
  }
});

Object.defineProperty(CSSStyleDeclaration.prototype, Symbol.toStringTag, { configurable: true, value: "CSSStyleDeclaration" });
CSSStyleDeclaration.prototype[Symbol.iterator] = function () { return __styles.state(this).names()[Symbol.iterator](); };

// A style that is kept as text: the style attribute of an element, or the block of a rule.
function __textStyle(read, write) {
  return __styles.make({
    read: function (name) { return _styleValue(read(), name); },
    priority: function (name) { return _isStyleImportant(read(), name) ? "important" : ""; },
    names: function () { return __splitNames(_styleNamesIn(read())); },
    text: function () { return _styleText(read()); },
    setText: function (text) { write(text); },
    write: function (name, value, priority) { write(_styleWith(read(), name, value, priority === "important"), name, value, priority); },
  });
}

// MARK: - element.style

// CSSOM §7.1
var __inlineStyles = new WeakMap();

__defineOn(__pageElements, "style", {
  get: function () {
    var element = this;
    __handleOf(element);
    if (!__inlineStyles.has(element)) {
      __inlineStyles.set(element, __textStyle(function () {
        var owner = __adoption.ownerOf(element);
        return owner && owner._getAttribute(owner.__handleOf(element), "style") || "";
      }, function (text, name, value, priority) {
        var owner = __adoption.ownerOf(element);
        if (!owner) return;
        owner.__nodes.pin(element);
        if (name === undefined) owner._setAttribute(owner.__handleOf(element), "style", text);
        else owner._setInlineStyle(owner.__handleOf(element), name, value, priority === "important");
      }));
    }
    return __inlineStyles.get(element);
  },
  set: function (value) {
    _setAttribute(__handleOf(this), "style", String(value));
  },
});

function __splitNames(text) {
  return text ? text.split(" ") : [];
}

// MARK: - getComputedStyle

function __refuseStyleChange() {
  throw __domException("NoModificationAllowedError", "A computed style cannot be changed.");
}

__exposeFunctions(getComputedStyle);

// CSSOM §7.2. Saka has no pseudo-elements, so the style of one has no properties.
function getComputedStyle(element, pseudo) {
  __needArguments(arguments, 1);
  if (!(element instanceof Element)) throw new TypeError("Not an element");
  var handle = __handleOf(element);
  var isEmpty = pseudo !== undefined && pseudo !== null && String(pseudo)[0] === ":";
  return __styles.make({
    read: function (name) { return isEmpty ? "" : _computedStyle(__adoption.handleHere(element), name); },
    priority: function () { return ""; },
    names: function () { return isEmpty || _computedStyle(handle, "display") === "" ? [] : __splitNames(_computedStyleNames()); },
    text: function () { return ""; },
    setText: __refuseStyleChange,
    write: __refuseStyleChange,
  });
}
