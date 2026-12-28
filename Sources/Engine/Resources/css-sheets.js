// MARK: - Splitting a sheet into rules

// CSS Syntax 3 §5.4.1 "consume a list of rules"
var __ruleSources = (function () {
  var strings = "\"(?:\\\\[\\s\\S]|[^\"\\\\])*\"?|'(?:\\\\[\\s\\S]|[^'\\\\])*'?";
  var comments = new RegExp("(" + strings + ")|/\\*[\\s\\S]*?(?:\\*/|$)|<!--|-->", "g");
  var marks = new RegExp(strings + "|\\\\[\\s\\S]|[{};()]", "g");

  return function (text) {
    text = text.replace(comments, function (all, string) { return string === undefined ? " " : string; });
    var rules = [], start = 0, open = -1, depth = 0, parentheses = 0, mark;
    marks.lastIndex = 0;
    while ((mark = marks.exec(text))) {
      var sign = mark[0];
      if (sign === "(") parentheses++;
      else if (sign === ")") parentheses = Math.max(0, parentheses - 1);
      else if (sign === "{" && parentheses === 0) {
        if (depth++ === 0) open = mark.index;
      } else if (sign === "}") {
        parentheses = 0;
        if (depth === 0) start = marks.lastIndex;
        else if (--depth === 0) {
          rules.push({ source: text.slice(start, marks.lastIndex).trim(), prelude: text.slice(start, open).trim(), block: text.slice(open + 1, mark.index) });
          start = marks.lastIndex;
        }
      } else if (sign === ";" && depth === 0 && parentheses === 0 && text.slice(start, mark.index).trim()[0] === "@") {
        rules.push({ source: text.slice(start, marks.lastIndex).trim(), prelude: text.slice(start, mark.index).trim(), block: null });
        start = marks.lastIndex;
      }
    }
    if (depth > 0) rules.push({ source: text.slice(start).trim() + "}".repeat(depth), prelude: text.slice(start, open).trim(), block: text.slice(open + 1) + "}".repeat(depth - 1) });
    return rules;
  };
})();

// MARK: - Rules

// CSSOM §6.4. A rule keeps its own source until it is changed.
var __cssRules = (function () {
  var records = new WeakMap();
  var groups = { media: "CSSMediaRule", supports: "CSSSupportsRule", layer: "CSSLayerBlockRule", container: "CSSContainerRule", keyframes: "CSSKeyframesRule", "-webkit-keyframes": "CSSKeyframesRule" };
  var blocks = { "font-face": "CSSFontFaceRule", page: "CSSPageRule", property: "CSSPropertyRule" };
  var statements = { import: "CSSImportRule", namespace: "CSSNamespaceRule", layer: "CSSLayerStatementRule" };

  function own(list, name) {
    return Object.prototype.hasOwnProperty.call(list, name) ? list[name] : null;
  }

  function describe(source, parent) {
    if (parent.kind === "CSSKeyframesRule") return source.block === null ? null : { kind: "CSSKeyframeRule", head: source.prelude };
    if (source.prelude[0] !== "@") return source.block === null || !source.prelude ? null : { kind: "CSSStyleRule", head: source.prelude };
    var parts = /^@([-\w]+)\s*([\s\S]*)$/.exec(source.prelude);
    if (!parts) return null;
    var name = parts[1].toLowerCase();
    var kind = source.block === null ? own(statements, name) : own(groups, name) || own(blocks, name);
    return kind && { kind: kind, at: name, head: parts[2] };
  }

  function parse(text, parent) {
    return __ruleSources(text).map(function (source) {
      var found = describe(source, parent);
      return found && { kind: found.kind, at: found.at, head: found.head, body: source.block, source: source.source, parent: parent, rules: null, rule: null };
    }).filter(Boolean);
  }

  function rulesOf(record) {
    if (!record.rules) record.rules = parse(record.body, record);
    return record.rules;
  }

  function isGroup(record) {
    return record.kind === "sheet" || record.kind === "CSSKeyframesRule" || own(groups, record.at) === record.kind;
  }

  function sourceOf(record) {
    if (record.source !== null) return record.source;
    if (isGroup(record)) {
      var inside = record.rules ? record.rules.map(sourceOf).join("\n") : record.body;
      return record.kind === "sheet" ? inside : "@" + record.at + " " + record.head + " {\n" + inside + "\n}";
    }
    return (record.at ? "@" + record.at + " " : "") + record.head + " { " + record.body + " }";
  }

  function change(record) {
    for (var top = record; top; top = top.parent) {
      top.source = null;
      if (top.kind === "sheet") top.changed();
    }
  }

  function insert(record, text, index) {
    var found = parse(String(text), record), rules = rulesOf(record);
    if (found.length !== 1 || __ruleSources(String(text)).length !== 1) throw __domException("SyntaxError", "This is not one rule.");
    index = index >>> 0;
    if (index > rules.length) throw __domException("IndexSizeError", "There is no such place in the list.");
    rules.splice(index, 0, found[0]);
    change(record);
    return index;
  }

  function remove(record, index) {
    var rules = rulesOf(record);
    if (index >>> 0 >= rules.length) throw __domException("IndexSizeError", "There is no such rule.");
    rules.splice(index >>> 0, 1)[0].parent = null;
    change(record);
  }

  return {
    recordOf: function (object) {
      var record = records.get(object);
      if (!record) throw new TypeError("Not a CSS rule");
      return record;
    },
    ruleOf: function (record) {
      if (!record.rule) {
        record.rule = Object.create(__cssRuleClasses[record.kind].prototype);
        records.set(record.rule, record);
      }
      return record.rule;
    },
    sheet: function (text, changed) { return { kind: "sheet", body: text, source: text, parent: null, rules: null, changed: changed }; },
    rulesOf: rulesOf, sourceOf: sourceOf, change: change, insert: insert, remove: remove,
  };
})();

// CSS Syntax 3 §5.4.9: white space between tokens does not count, so it is written in one way.
function __tidyText(text) {
  return text.replace(/("(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*')|\s*(,)\s*|\s+/g, function (all, string, comma) {
    return string || (comma ? ", " : " ");
  }).trim();
}

function __tidySelector(text) {
  return __tidyText(text.replace(/(\[[^\]]*\]|\([^)]*\)|"[^"]*"|'[^']*')|\s*([>+~])\s*/g, function (all, kept, sign) { return kept || " " + sign + " "; }));
}

// MARK: - Lists

function __liveList(constructor, items) {
  return new Proxy(Object.create(constructor.prototype), {
    get: function (target, name, list) {
      if (typeof name === "string" && /^\d+$/.test(name)) return items()[name];
      if (name === "length") return items().length;
      if (name === "item") return function item(index) { return items()[index >>> 0] || null; };
      if (name === Symbol.iterator) return function () { return items()[Symbol.iterator](); };
      return Reflect.get(target, name, list);
    },
    has: function (target, name) { return name in target || typeof name === "string" && /^\d+$/.test(name) && name < items().length; },
  });
}

["CSSRuleList", "StyleSheetList", "MediaList"].forEach(function (name) {
  var constructor = { [name]: class { constructor() { throw new TypeError("Illegal constructor"); } } }[name];
  Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: name });
  Object.defineProperty(constructor.prototype, "length", { configurable: true, enumerable: true, get: function () { return 0; } });
  __exposeClass(constructor);
});

// CSSOM §4.4
function __mediaList(read, write) {
  function queries() { return read() ? __tidyText(read()).split(", ") : []; }
  var list = __liveList(MediaList, queries);
  Object.defineProperty(list, "mediaText", { enumerable: true, get: function () { return __tidyText(read()); }, set: function (value) { write(value === null ? "" : String(value)); } });
  Object.defineProperty(list, "appendMedium", { value: function (medium) { if (queries().indexOf(__tidyText(medium)) === -1) write(queries().concat(medium).join(", ")); } });
  Object.defineProperty(list, "deleteMedium", { value: function (medium) {
    if (queries().indexOf(__tidyText(medium)) === -1) throw __domException("NotFoundError", "There is no such medium.");
    write(queries().filter(function (query) { return query !== __tidyText(medium); }).join(", "));
  } });
  return list;
}

// MARK: - Rule classes

var __cssRuleClasses = (function () {
  var recordOf = __cssRules.recordOf;
  var classes = { __proto__: null };

  function expose(name, parent, members) {
    var constructor = { [name]: class extends (parent || Object) { constructor() { throw new TypeError("Illegal constructor"); } } }[name];
    Object.keys(members).forEach(function (key) {
      var member = Object.getOwnPropertyDescriptor(members, key);
      Object.defineProperty(constructor.prototype, key, Object.assign(member, { configurable: true, enumerable: true }));
    });
    Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: name });
    __exposeClass(constructor);
    return classes[name] = constructor;
  }

  function edit(rule, change) {
    var record = recordOf(rule);
    change(record);
    __cssRules.change(record);
  }

  function styleOf(rule) {
    var record = recordOf(rule);
    if (!record.style) {
      record.style = __textStyle(function () { return record.body; }, function (text) { edit(rule, function () { record.body = text; }); });
    }
    return record.style;
  }

  function declarations(record) {
    var text = _styleText(record.body);
    return text ? "{ " + text + " }" : "{ }";
  }

  function inside(rule) {
    var lines = __cssRules.rulesOf(recordOf(rule)).map(function (record) { return "  " + __cssRules.ruleOf(record).cssText.replace(/\n/g, "\n  "); });
    return "{\n" + lines.join("\n") + (lines.length ? "\n" : "") + "}";
  }

  expose("CSSRule", null, {
    get type() { return ({ CSSStyleRule: 1, CSSImportRule: 3, CSSMediaRule: 4, CSSFontFaceRule: 5, CSSPageRule: 6, CSSKeyframesRule: 7, CSSKeyframeRule: 8, CSSNamespaceRule: 10, CSSSupportsRule: 12 })[recordOf(this).kind] || 0; },
    get cssText() {
      var record = recordOf(this);
      return "@" + record.at + (record.head ? " " + __tidyText(record.head) : "") + (record.body === null ? ";" : " " + declarations(record));
    },
    set cssText(value) {},
    get parentRule() {
      var parent = recordOf(this).parent;
      return parent && parent.kind !== "sheet" ? __cssRules.ruleOf(parent) : null;
    },
    get parentStyleSheet() {
      var top = recordOf(this);
      while (top.parent) top = top.parent;
      return top.kind === "sheet" ? top.object : null;
    },
  });
  ["STYLE_RULE", "CHARSET_RULE", "IMPORT_RULE", "MEDIA_RULE", "FONT_FACE_RULE", "PAGE_RULE", "KEYFRAMES_RULE", "KEYFRAME_RULE", "MARGIN_RULE", "NAMESPACE_RULE", null, "SUPPORTS_RULE"].forEach(function (name, index) {
    if (name) [CSSRule, CSSRule.prototype].forEach(function (object) { Object.defineProperty(object, name, { enumerable: true, value: index + 1 }); });
  });

  expose("CSSStyleRule", CSSRule, {
    get selectorText() { return __tidySelector(recordOf(this).head); },
    set selectorText(value) { edit(this, function (record) { record.head = String(value); }); },
    get style() { return styleOf(this); },
    set style(value) { styleOf(this).cssText = value; },
    get cssText() { return this.selectorText + " " + declarations(recordOf(this)); },
  });

  var grouping = {
    get cssRules() {
      var record = recordOf(this);
      if (!record.list) record.list = __liveList(CSSRuleList, function () { return __cssRules.rulesOf(record).map(__cssRules.ruleOf); });
      return record.list;
    },
    get cssText() { return "@" + recordOf(this).at + " " + (recordOf(this).head ? __tidyText(recordOf(this).head) + " " : "") + inside(this); },
  };
  expose("CSSGroupingRule", CSSRule, Object.create(Object.prototype, Object.assign(Object.getOwnPropertyDescriptors(grouping), Object.getOwnPropertyDescriptors({
    insertRule: function insertRule(text, index) {
      __needArguments(arguments, 1);
      return __cssRules.insert(recordOf(this), text, index);
    },
    deleteRule: function deleteRule(index) { __cssRules.remove(recordOf(this), index); },
  }))));
  expose("CSSConditionRule", CSSGroupingRule, { get conditionText() { return __tidyText(recordOf(this).head); } });
  expose("CSSMediaRule", CSSConditionRule, {
    get media() {
      var rule = this, record = recordOf(rule);
      if (!record.media) record.media = __mediaList(function () { return record.head; }, function (text) { edit(rule, function () { record.head = text; }); });
      return record.media;
    },
  });
  expose("CSSSupportsRule", CSSConditionRule, {});
  expose("CSSContainerRule", CSSConditionRule, {});
  expose("CSSLayerBlockRule", CSSGroupingRule, { get name() { return __tidyText(recordOf(this).head); } });
  expose("CSSLayerStatementRule", CSSRule, { get nameList() { return __tidyText(recordOf(this).head).split(", "); } });
  expose("CSSKeyframesRule", CSSRule, Object.create(Object.prototype, Object.assign(Object.getOwnPropertyDescriptors(grouping), Object.getOwnPropertyDescriptors({
    get name() { return __tidyText(recordOf(this).head); },
    get length() { return this.cssRules.length; },
    appendRule: function appendRule(text) { __cssRules.insert(recordOf(this), text, this.length); },
  }))));
  expose("CSSKeyframeRule", CSSRule, {
    get keyText() { return __tidyText(recordOf(this).head); },
    get style() { return styleOf(this); },
    get cssText() { return this.keyText + " " + declarations(recordOf(this)); },
  });
  ["CSSFontFaceRule", "CSSPageRule"].forEach(function (name) { expose(name, CSSRule, { get style() { return styleOf(this); } }); });
  expose("CSSPropertyRule", CSSRule, { get name() { return recordOf(this).head; } });
  expose("CSSNamespaceRule", CSSRule, {});
  expose("CSSImportRule", CSSRule, { get href() { return recordOf(this).head.replace(/^(?:url\(\s*)?["']?([^"')\s]*)[\s\S]*$/i, "$1"); }, get styleSheet() { return null; } });
  return classes;
})();

// MARK: - CSSStyleSheet

// CSSOM §6.1.1
__exposeClass(class StyleSheet {
  constructor() {
    if (new.target === StyleSheet) throw new TypeError("Illegal constructor");
  }

  get type() { return "text/css"; }
  get ownerNode() { return __sheets.state(this).owner(); }
  get parentStyleSheet() { return null; }

  get title() {
    var element = __sheets.state(this).element;
    return element && element.getAttribute("title") || null;
  }

  get href() {
    var element = __sheets.state(this).element;
    return element instanceof HTMLLinkElement ? element.href : null;
  }

  get media() {
    var own = __sheets.state(this);
    if (!own.media) {
      own.media = own.element
        ? __mediaList(function () { return own.element.getAttribute("media") || ""; }, function (text) { own.element.setAttribute("media", text); })
        : __mediaList(function () { return own.mediaText; }, function (text) { own.mediaText = text; own.record.changed(); });
    }
    return own.media;
  }

  get disabled() { return __sheets.state(this).isDisabled; }
  set disabled(value) {
    var own = __sheets.state(this);
    if (own.isDisabled === !!value) return;
    own.isDisabled = !!value;
    own.record.changed();
  }
});

// CSSOM §6.1.2
__exposeClass(class CSSStyleSheet extends StyleSheet {
  constructor(options) {
    super();
    __sheets.construct(this, Object(options));
  }

  // CSSOM §6.1.2 "replace(text)"
  replace(text) {
    var sheet = this, isGiven = arguments.length > 0;
    return new Promise(function (resolve) {
      if (!isGiven) throw new TypeError("Not enough arguments");
      __sheets.replace(sheet, `${text}`);
      resolve(sheet);
    });
  }

  replaceSync(text) {
    __needArguments(arguments, 1);
    __sheets.replace(this, `${text}`);
  }

  get ownerRule() { return null; }
  get rules() { return this.cssRules; }

  get cssRules() {
    var own = __sheets.readable(this);
    if (!own.list) own.list = __liveList(CSSRuleList, function () { return __cssRules.rulesOf(own.record).map(__cssRules.ruleOf); });
    return own.list;
  }

  insertRule(text, index) {
    __needArguments(arguments, 1);
    var own = __sheets.readable(this);
    if (!own.element && /^\s*@import\b/i.test(text)) throw __domException("SyntaxError", "A sheet made by a script cannot import another one.");
    return __cssRules.insert(own.record, text, index);
  }

  deleteRule(index) {
    __needArguments(arguments, 1);
    __cssRules.remove(__sheets.readable(this).record, index);
  }

  addRule(selector, block, index) {
    this.insertRule((selector || "undefined") + " { " + (block || "") + " }", index === undefined ? this.cssRules.length : index);
    return -1;
  }

  removeRule(index) { this.deleteRule(index || 0); }
});

Object.defineProperty(CSSStyleSheet.prototype, Symbol.toStringTag, { configurable: true, value: "CSSStyleSheet" });

var __sheets = (function () {
  var states = new WeakMap();
  var byElement = new WeakMap();

  function state(sheet) {
    var own = states.get(sheet);
    if (!own) throw new TypeError("Not a CSSStyleSheet");
    return own;
  }

  function make(element, source, isReadable) {
    var sheet = Object.create(CSSStyleSheet.prototype);
    var own = {
      element: element, isDisabled: false, isReadable: isReadable,
      record: __cssRules.sheet(source, function () { if (of(element) === sheet) _noteSheetEdit(__adoption.handleHere(element)); }),
      owner: function () { return of(element) === sheet ? element : null; },
    };
    own.record.object = sheet;
    states.set(sheet, own);
    return sheet;
  }

  // CSSOM §6.3: a style element whose text changes gets a new sheet.
  function of(element) {
    var version = _stylesheetVersion(), known = byElement.get(element);
    if (known && known.version === version) return known.sheet;
    var handle = __adoption.handleHere(element), source = _stylesheetSource(handle), isReadable = _isStylesheetReadable(handle);
    if (!known || known.source !== source || known.isReadable !== isReadable) {
      known = { source: source, isReadable: isReadable, sheet: source === undefined ? null : make(element, source, isReadable) };
    }
    known.version = version;
    byElement.set(element, known);
    return known.sheet;
  }

  // CSSOM §6.1.2: a sheet that a script made. Rules of a replaced record no longer change it.
  function fill(sheet, text) {
    var own = state(sheet);
    if (own.record) own.record.object = null;
    var record = __cssRules.sheet(text, function () { if (own.record === record) __adoptedSheets.changed(own); });
    record.object = sheet;
    own.record = record;
    if (!/@import/i.test(text)) return;
    record.rules = __cssRules.rulesOf(record).filter(function (rule) { return rule.kind !== "CSSImportRule"; });
    record.source = null;
  }

  function constructed(sheet) {
    var own = state(sheet);
    if (own.element) throw __domException("NotAllowedError", "The sheet was not made by a script.");
    return own;
  }

  return {
    state: state,
    constructed: constructed,

    construct: function (sheet, options) {
      var media = options.media === undefined ? "" : options.media instanceof MediaList ? options.media.mediaText : String(options.media);
      if (options.baseURL !== undefined && !_parseURL(String(options.baseURL), _baseURL()).href) throw __domException("NotAllowedError", "The address is not valid.");
      states.set(sheet, { element: null, isDisabled: !!options.disabled, isReadable: true, mediaText: media, trees: new Set(), owner: function () { return null; } });
      fill(sheet, "");
    },

    replace: function (sheet, text) {
      constructed(sheet);
      fill(sheet, text);
      state(sheet).record.changed();
    },

    textOfConstructed: function (own) {
      if (own.isDisabled) return "";
      var text = __cssRules.rulesOf(own.record).map(__cssRules.sourceOf).join("\n");
      return own.mediaText ? "@media " + own.mediaText + " {\n" + text + "\n}" : text;
    },

    of: of,
    // CSSOM §6.1.2: the rules of a sheet from another site stay secret.
    readable: function (sheet) {
      var own = state(sheet);
      if (!own.isReadable) throw __domException("SecurityError", "The rules of a sheet from another site cannot be read.");
      return own;
    },
    listOf: function (tree) {
      return __liveList(StyleSheetList, function () { return __selectIn(tree, "style, link").map(of).filter(Boolean); });
    },
    textOf: function (handle) {
      var sheet = of(__nodes.get(handle));
      if (!sheet || state(sheet).isDisabled) return "";
      return state(sheet).isReadable ? __cssRules.sourceOf(state(sheet).record) : null;
    },
  };
})();

function __sheetText(handle) {
  return __sheets.textOf(handle);
}

// MARK: - Adopted sheets

// CSSOM §6.2.3 and Web IDL §3.10 "observable array"
var __adoptedSheets = (function () {
  var known = new WeakMap();

  function treeOf(handle) { return handle === _documentElement() ? __document : __nodes.get(handle); }

  function note(tree) {
    if (tree === __document) _noteSheetEdit(_documentElement());
    else if (tree instanceof ShadowRoot && __nodes.has(tree)) _noteSheetEdit(__handleOf(tree));
  }

  function follow(own, tree) {
    var isKnown = false;
    own.trees.forEach(function (reference) {
      var other = reference.deref();
      if (!other) own.trees.delete(reference);
      else if (other === tree) isKnown = true;
    });
    if (!isKnown) own.trees.add(new WeakRef(tree));
  }

  function isIndex(name) { return typeof name === "string" && /^\d+$/.test(name); }

  function make(tree) {
    var sheets = [];
    var list = new Proxy(sheets, {
      set: function (target, name, value) {
        if (isIndex(name)) {
          if (Number(name) > target.length) return false;
          follow(__sheets.constructed(value), tree);
        } else if (name === "length" && value > target.length) {
          return false;
        }
        target[name] = value;
        note(tree);
        return true;
      },
      deleteProperty: function (target, name) {
        if (!isIndex(name)) return Reflect.deleteProperty(target, name);
        if (Number(name) >= target.length) return true;
        if (Number(name) !== target.length - 1) return false;
        target.length -= 1;
        note(tree);
        return true;
      },
      defineProperty: function (target, name, property) { return !isIndex(name) && Reflect.defineProperty(target, name, property); },
    });
    return { sheets: sheets, list: list };
  }

  function of(tree) {
    if (!known.has(tree)) known.set(tree, make(tree));
    return known.get(tree);
  }

  return {
    listOf: function (tree) { return of(tree).list; },

    replace: function (tree, value) {
      var sheets = Array.from(value), own = of(tree).sheets;
      var states = sheets.map(__sheets.constructed);
      states.forEach(function (state) { follow(state, tree); });
      own.length = 0;
      own.push(...sheets);
      note(tree);
    },

    changed: function (own) {
      own.trees.forEach(function (reference) {
        var tree = reference.deref();
        if (tree && of(tree).sheets.some(function (sheet) { return __sheets.state(sheet) === own; })) note(tree);
        else own.trees.delete(reference);
      });
    },

    textOf: function (handle) {
      return of(treeOf(handle)).sheets.map(function (sheet) { return __sheets.textOfConstructed(__sheets.state(sheet)); }).join("\n");
    },
  };
})();

__defineOn([Document, ShadowRoot], "adoptedStyleSheets", {
  get: function () {
    __needTree(this);
    return __adoptedSheets.listOf(this);
  },
  set: function (value) {
    __needTree(this);
    if (Object(value) !== value || typeof value[Symbol.iterator] !== "function") throw new TypeError("Not a list of sheets");
    __adoptedSheets.replace(this, value);
  },
});

function __needTree(tree) {
  if (tree !== __document) __handleOf(tree);
}

// CSSOM §6.2 and §6.3.2
__defineOn([HTMLStyleElement, HTMLLinkElement], "sheet", {
  get: function () { return __sheets.of(this); },
});

var __sheetLists = new WeakMap();

__defineOn([Document, ShadowRoot], "styleSheets", {
  get: function () {
    if (!__sheetLists.has(this)) __sheetLists.set(this, __sheets.listOf(this));
    return __sheetLists.get(this);
  },
});
