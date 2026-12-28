// MARK: - Resize observations

var __resizeObservers = (function () {
  var states = new WeakMap();
  var entries = new WeakMap();
  var sizes = new WeakMap();
  var observing = new Set();
  var boxes = ["content-box", "border-box", "device-pixel-content-box"];

  function find(map, object, name) {
    var state = map.get(object);
    if (!state) throw new TypeError("Not a " + name);
    return state;
  }

  // Resize Observer 1 §3.4.8 "calculate box size"
  function measure(target) {
    var owner = __adoption.ownerOf(target);
    var values = owner ? owner._observedSizes(owner.__handleOf(target)) : [0, 0, 0, 0, 0, 0, 0];
    var ratio = devicePixelRatio;
    return {
      "border-box": [values[0], values[1]], "content-box": [values[2], values[3]], "device-pixel-content-box": [Math.round(values[2] * ratio), Math.round(values[3] * ratio)],
      top: values[4], left: values[5], depth: values[6],
    };
  }

  function drop(state, observations) {
    state.observations = observations;
    if (observations.length === 0) observing.delete(state);
  }

  // Resize Observer 1 §3.4.1
  function gather(depth) {
    var found = { active: [], hasSkipped: false };
    observing.forEach(function (state) {
      drop(state, state.observations.filter(function (observation) { return observation.target.deref() !== undefined; }));
      var active = [];
      state.observations.forEach(function (observation) {
        var target = observation.target.deref(), measured = measure(target), size = measured[observation.box];
        if (size[0] === observation.last[0] && size[1] === observation.last[1]) return;
        if (measured.depth > depth) active.push({ observation: observation, target: target, measured: measured });
        else found.hasSkipped = true;
      });
      if (active.length) found.active.push({ state: state, targets: active });
    });
    return found;
  }

  function makeSizes(size) {
    var made = Object.create(ResizeObserverSize.prototype);
    sizes.set(made, size);
    return Object.freeze([made]);
  }

  // Resize Observer 1 §3.4.4
  function makeEntry(target, measured) {
    var entry = Object.create(ResizeObserverEntry.prototype), content = measured["content-box"];
    entries.set(entry, {
      target: target, contentRect: new DOMRectReadOnly(measured.left, measured.top, content[0], content[1]), borderBoxSize: makeSizes(measured["border-box"]),
      contentBoxSize: makeSizes(content), devicePixelContentBoxSize: makeSizes(measured["device-pixel-content-box"]),
    });
    return entry;
  }

  // Resize Observer 1 §3.4.5
  function broadcast(active) {
    var shallowest = Infinity;
    active.forEach(function (item) {
      var list = item.targets.map(function (target) {
        target.observation.last = target.measured[target.observation.box];
        shallowest = Math.min(shallowest, target.measured.depth);
        return makeEntry(target.target, target.measured);
      });
      __callObserver("ResizeObserver", item.state, list);
    });
    return shallowest;
  }

  return {
    stateOf: function (observer) { return find(states, observer, "ResizeObserver"); },
    entryOf: function (entry) { return find(entries, entry, "ResizeObserverEntry"); },
    sizeOf: function (size) { return find(sizes, size, "ResizeObserverSize"); },
    open: function (observer, callback) { states.set(observer, { object: observer, callback: callback, observations: [] }); },

    observe: function (state, target, options) {
      var box = __streams.dictionary(options).box;
      box = box === undefined ? "content-box" : String(box);
      __neededElement(target);
      if (boxes.indexOf(box) === -1) throw new TypeError("'" + box + "' is not a box");
      this.unobserve(state, target);
      state.observations.push({ target: new WeakRef(target), box: box, last: [-1, -1] });
      observing.add(state);
      _watchLayout();
    },

    unobserve: function (state, target) {
      __neededElement(target);
      drop(state, state.observations.filter(function (observation) { return observation.target.deref() !== target; }));
    },

    disconnect: function (state) { drop(state, []); },

    // HTML §8.1.7.3 "update the rendering", the steps for resize observers
    update: function () {
      var found = gather(0);
      while (found.active.length) found = gather(broadcast(found.active));
      if (!found.hasSkipped) return;
      __fire(window, new ErrorEvent("error", { cancelable: true, message: "ResizeObserver loop completed with undelivered notifications." }));
      _watchLayout();
    },
  };
})();

function __neededElement(value) {
  var owner = __adoption.neededOwner(value);
  if (owner._nodeType(owner.__handleOf(value)) !== 1) throw new TypeError("Not an element");
}

function __callObserver(name, state, list) {
  try {
    state.callback.call(state.object, list, state.object);
  } catch (error) {
    _reportException(name, __consoleText(error), __stackText(error));
  }
}

// MARK: - ResizeObserver

// Resize Observer 1 §2.1
__exposeClass(class ResizeObserver {
  constructor(callback) {
    __needArguments(arguments, 1);
    if (typeof callback !== "function") throw new TypeError("The callback is not a function");
    __resizeObservers.open(this, callback);
  }

  get [Symbol.toStringTag]() { return "ResizeObserver"; }

  observe(target, options) {
    var state = __resizeObservers.stateOf(this);
    __needArguments(arguments, 1);
    __resizeObservers.observe(state, target, options);
  }

  unobserve(target) {
    var state = __resizeObservers.stateOf(this);
    __needArguments(arguments, 1);
    __resizeObservers.unobserve(state, target);
  }

  disconnect() { __resizeObservers.disconnect(__resizeObservers.stateOf(this)); }
});

// MARK: - Entries

// Resize Observer 1 §2.3
__exposeClass(class ResizeObserverEntry {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get [Symbol.toStringTag]() { return "ResizeObserverEntry"; }
});

["target", "contentRect", "borderBoxSize", "contentBoxSize", "devicePixelContentBoxSize"].forEach(function (name) {
  Object.defineProperty(ResizeObserverEntry.prototype, name, { configurable: true, enumerable: true, get: function () { return __resizeObservers.entryOf(this)[name]; } });
});

// Resize Observer 1 §2.3
__exposeClass(class ResizeObserverSize {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get inlineSize() { return __resizeObservers.sizeOf(this)[0]; }
  get blockSize() { return __resizeObservers.sizeOf(this)[1]; }
  get [Symbol.toStringTag]() { return "ResizeObserverSize"; }
});
