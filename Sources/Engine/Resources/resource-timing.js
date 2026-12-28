// MARK: - PerformanceResourceTiming

// Resource Timing §3.4
__exposeClass(class PerformanceResourceTiming extends PerformanceEntry {
  get [Symbol.toStringTag]() { return "PerformanceResourceTiming"; }
});

var __timeNames = ["workerStart", "redirectStart", "redirectEnd", "fetchStart", "domainLookupStart", "domainLookupEnd", "connectStart", "connectEnd",
  "secureConnectionStart", "requestStart", "responseStart", "responseEnd"];

__defineEntryAttributes(PerformanceResourceTiming.prototype, ["initiatorType", "deliveryType", "nextHopProtocol", "transferSize", "encodedBodySize",
  "decodedBodySize", "responseStatus", "contentType"].concat(__timeNames));

function __pageTime(time) {
  return time ? Math.max(0, Math.floor((time - _timeOrigin()) * 10 + 0.01) / 10) : 0;
}

function __resourceState(record) {
  var state = {
    name: record.name, entryType: "resource", initiatorType: record.initiatorType, deliveryType: record.deliveryType || "",
    nextHopProtocol: record.nextHopProtocol || "", contentType: record.contentType || "", startTime: __pageTime(record.startTime),
  };
  __timeNames.forEach(function (name) { state[name] = __pageTime(record[name]); });
  ["transferSize", "encodedBodySize", "decodedBodySize", "responseStatus"].forEach(function (name) { state[name] = record[name] || 0; });
  state.duration = state.responseEnd - state.startTime;
  return state;
}

// MARK: - Buffer

// Resource Timing §3.5
var __resourceBuffer = (function () {
  var limit = 250;
  var size = 0;
  var waiting = [];
  var isEventPending = false;

  function fill() {
    while (waiting.length && size < limit) {
      __timeline.store(waiting.shift());
      size++;
    }
  }

  function announceFull() {
    while (waiting.length) {
      var before = waiting.length;
      if (size >= limit) __fire(__performance, new Event("resourcetimingbufferfull"));
      fill();
      if (waiting.length < before) continue;
      __performanceObservers.noteDropped("resource", waiting.length);
      waiting = [];
    }
    isEventPending = false;
  }

  return {
    add: function (record) {
      var entry = __timeline.keep(Object.create(PerformanceResourceTiming.prototype), __resourceState(record));
      waiting.push(entry);
      if (!isEventPending) fill();
      if (waiting.length && !isEventPending) {
        isEventPending = true;
        __queueTask(announceFull);
      }
      __performanceObservers.announce(entry);
    },
    clear: function () {
      __timeline.clear("resource");
      size = 0;
    },
    setLimit: function (value) { limit = value; },
  };
})();

__defineHandlers(Performance.prototype, ["resourcetimingbufferfull"]);

Performance.prototype.clearResourceTimings = function clearResourceTimings() {
  __needPerformance(this);
  __resourceBuffer.clear();
};

Performance.prototype.setResourceTimingBufferSize = function setResourceTimingBufferSize(size) {
  __needPerformance(this);
  __needArguments(arguments, 1);
  __resourceBuffer.setLimit(size >>> 0);
};

// MARK: - PerformanceNavigationTiming

// Navigation Timing §3.3
__exposeClass(class PerformanceNavigationTiming extends PerformanceResourceTiming {
  get [Symbol.toStringTag]() { return "PerformanceNavigationTiming"; }
});

__defineEntryAttributes(PerformanceNavigationTiming.prototype, ["unloadEventStart", "unloadEventEnd", "domInteractive", "domContentLoadedEventStart",
  "domContentLoadedEventEnd", "domComplete", "loadEventStart", "loadEventEnd", "type", "redirectCount"]);

Object.defineProperty(PerformanceNavigationTiming.prototype, "duration", {
  configurable: true, enumerable: true, get: function () { return __timeline.stateOf(this).loadEventEnd; },
});

__performanceObservers.support(["navigation", "resource"]);

var __navigationRecord = _navigationRecord();
var __navigationEntry = null;
var __navigationState = (function () {
  var times = {
    unloadEventStart: 0, unloadEventEnd: 0, domLoading: _performanceNow(), domInteractive: 0, domContentLoadedEventStart: 0, domContentLoadedEventEnd: 0,
    domComplete: 0, loadEventStart: 0, loadEventEnd: 0,
  };
  if (!__navigationRecord) return times;
  var state = Object.assign(__resourceState(__navigationRecord), times, {
    entryType: "navigation", type: __navigationRecord.type, redirectCount: __navigationRecord.redirectCount || 0,
  });
  __navigationEntry = __timeline.keep(Object.create(PerformanceNavigationTiming.prototype), state);
  __timeline.store(__navigationEntry);
  return state;
})();

// Navigation Timing §5 "queue the navigation timing entry"
function __announceNavigation() {
  if (__navigationEntry) __performanceObservers.announce(__navigationEntry);
}

// User Timing §3.2 "convert a name to a timestamp"
function __navigationTime(name) {
  if (name === "navigationStart") return 0;
  if (__navigationState[name]) return __navigationState[name];
  throw __domException("InvalidAccessError", "The time of '" + name + "' is not known.");
}
