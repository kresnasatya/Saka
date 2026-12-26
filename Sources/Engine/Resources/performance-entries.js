// MARK: - Performance timeline

var __timeline = (function () {
  var states = new WeakMap();
  var entries = [];

  // User Timing §2.2.1: the names of the PerformanceTiming attributes belong to the browser.
  var reserved = ["navigationStart", "unloadEventStart", "unloadEventEnd", "redirectStart", "redirectEnd", "fetchStart", "domainLookupStart",
    "domainLookupEnd", "connectStart", "connectEnd", "secureConnectionStart", "requestStart", "responseStart", "responseEnd", "domLoading",
    "domInteractive", "domContentLoadedEventStart", "domContentLoadedEventEnd", "domComplete", "loadEventStart", "loadEventEnd"];

  function stateOf(entry) {
    var state = states.get(entry);
    if (!state) throw new TypeError("Not a PerformanceEntry");
    return state;
  }

  function time(value) {
    var number = Number(value);
    if (!isFinite(number)) throw new TypeError("The time is not a finite number");
    if (number < 0) throw new TypeError("The time is negative");
    return number;
  }

  // Performance Timeline §5.5 "filter buffer by name and type"
  function filter(entries, name, type) {
    return entries.filter(function (entry) {
      var state = states.get(entry);
      return (name === null || state.name === name) && (type === null || state.entryType === type);
    }).sort(function (a, b) { return states.get(a).startTime - states.get(b).startTime; });
  }

  function list(name, type) {
    return filter(entries, name, type);
  }

  return {
    stateOf: stateOf,
    time: time,
    filter: filter,
    list: list,
    isReserved: function (name) { return typeof document !== "undefined" && reserved.indexOf(name) !== -1; },
    keep: function (entry, state) {
      states.set(entry, state);
      return entry;
    },
    store: function (entry) { entries.push(entry); },
    add: function (entry) {
      entries.push(entry);
      __performanceObservers.announce(entry);
      return entry;
    },
    clear: function (type, name) {
      entries = entries.filter(function (entry) {
        var state = states.get(entry);
        return state.entryType !== type || (name !== undefined && state.name !== name);
      });
    },

    // User Timing §3.1 "convert a mark to a timestamp"
    markTime: function (mark) {
      if (typeof mark === "number") return time(mark);
      var name = String(mark);
      var found = list(name, "mark");
      if (found.length) return states.get(found[found.length - 1]).startTime;
      if (this.isReserved(name)) return __navigationTime(name);
      throw __domException("SyntaxError", "There is no mark with the name '" + name + "'.");
    },
  };
})();

// MARK: - PerformanceEntry

function __defineEntryAttributes(object, names) {
  names.forEach(function (name) {
    Object.defineProperty(object, name, { configurable: true, enumerable: true, get: function () { return __timeline.stateOf(this)[name]; } });
  });
}

// Performance Timeline §3
__exposeClass(class PerformanceEntry {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get [Symbol.toStringTag]() { return "PerformanceEntry"; }

  toJSON() {
    __timeline.stateOf(this);
    var json = {};
    for (var name in this) {
      if (typeof this[name] !== "function") json[name] = this[name];
    }
    return json;
  }
});

__defineEntryAttributes(PerformanceEntry.prototype, ["name", "entryType", "startTime", "duration"]);

// MARK: - User timing

// User Timing §2.2
__exposeClass(class PerformanceMark extends PerformanceEntry {
  constructor(name, options) {
    __needArguments(arguments, 1);
    name = String(name);
    options = __streams.dictionary(options);
    if (__timeline.isReserved(name)) throw __domException("SyntaxError", "'" + name + "' is a name of the browser.");
    var startTime = options.startTime === undefined ? _performanceNow() : __timeline.time(options.startTime);
    return __timeline.keep(Object.create(new.target.prototype), {
      name: name, entryType: "mark", startTime: startTime, duration: 0, detail: __copyDetail(options.detail),
    });
  }

  get [Symbol.toStringTag]() { return "PerformanceMark"; }
});

// User Timing §2.3
__exposeClass(class PerformanceMeasure extends PerformanceEntry {
  get [Symbol.toStringTag]() { return "PerformanceMeasure"; }
});

__defineEntryAttributes(PerformanceMark.prototype, ["detail"]);
__defineEntryAttributes(PerformanceMeasure.prototype, ["detail"]);

function __copyDetail(detail) {
  return detail === undefined || detail === null ? null : __structured.deserialize(__structured.serialize(detail).data, []);
}

// MARK: - Performance

function __needPerformance(object) {
  if (object !== __performance) throw new TypeError("Not a Performance object");
}

// Performance Timeline §2.1
Performance.prototype.getEntries = function getEntries() {
  __needPerformance(this);
  return __timeline.list(null, null);
};

Performance.prototype.getEntriesByType = function getEntriesByType(type) {
  __needPerformance(this);
  __needArguments(arguments, 1);
  return __timeline.list(null, String(type));
};

Performance.prototype.getEntriesByName = function getEntriesByName(name, type) {
  __needPerformance(this);
  __needArguments(arguments, 1);
  return __timeline.list(String(name), type === undefined ? null : String(type));
};

// User Timing §2.1.1
Performance.prototype.mark = function mark(name, options) {
  __needPerformance(this);
  __needArguments(arguments, 1);
  return __timeline.add(new PerformanceMark(name, options));
};

// User Timing §2.1.3
Performance.prototype.measure = function measure(name, startOrOptions, endMark) {
  __needPerformance(this);
  __needArguments(arguments, 1);
  var isObject = Object(startOrOptions) === startOrOptions;
  var options = isObject ? startOrOptions : {};
  var start = isObject ? options.start : startOrOptions === null ? undefined : startOrOptions;
  var end = options.end;
  var duration = options.duration;
  var detail = options.detail;

  if (start !== undefined && !isObject) start = String(start);
  if (isObject && [start, end, duration, detail].some(function (value) { return value !== undefined; })) {
    if (endMark !== undefined) throw new TypeError("An end mark cannot be combined with options");
    if (start === undefined && end === undefined) throw new TypeError("The start or the end is missing");
    if (start !== undefined && end !== undefined && duration !== undefined) throw new TypeError("Only two of start, end and duration can be given");
  }

  var endTime;
  if (endMark !== undefined) endTime = __timeline.markTime(String(endMark));
  else if (end !== undefined) endTime = __timeline.markTime(end);
  else if (start !== undefined && duration !== undefined) endTime = __timeline.markTime(start) + __timeline.time(duration);
  else endTime = _performanceNow();

  var startTime = 0;
  if (start !== undefined) startTime = __timeline.markTime(start);
  else if (duration !== undefined && end !== undefined) startTime = endTime - __timeline.time(duration);

  return __timeline.add(__timeline.keep(Object.create(PerformanceMeasure.prototype), {
    name: String(name), entryType: "measure", startTime: startTime, duration: endTime - startTime, detail: __copyDetail(detail),
  }));
};

// User Timing §2.1.2 and §2.1.4
Performance.prototype.clearMarks = function clearMarks(name) {
  __needPerformance(this);
  __timeline.clear("mark", name === undefined ? undefined : String(name));
};

Performance.prototype.clearMeasures = function clearMeasures(name) {
  __needPerformance(this);
  __timeline.clear("measure", name === undefined ? undefined : String(name));
};
