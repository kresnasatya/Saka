// MARK: - Node lists

// DOM §4.2.10 and Web IDL §3.9
var __nodeLists = (function () {
  var states = new WeakMap();
  var owned = new WeakMap();

  function stateOf(list) {
    var state = states.get(list);
    if (!state) throw new TypeError("Not a list of nodes");
    return state;
  }

  function indexOf(name) {
    return typeof name === "string" && /^(0|[1-9]\d{0,9})$/.test(name) && Number(name) < 4294967295 ? Number(name) : -1;
  }

  function valueOf(target, name) {
    var index = indexOf(name);
    if (index !== -1) return stateOf(target).at(index);
    return typeof name === "string" && !(name in target) ? stateOf(target).named(name) : null;
  }

  var traps = {
    get: function (target, name, list) {
      var index = indexOf(name);
      if (index !== -1) return stateOf(target).at(index) || undefined;
      if (typeof name !== "string" || name in target) return Reflect.get(target, name, list);
      return stateOf(target).named(name) || undefined;
    },
    set: function (target, name, value, list) {
      var index = indexOf(name), state = stateOf(target);
      if (index === -1 || !state.put) return Reflect.set(target, name, value, list);
      state.put(index, value);
      return true;
    },
    has: function (target, name) {
      return indexOf(name) === -1 && name in target || valueOf(target, name) !== null;
    },
    getOwnPropertyDescriptor: function (target, name) {
      var own = Reflect.getOwnPropertyDescriptor(target, name);
      var value = own ? null : valueOf(target, name);
      return value === null ? own : { value: value, writable: false, enumerable: indexOf(name) !== -1, configurable: true };
    },
    defineProperty: function (target, name, property) {
      return indexOf(name) === -1 && valueOf(target, name) === null && Reflect.defineProperty(target, name, property);
    },
    deleteProperty: function (target, name) {
      return valueOf(target, name) === null && Reflect.deleteProperty(target, name);
    },
    preventExtensions: function () { return false; },
    ownKeys: function (target) {
      var state = stateOf(target), names = state.names().filter(function (name) { return !(name in target); });
      return Array.from({ length: state.length() }, function (_, index) { return String(index); }).concat(names, Reflect.ownKeys(target));
    },
  };

  function make(constructor, state) {
    var target = Object.create(constructor.prototype), list = new Proxy(target, traps);
    states.set(target, state);
    states.set(list, state);
    return list;
  }

  function withoutNames(state) {
    state.named = function () { return null; };
    state.names = function () { return []; };
    return state;
  }

  function live(revision, read) {
    var seen = -1, handles = [];
    function current() {
      var now = revision();
      if (now !== seen) {
        handles = read();
        seen = now;
      }
      return handles;
    }
    return {
      length: function () { return current().length; },
      at: function (index) { return index < current().length ? __nodes.get(handles[index]) : null; },
      nodes: function () { return current().map(__nodes.get); },
    };
  }

  function namesOf(element) {
    return [element.getAttribute("id"), element instanceof HTMLElement ? element.getAttribute("name") : null].filter(Boolean);
  }

  function withNames(state, choose) {
    state.named = function (name) {
      return name === "" ? null : choose(state.nodes().filter(function (element) { return namesOf(element).indexOf(name) !== -1; }), name);
    };
    state.names = function () { return Array.from(new Set(state.nodes().flatMap(namesOf))); };
    return state;
  }

  function first(found) { return found[0] || null; }

  // HTML §2.6.4.2
  function firstOrList(found, name) {
    var form = this;
    if (found.length < 2) return first(found);
    return make(RadioNodeList, withoutNames(live(_domRevision, function () {
      return form.nodes().filter(function (element) { return namesOf(element).indexOf(name) !== -1; }).map(function (element) { return __handleOf(element); });
    })));
  }

  return {
    stateOf: stateOf,

    fixed: function (nodes) {
      return make(NodeList, withoutNames({
        length: function () { return nodes.length; },
        at: function (index) { return nodes[index] || null; },
        nodes: function () { return nodes; },
      }));
    },

    nodes: function (read) { return make(NodeList, withoutNames(live(_treeRevision, read))); },
    nodesByAttribute: function (read) { return make(NodeList, withoutNames(live(_domRevision, read))); },
    elements: function (read) { return make(HTMLCollection, withNames(live(_treeRevision, read), first)); },
    elementsByAttribute: function (read) { return make(HTMLCollection, withNames(live(_domRevision, read), first)); },
    controls: function (read) {
      var state = live(_domRevision, read);
      return make(HTMLFormControlsCollection, withNames(state, firstOrList.bind(state)));
    },

    // HTML §2.6.4.3
    options: function (select, put) {
      var state = withNames(live(_treeRevision, function () { return _selectOptions(__handleOf(select)); }), first);
      state.select = select;
      state.put = put;
      return make(HTMLOptionsCollection, state);
    },

    // Web IDL §3.3.12 "[SameObject]"
    ownedBy: function (owner, name, create) {
      if (!owned.has(owner)) owned.set(owner, new Map());
      var lists = owned.get(owner);
      if (!lists.has(name)) lists.set(name, create());
      return lists.get(name);
    },
  };
})();

// MARK: - Classes

(function () {
  function expose(name, parent) {
    var constructor = { [name]: class extends (parent || Object) { constructor() { throw new TypeError("Illegal constructor"); } } }[name];
    if (!parent) {
      Object.setPrototypeOf(constructor, Function.prototype);
      Object.setPrototypeOf(constructor.prototype, Object.prototype);
    }
    Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: name });
    __exposeClass(constructor);
    return constructor;
  }

  var lists = [expose("NodeList"), expose("HTMLCollection")];
  expose("RadioNodeList", NodeList);
  expose("HTMLFormControlsCollection", HTMLCollection);
  expose("HTMLOptionsCollection", HTMLCollection);

  __defineOn(lists, "length", { get: function () { return __nodeLists.stateOf(this).length(); } });
  __defineOn(lists, "item", {
    writable: true,
    value: function item(index) {
      var state = __nodeLists.stateOf(this);
      __needArguments(arguments, 1);
      return state.at(index >>> 0);
    },
  });
  __defineOn([HTMLCollection], "namedItem", {
    writable: true,
    value: function namedItem(name) {
      var state = __nodeLists.stateOf(this);
      __needArguments(arguments, 1);
      return state.named(String(name));
    },
  });

  // Web IDL §3.7.9
  ["entries", "keys", "values", "forEach"].forEach(function (name) {
    __defineOn([NodeList], name, { writable: true, value: Array.prototype[name] });
  });
  __defineOn(lists, Symbol.iterator, { writable: true, enumerable: false, value: Array.prototype.values });

  // HTML §2.6.4.2
  __defineOn([RadioNodeList], "value", {
    get: function () {
      var checked = radios(this).find(function (radio) { return radio.checked; });
      return checked ? valueOf(checked) : "";
    },
    set: function (value) {
      value = String(value);
      var radio = radios(this).find(function (radio) { return radio.getAttribute("value") === value || value === "on" && !radio.hasAttribute("value"); });
      if (radio) radio.checked = true;
    },
  });

  function radios(list) {
    return __nodeLists.stateOf(list).nodes().filter(function (element) { return element instanceof HTMLInputElement && element.type === "radio"; });
  }

  function valueOf(radio) {
    return radio.hasAttribute("value") ? radio.getAttribute("value") : "on";
  }
})();

// MARK: - Nodes for Saka's own scripts

function __childNodesOf(node) {
  return _childNodes(__handleOf(node)).map(__nodes.get);
}

function __selectIn(tree, selectors) {
  selectors = String(selectors);
  return (tree === __document ? _querySelectorAll(selectors) : _querySelectorAllInside(__handleOf(tree), selectors)).map(__nodes.get);
}
