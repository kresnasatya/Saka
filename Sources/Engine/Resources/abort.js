// MARK: - Abort states

var __aborts = (function () {
  var signals = new WeakMap();
  var controllers = new WeakMap();

  function check(map, object, name) {
    if (!map.has(object)) throw new TypeError("Not an " + name);
    return map.get(object);
  }

  function make() {
    var signal = Object.create(AbortSignal.prototype);
    signals.set(signal, { isAborted: false, reason: undefined, steps: new Set(), sources: null, dependents: new Set() });
    return signal;
  }

  function mark(state, reason) {
    state.isAborted = true;
    state.reason = reason === undefined ? __domException("AbortError", "The operation was aborted.") : reason;
  }

  function run(signal) {
    var state = signals.get(signal);
    var steps = Array.from(state.steps);
    state.steps.clear();
    steps.forEach(function (step) { step(); });
    __fire(signal, new Event("abort"));
  }

  // DOM §3.2 "signal abort"
  function abort(signal, reason) {
    var state = signals.get(signal);
    if (state.isAborted) return;
    mark(state, reason);
    var dependents = Array.from(state.dependents).filter(function (dependent) { return !signals.get(dependent).isAborted; });
    dependents.forEach(function (dependent) { mark(signals.get(dependent), state.reason); });
    state.dependents.clear();
    run(signal);
    dependents.forEach(run);
  }

  // DOM §3.2 "create a dependent abort signal"
  function any(list) {
    list.forEach(function (signal) { check(signals, signal, "AbortSignal"); });
    var made = make();
    var state = signals.get(made);
    var aborted = list.find(function (signal) { return signals.get(signal).isAborted; });
    if (aborted) {
      mark(state, signals.get(aborted).reason);
      return made;
    }
    state.sources = new Set();
    list.forEach(function (signal) {
      (signals.get(signal).sources || [signal]).forEach(function (source) {
        state.sources.add(source);
        signals.get(source).dependents.add(made);
      });
    });
    return made;
  }

  return {
    make: make,
    abort: abort,
    any: any,
    state: function (signal) { return check(signals, signal, "AbortSignal"); },
    has: function (value) { return controllers.has(value); },
    add: function (controller) { controllers.set(controller, make()); },
    signalOf: function (controller) { return check(controllers, controller, "AbortController"); },
  };
})();

// MARK: - AbortSignal

// DOM §3.2
__exposeClass(class AbortSignal extends EventTarget {
  constructor() {
    super();
    throw new TypeError("Illegal constructor");
  }

  static abort(reason) {
    var signal = __aborts.make();
    __aborts.abort(signal, reason);
    return signal;
  }

  static any(signals) {
    __needArguments(arguments, 1);
    return __aborts.any(Array.from(signals));
  }

  static timeout(milliseconds) {
    __needArguments(arguments, 1);
    var time = Math.trunc(Number(milliseconds));
    if (!(time >= 0 && time <= Number.MAX_SAFE_INTEGER)) throw new TypeError("The time is not a number of milliseconds");
    var signal = __aborts.make();
    setTimeout(function () { __aborts.abort(signal, __domException("TimeoutError", "The operation timed out.")); }, Math.min(time, 0x7fffffff));
    return signal;
  }

  get aborted() { return __aborts.state(this).isAborted; }
  get reason() { return __aborts.state(this).reason; }

  throwIfAborted() {
    var state = __aborts.state(this);
    if (state.isAborted) throw state.reason;
  }
});

__defineHandlers(AbortSignal.prototype, ["abort"]);

// MARK: - AbortController

// DOM §3.1
__exposeClass(class AbortController {
  constructor() {
    __aborts.add(this);
  }

  get signal() { return __aborts.signalOf(this); }
  get [Symbol.toStringTag]() { return "AbortController"; }

  abort(reason) {
    __aborts.abort(__aborts.signalOf(this), reason);
  }
});
