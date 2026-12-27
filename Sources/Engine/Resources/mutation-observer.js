// MARK: - Observer states

var __mutationObservers = (function () {
  var states = new WeakMap();
  var records = new WeakMap();
  var pending = new Set();
  var isQueued = false;
  var count = 0;

  function find(map, object, name) {
    var state = map.get(object);
    if (!state) throw new TypeError("Not a " + name);
    return state;
  }

  // DOM §4.3 "queue a mutation observer microtask"
  function schedule(state) {
    pending.add(state);
    if (isQueued) return;
    isQueued = true;
    __streams.then(__streams.resolved(), notify);
  }

  function dropTransients(state, source) {
    state.transients = state.transients.filter(function (item) {
      if (source && item.source !== source) return true;
      __mutations.drop(item);
      return false;
    });
  }

  function take(state) {
    return state.records.splice(0);
  }

  // DOM §4.3 "notify mutation observers"
  function notify() {
    isQueued = false;
    var list = Array.from(pending).sort(function (a, b) { return a.index - b.index; });
    pending.clear();
    list.forEach(function (state) {
      var found = take(state);
      dropTransients(state);
      if (found.length === 0) return;
      try {
        state.callback.call(state.object, found, state.object);
      } catch (error) {
        _reportException("MutationObserver", __consoleText(error), __stackText(error));
      }
    });
  }

  function makeRecord(values) {
    var record = Object.create(MutationRecord.prototype);
    values.addedNodes = __nodeLists.fixed(values.addedNodes);
    values.removedNodes = __nodeLists.fixed(values.removedNodes);
    records.set(record, values);
    return record;
  }

  // DOM §4.3.1 "observe", steps 1 to 6
  function optionsOf(given) {
    given = __streams.dictionary(given);
    var options = {};
    ["attributeOldValue", "attributes", "characterData", "characterDataOldValue", "childList", "subtree"].forEach(function (name) {
      if (given[name] !== undefined) options[name] = !!given[name];
    });
    if (given.attributeFilter !== undefined) {
      if (Object(given.attributeFilter) !== given.attributeFilter) throw new TypeError("The filter is not a list");
      options.attributeFilter = Array.from(given.attributeFilter, String);
    }
    if (options.attributes === undefined) options.attributes = options.attributeOldValue !== undefined || options.attributeFilter !== undefined;
    if (options.characterData === undefined) options.characterData = options.characterDataOldValue !== undefined;
    options.attributesOldValue = options.attributeOldValue;
    if (!options.childList && !options.attributes && !options.characterData) throw new TypeError("Nothing to observe is named");
    if (!options.attributes && (options.attributeOldValue || options.attributeFilter)) throw new TypeError("Attributes are not observed");
    if (!options.characterData && options.characterDataOldValue) throw new TypeError("Text is not observed");
    return options;
  }

  // The page a node belongs to records its changes.
  function pageOf(node) {
    if (node instanceof Node) return __globalThis;
    var owner = __adoption.ownerOf(node);
    if (owner) return owner;
    var other = Object(node) === node && node.nodeType === 9 ? node.defaultView : null;
    if (!other || other.__document !== node || !other.__mutations) throw new TypeError("The target is not a Node");
    return other;
  }

  return {
    stateOf: function (observer) { return find(states, observer, "MutationObserver"); },
    recordOf: function (record) { return find(records, record, "MutationRecord"); },
    take: take,

    open: function (observer, callback) {
      var state = { object: observer, callback: callback, index: count++, registrations: [], transients: [], records: [] };
      state.enqueue = function (values) {
        state.records.push(makeRecord(values));
        schedule(state);
      };
      state.follow = function (transient) {
        state.transients.push(transient);
        schedule(state);
      };
      states.set(observer, state);
    },

    observe: function (state, target, given) {
      var options = optionsOf(given), page = pageOf(target);
      var known = page.__mutations.listOf(target).find(function (item) { return item.observer === state && !item.source; });
      if (known) {
        dropTransients(state, known);
        known.options = options;
        return;
      }
      var registration = { observer: state, options: options, source: null };
      page.__mutations.add(target, registration);
      state.registrations.push(registration);
    },

    disconnect: function (state) {
      state.registrations.splice(0).forEach(__mutations.drop);
      dropTransients(state);
      take(state);
    },
  };
})();

// MARK: - MutationObserver

// DOM §4.3.1
__exposeClass(class MutationObserver {
  constructor(callback) {
    __needArguments(arguments, 1);
    if (typeof callback !== "function") throw new TypeError("The callback is not a function");
    __mutationObservers.open(this, callback);
  }

  observe(target, options) {
    var state = __mutationObservers.stateOf(this);
    __needArguments(arguments, 1);
    __mutationObservers.observe(state, target, options);
  }

  disconnect() { __mutationObservers.disconnect(__mutationObservers.stateOf(this)); }
  takeRecords() { return __mutationObservers.take(__mutationObservers.stateOf(this)); }
  get [Symbol.toStringTag]() { return "MutationObserver"; }
});

// MARK: - MutationRecord

// DOM §4.3.3
__exposeClass(class MutationRecord {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get [Symbol.toStringTag]() { return "MutationRecord"; }
});

["type", "target", "addedNodes", "removedNodes", "previousSibling", "nextSibling", "attributeName", "attributeNamespace", "oldValue"].forEach(function (name) {
  Object.defineProperty(MutationRecord.prototype, name, { configurable: true, enumerable: true, get: function () { return __mutationObservers.recordOf(this)[name]; } });
});
