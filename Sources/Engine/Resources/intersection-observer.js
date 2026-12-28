// MARK: - Intersection observations

var __intersectionObservers = (function () {
  var states = new WeakMap();
  var entries = new WeakMap();
  var observing = new Set();
  var pixels = { px: 1, cm: 96 / 2.54, mm: 96 / 25.4, q: 96 / 101.6, in: 96, pt: 96 / 72, pc: 16 };
  var isQueued = false;

  function find(map, object, name) {
    var state = map.get(object);
    if (!state) throw new TypeError("Not an " + name);
    return state;
  }

  // Intersection Observer §2.2 "parse a margin"
  function margin(text) {
    var parts = String(text).trim().split(/\s+/).filter(Boolean).map(function (part) {
      var found = /^([-+]?(?:\d+\.?\d*|\.\d+))(%|[a-z]+)$/i.exec(part), unit = found && found[2].toLowerCase();
      if (!found || unit !== "%" && !Object.prototype.hasOwnProperty.call(pixels, unit)) throw __domException("SyntaxError", "'" + part + "' is not a margin in pixels or percent.");
      return unit === "%" ? { value: Number(found[1]), isPercent: true } : { value: found[1] * pixels[unit], isPercent: false };
    });
    if (parts.length > 4) throw __domException("SyntaxError", "A margin has at most four parts.");
    if (parts.length === 0) parts = [{ value: 0, isPercent: false }];
    return [parts[0], parts[1] || parts[0], parts[2] || parts[0], parts[3] || parts[1] || parts[0]];
  }

  function marginText(parts) {
    return parts.map(function (part) { return part.value + (part.isPercent ? "%" : "px"); }).join(" ");
  }

  function marginValues(parts) {
    return parts.map(function (part) { return part.value; }).concat(parts.map(function (part) { return part.isPercent ? 1 : 0; }));
  }

  function thresholds(value) {
    var list = value === undefined ? [0] : Object(value) === value && typeof value[Symbol.iterator] === "function" ? Array.from(value, Number) : [Number(value)];
    list.forEach(function (item) {
      if (!isFinite(item)) throw new TypeError("A threshold is not a number");
      if (item < 0 || item > 1) throw new RangeError("A threshold must be between 0 and 1");
    });
    return Object.freeze(list.length ? list.sort(function (a, b) { return a - b; }) : [0]);
  }

  function checkedRoot(root) {
    if (root === undefined || root === null) return null;
    if (root !== __document) __neededElement(root);
    return root;
  }

  // Intersection Observer §3.2.7. A root in another page does not hold the target.
  function intersect(state, target) {
    var owner = __adoption.ownerOf(target), root = -1;
    if (!owner) return null;
    if (state.root === __document) root = owner === __scope ? -2 : null;
    else if (state.root) root = __adoption.ownerOf(state.root) === owner ? owner.__handleOf(state.root) : null;
    return root === null ? null : owner._intersection(owner.__handleOf(target), root, marginValues(state.rootMargin), marginValues(state.scrollMargin));
  }

  function rect(values, start) {
    return new DOMRectReadOnly(values[start], values[start + 1], values[start + 2], values[start + 3]);
  }

  // Intersection Observer §3.2.10
  function check(state, registration, target, time) {
    if (time - registration.time < state.delay) return void setTimeout(_watchLayout, state.delay);
    registration.time = time;
    var values = intersect(state, target) || [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1];
    var area = values[2] * values[3], isIntersecting = values[12] === 1;
    var ratio = area > 0 ? Math.min(1, values[6] * values[7] / area) : isIntersecting ? 1 : 0;
    var index = state.thresholds.findIndex(function (threshold) { return threshold > ratio; });
    if (index === -1) index = state.thresholds.length;
    if (index === registration.index && isIntersecting === registration.isIntersecting) return;
    registration.index = index;
    registration.isIntersecting = isIntersecting;
    state.queue.push(make({
      time: time, rootBounds: values[13] === 1 ? rect(values, 8) : null, boundingClientRect: rect(values, 0), intersectionRect: rect(values, 4), isIntersecting: isIntersecting,
      isVisible: false, intersectionRatio: ratio, target: target,
    }));
    if (isQueued) return;
    isQueued = true;
    __queueTask(notify);
  }

  // Intersection Observer §3.2.5
  function notify() {
    isQueued = false;
    observing.forEach(function (state) {
      if (state.queue.length) __callObserver("IntersectionObserver", state, state.queue.splice(0));
    });
  }

  function make(values) {
    return open(Object.create(IntersectionObserverEntry.prototype), values);
  }

  function open(entry, values) {
    entries.set(entry, values);
    return entry;
  }

  function drop(state, registrations) {
    state.registrations = registrations;
    if (registrations.length === 0 && state.queue.length === 0) observing.delete(state);
  }

  return {
    openEntry: open,
    stateOf: function (observer) { return find(states, observer, "IntersectionObserver"); },
    entryOf: function (entry) { return find(entries, entry, "IntersectionObserverEntry"); },
    marginText: marginText,

    // Intersection Observer §3.2.1
    open: function (observer, callback, options) {
      options = __streams.dictionary(options);
      var tracks = !!options.trackVisibility, delay = Number(options.delay) | 0;
      states.set(observer, {
        object: observer, callback: callback, root: checkedRoot(options.root), rootMargin: margin(options.rootMargin === undefined ? "" : options.rootMargin),
        scrollMargin: margin(options.scrollMargin === undefined ? "" : options.scrollMargin), thresholds: thresholds(options.threshold), delay: tracks ? Math.max(delay, 100) : delay,
        trackVisibility: tracks, registrations: [], queue: [],
      });
    },

    observe: function (state, target) {
      __neededElement(target);
      if (state.registrations.some(function (item) { return item.target.deref() === target; })) return;
      state.registrations.push({ target: new WeakRef(target), index: -1, isIntersecting: false, time: -Infinity });
      observing.add(state);
      _watchLayout();
    },

    unobserve: function (state, target) {
      __neededElement(target);
      drop(state, state.registrations.filter(function (item) { return item.target.deref() !== target; }));
    },

    disconnect: function (state) { drop(state, []); },
    take: function (state) { return state.queue.splice(0); },

    update: function () {
      var time = performance.now();
      observing.forEach(function (state) {
        drop(state, state.registrations.filter(function (item) { return item.target.deref() !== undefined; }));
        state.registrations.forEach(function (item) { check(state, item, item.target.deref(), time); });
      });
    },
  };
})();

// MARK: - IntersectionObserver

// Intersection Observer §2.2
__exposeClass(class IntersectionObserver {
  constructor(callback, options) {
    __needArguments(arguments, 1);
    if (typeof callback !== "function") throw new TypeError("The callback is not a function");
    __intersectionObservers.open(this, callback, options);
  }

  get root() { return __intersectionObservers.stateOf(this).root; }
  get rootMargin() { return __intersectionObservers.marginText(__intersectionObservers.stateOf(this).rootMargin); }
  get scrollMargin() { return __intersectionObservers.marginText(__intersectionObservers.stateOf(this).scrollMargin); }
  get thresholds() { return __intersectionObservers.stateOf(this).thresholds; }
  get delay() { return __intersectionObservers.stateOf(this).delay; }
  get trackVisibility() { return __intersectionObservers.stateOf(this).trackVisibility; }
  get [Symbol.toStringTag]() { return "IntersectionObserver"; }

  observe(target) {
    var state = __intersectionObservers.stateOf(this);
    __needArguments(arguments, 1);
    __intersectionObservers.observe(state, target);
  }

  unobserve(target) {
    var state = __intersectionObservers.stateOf(this);
    __needArguments(arguments, 1);
    __intersectionObservers.unobserve(state, target);
  }

  disconnect() { __intersectionObservers.disconnect(__intersectionObservers.stateOf(this)); }
  takeRecords() { return __intersectionObservers.take(__intersectionObservers.stateOf(this)); }
});

// MARK: - IntersectionObserverEntry

// Intersection Observer §2.3
__exposeClass(class IntersectionObserverEntry {
  constructor(init) {
    __needArguments(arguments, 1);
    if (Object(init) !== init) throw new TypeError("The values are not an object");
    ["time", "rootBounds", "boundingClientRect", "intersectionRect", "isIntersecting", "isVisible", "intersectionRatio", "target"].forEach(function (name) {
      if (init[name] === undefined) throw new TypeError("'" + name + "' is missing");
    });
    __neededElement(init.target);
    __intersectionObservers.openEntry(this, {
      time: Number(init.time), rootBounds: init.rootBounds === null ? null : DOMRectReadOnly.fromRect(init.rootBounds), boundingClientRect: DOMRectReadOnly.fromRect(init.boundingClientRect),
      intersectionRect: DOMRectReadOnly.fromRect(init.intersectionRect), isIntersecting: !!init.isIntersecting, isVisible: !!init.isVisible, intersectionRatio: Number(init.intersectionRatio), target: init.target,
    });
  }

  get [Symbol.toStringTag]() { return "IntersectionObserverEntry"; }
});

["time", "rootBounds", "boundingClientRect", "intersectionRect", "isIntersecting", "isVisible", "intersectionRatio", "target"].forEach(function (name) {
  Object.defineProperty(IntersectionObserverEntry.prototype, name, { configurable: true, enumerable: true, get: function () { return __intersectionObservers.entryOf(this)[name]; } });
});
