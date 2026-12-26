// MARK: - Performance observers

var __performanceObservers = (function () {
  var states = new WeakMap();
  var lists = new WeakMap();
  var registered = [];
  var types = Object.freeze(["mark", "measure"]);
  var dropped = { __proto__: null };
  var isTaskQueued = false;

  function stateOf(observer) {
    var state = states.get(observer);
    if (!state) throw new TypeError("Not a PerformanceObserver");
    return state;
  }

  function readOptions(value) {
    var options = __streams.dictionary(value);
    var buffered = options.buffered, entryTypes = options.entryTypes, type = options.type;
    if (entryTypes !== undefined) {
      if (Object(entryTypes) !== entryTypes || typeof entryTypes[Symbol.iterator] !== "function") throw new TypeError("The entry types are not a list");
      entryTypes = Array.from(entryTypes, String);
    }
    if (entryTypes === undefined && type === undefined) throw new TypeError("The entry types or the type is missing");
    if (entryTypes !== undefined && (type !== undefined || buffered !== undefined)) throw new TypeError("Entry types cannot be combined with other options");
    return { entryTypes: entryTypes, type: type === undefined ? undefined : String(type), isBuffered: !!buffered };
  }

  function takeRecords(state) {
    var records = state.records;
    state.records = [];
    return records;
  }

  // Performance Timeline §5.3 "queue the PerformanceObserver task"
  function queueTask() {
    if (isTaskQueued) return;
    isTaskQueued = true;
    __queueTask(function () {
      isTaskQueued = false;
      registered.slice().forEach(deliver);
    });
  }

  function deliver(observer) {
    var state = states.get(observer);
    if (!state.records.length) return;
    var list = Object.create(PerformanceObserverEntryList.prototype);
    lists.set(list, takeRecords(state));
    var options = {};
    if (state.needsDropped) {
      options.droppedEntriesCount = state.types.reduce(function (sum, type) { return sum + (dropped[type] || 0); }, 0);
      state.needsDropped = false;
    }
    try {
      state.callback.call(observer, list, observer, options);
    } catch (error) {
      _reportException("performance observer", __consoleText(error), __stackText(error));
    }
  }

  return {
    create: function (observer, callback) {
      if (typeof callback !== "function") throw new TypeError("The callback is not a function");
      states.set(observer, { callback: callback, kind: null, types: [], records: [], needsDropped: false });
    },

    // Performance Timeline §4.2
    observe: function (observer, value) {
      var state = stateOf(observer);
      var options = readOptions(value);
      var kind = options.entryTypes ? "multiple" : "single";
      if (state.kind && state.kind !== kind) throw __domException("InvalidModificationError", "An observer uses either 'entryTypes' or 'type'.");
      state.kind = kind;
      state.needsDropped = true;
      var wanted = (options.entryTypes || [options.type]).filter(function (type) { return types.indexOf(type) !== -1; });
      if (!wanted.length) return;
      state.types = kind === "multiple" ? Array.from(new Set(wanted)) : Array.from(new Set(state.types.concat(wanted)));
      if (registered.indexOf(observer) === -1) registered.push(observer);
      if (!options.isBuffered) return;
      state.records = state.records.concat(__timeline.list(null, options.type));
      queueTask();
    },

    // Performance Timeline §4.4
    disconnect: function (observer) {
      var state = stateOf(observer);
      registered = registered.filter(function (item) { return item !== observer; });
      state.records = [];
      state.types = [];
    },

    takeRecords: function (observer) { return takeRecords(stateOf(observer)); },

    // Performance Timeline §5.1 "queue a PerformanceEntry"
    announce: function (entry) {
      var type = __timeline.stateOf(entry).entryType;
      registered.forEach(function (observer) {
        var state = states.get(observer);
        if (state.types.indexOf(type) === -1) return;
        state.records.push(entry);
        queueTask();
      });
    },

    noteDropped: function (type, count) { dropped[type] = (dropped[type] || 0) + count; },

    entriesOf: function (list) {
      var entries = lists.get(list);
      if (!entries) throw new TypeError("Not a PerformanceObserverEntryList");
      return entries;
    },

    // Performance Timeline §4.5: the types are in alphabetical order.
    support: function (more) { types = Object.freeze(types.concat(more).sort()); },
    supportedTypes: function () { return types; },
  };
})();

// MARK: - PerformanceObserver

// Performance Timeline §4
__exposeClass(class PerformanceObserver {
  constructor(callback) {
    __needArguments(arguments, 1);
    __performanceObservers.create(this, callback);
  }

  static get supportedEntryTypes() { return __performanceObservers.supportedTypes(); }

  observe(options) { __performanceObservers.observe(this, options); }
  disconnect() { __performanceObservers.disconnect(this); }
  takeRecords() { return __performanceObservers.takeRecords(this); }

  get [Symbol.toStringTag]() { return "PerformanceObserver"; }
});

// MARK: - PerformanceObserverEntryList

// Performance Timeline §4.2.2
__exposeClass(class PerformanceObserverEntryList {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  getEntries() {
    return __timeline.filter(__performanceObservers.entriesOf(this), null, null);
  }

  getEntriesByType(type) {
    var entries = __performanceObservers.entriesOf(this);
    __needArguments(arguments, 1);
    return __timeline.filter(entries, null, String(type));
  }

  getEntriesByName(name, type) {
    var entries = __performanceObservers.entriesOf(this);
    __needArguments(arguments, 1);
    return __timeline.filter(entries, String(name), type === undefined ? null : String(type));
  }

  get [Symbol.toStringTag]() { return "PerformanceObserverEntryList"; }
});
