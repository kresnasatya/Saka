// MARK: - Event

// DOM §2.9: an event made by one page can be dispatched in another page of the same origin, so both
// have to know its state.
var __eventStates = (function () {
  var own = _windowID();
  var parent = _parentWindow(own);
  var page = parent === own ? undefined : _windowScope(parent);
  return page ? page.__eventStates : new WeakMap();
})();

function __eventState(event) {
  var state = __eventStates.get(event);
  if (!state) throw new TypeError("Not an Event");
  return state;
}

// DOM §2.2
__exposeClass(class Event {
  constructor(type, init) {
    __needArguments(arguments, 1);
    init = init || {};
    __eventStates.set(this, {
      type: String(type), bubbles: !!init.bubbles, cancelable: !!init.cancelable, composed: !!init.composed,
      target: null, currentTarget: null, eventPhase: 0, path: [], timeStamp: _performanceNow(),
      isTrusted: false, isDispatching: false, isPassive: false, isStopped: false, isStoppedNow: false, isCanceled: false, isInitialized: true,
    });
  }

  initEvent(type, bubbles = false, cancelable = false) {
    __needArguments(arguments, 1);
    __initializeEvent(this, type, bubbles, cancelable);
  }

  get defaultPrevented() {
    return __eventState(this).isCanceled;
  }

  preventDefault() {
    var state = __eventState(this);
    if (state.cancelable && !state.isPassive) state.isCanceled = true;
  }

  stopPropagation() {
    __eventState(this).isStopped = true;
  }

  stopImmediatePropagation() {
    var state = __eventState(this);
    state.isStopped = state.isStoppedNow = true;
  }

  composedPath() {
    var state = __eventState(this);
    return __visiblePath(state.path, state.currentTarget);
  }
});

["type", "target", "currentTarget", "eventPhase", "bubbles", "cancelable", "composed", "isTrusted", "timeStamp"].forEach(function (name) {
  Object.defineProperty(Event.prototype, name, {
    configurable: true,
    enumerable: true,
    get: function () { return __eventState(this)[name]; },
  });
});

// DOM §2.2
Object.defineProperty(Event.prototype, "srcElement", { configurable: true, enumerable: true, get: function () { return __eventState(this).target; } });

// DOM §2.2
["NONE", "CAPTURING_PHASE", "AT_TARGET", "BUBBLING_PHASE"].forEach(function (name, value) {
  Object.defineProperty(Event, name, { value: value, enumerable: true });
  Object.defineProperty(Event.prototype, name, { value: value, enumerable: true });
});

// DOM §2.2 "initialize": an event on its way stays as it is, and the answer is false.
function __initializeEvent(event, type, bubbles, cancelable) {
  var state = __eventState(event);
  type = `${type}`;
  if (state.isDispatching) return false;
  state.type = type;
  state.bubbles = !!bubbles;
  state.cancelable = !!cancelable;
  state.isInitialized = true;
  state.isStopped = state.isStoppedNow = state.isCanceled = state.isTrusted = false;
  state.target = null;
  return true;
}

// DOM §2.4
__exposeClass(class CustomEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    this.detail = init && init.detail !== undefined ? init.detail : null;
  }

  initCustomEvent(type, bubbles = false, cancelable = false, detail = null) {
    __needArguments(arguments, 1);
    if (__initializeEvent(this, type, bubbles, cancelable)) this.detail = detail;
  }
});

// HTML §9.1
__exposeClass(class MessageEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    this.data = init.data === undefined ? null : init.data;
    this.origin = init.origin === undefined ? "" : String(init.origin);
    this.lastEventId = init.lastEventId === undefined ? "" : String(init.lastEventId);
    this.source = init.source || null;
    this.ports = Object.freeze(Array.from(init.ports || []));
  }
});

// XMLHttpRequest §5
__exposeClass(class ProgressEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    this.lengthComputable = !!init.lengthComputable;
    this.loaded = Number(init.loaded || 0);
    this.total = Number(init.total || 0);
  }
});

// HTML §8.1.4.6
__exposeClass(class ErrorEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    this.message = init.message === undefined ? "" : String(init.message);
    this.filename = init.filename === undefined ? "" : String(init.filename);
    this.lineno = init.lineno >>> 0;
    this.colno = init.colno >>> 0;
    this.error = init.error;
  }
});

function __errorEvent(error) {
  var place = /^(?:[^@\n]*@)?((?!\[native code\])[^\n]*?):(\d+)(?::(\d+))?$/m.exec(error.stack || "") || [];
  return new ErrorEvent("error", { cancelable: true, message: error.message, filename: place[1], lineno: place[2], colno: place[3], error: null });
}

// MARK: - EventTarget

var __eventTargets = new WeakMap();

__exposeClass(class EventTarget {});

function __targetState(target) {
  return __eventTargets.get(target);
}

function __ensureTargetState(target) {
  var state = __eventTargets.get(target);
  if (!state) {
    state = { listeners: { __proto__: null }, handlers: { __proto__: null } };
    __eventTargets.set(target, state);
  }
  return state;
}

// DOM §2.7 "flatten"
function __isCapture(options) {
  return options !== null && typeof options === "object" ? !!options.capture : !!options;
}

function __checkCallback(callback) {
  if (callback === null || callback === undefined) return false;
  if (typeof callback !== "function" && typeof callback !== "object") throw new TypeError("The listener must be a function or an object");
  return true;
}

function __addListener(target, listener) {
  var listeners = __ensureTargetState(target).listeners;
  (listeners[listener.type] || (listeners[listener.type] = [])).push(listener);
  if (typeof __mediaLists !== "undefined") __mediaLists.listenersChanged(target);
}

function __removeListener(target, listener) {
  var listeners = __ensureTargetState(target).listeners;
  listener.isRemoved = true;
  listeners[listener.type] = listeners[listener.type].filter(function (item) { return item !== listener; });
  if (typeof __mediaLists !== "undefined") __mediaLists.listenersChanged(target);
}

function __findListener(target, type, callback, capture) {
  var state = __targetState(target);
  return state && (state.listeners[type] || []).find(function (item) {
    return !item.isHandler && item.callback === callback && item.capture === capture;
  });
}

// DOM §2.7: the same callback is added only once for each of the two directions.
EventTarget.prototype.addEventListener = function addEventListener(type, callback, options) {
  __needArguments(arguments, 2);
  type = String(type);
  var capture = __isCapture(options);
  var signal = options && options.signal !== undefined ? __aborts.state(options.signal) : null;
  if (signal && signal.isAborted) return;
  if (!__checkCallback(callback) || __findListener(this, type, callback, capture)) return;
  var target = this;
  var listener = {
    type: type, callback: callback, capture: capture, isOnce: !!(options && options.once), isPassive: !!(options && options.passive),
    isHandler: false, isRemoved: false,
  };
  __addListener(target, listener);
  if (signal) signal.steps.add(function () { __removeListener(target, listener); });
};

EventTarget.prototype.removeEventListener = function removeEventListener(type, callback, options) {
  __needArguments(arguments, 2);
  if (!__checkCallback(callback)) return;
  var listener = __findListener(this, String(type), callback, __isCapture(options));
  if (listener) __removeListener(this, listener);
};

EventTarget.prototype.dispatchEvent = function dispatchEvent(event) {
  var state = __eventState(event);
  if (state.isDispatching) throw __domException("InvalidStateError", "The event is already being dispatched.");
  if (!state.isInitialized) throw __domException("InvalidStateError", "The event has no type yet.");
  state.isTrusted = false;
  return __dispatch(this, event);
};

// MARK: - Dispatch

// HTML §8.1.8.1 "the event handler processing algorithm": false prevents the default. An error of the
// global object is handled by returning true.
function __callHandler(callback, target, event) {
  if (target !== __globalThis || !(event instanceof ErrorEvent)) return callback.call(target, event);
  return callback.call(target, event.message, event.filename, event.lineno, event.colno, event.error) === true ? false : undefined;
}

function __runHandler(target, event, run) {
  try {
    if (run() === false) event.preventDefault();
  } catch (error) {
    _reportException(event.type + " event", __consoleText(error), __stackText(error));
  }
}

function __runListener(target, event, listener) {
  var callback = listener.callback;
  if (listener.isOnce) __removeListener(target, listener);
  if (listener.isHandler) return __runHandler(target, event, function () { return __callHandler(callback, target, event); });
  __eventState(event).isPassive = listener.isPassive;
  try {
    if (typeof callback === "function") callback.call(target, event);
    else callback.handleEvent(event);
  } catch (error) {
    _reportException(event.type + " event", __consoleText(error), __stackText(error));
  }
  __eventState(event).isPassive = false;
}

// DOM §2.9 "invoke" and "inner invoke": a listener added meanwhile waits for the next event, and
// one that throws is reported without stopping the others.
function __invoke(target, event, capture) {
  var state = __eventState(event);
  var targetState = __targetState(target);
  if (state.isStopped) return;
  state.currentTarget = target;
  var listeners = (targetState && targetState.listeners[state.type] || []).slice();
  for (var i = 0; i < listeners.length; i++) {
    if (listeners[i].isRemoved || listeners[i].capture !== capture) continue;
    __runListener(target, event, listeners[i]);
    if (state.isStoppedNow) return;
  }
  if (!capture) __runHandler(target, event, function () { return __runHandlerAttribute(target, event); });
}

// DOM §2.9 "dispatch"
function __dispatch(target, event, shownTarget) {
  var state = __eventState(event);
  var path = __eventPath(target, state);
  var targets = __targetsAlong(path);
  state.isDispatching = true;
  state.path = path;
  for (var i = path.length - 1; i >= 0; i--) {
    state.target = shownTarget || targets[i];
    state.eventPhase = targets[i] === path[i] ? Event.AT_TARGET : Event.CAPTURING_PHASE;
    __invoke(path[i], event, true);
  }
  for (var j = 0; j < path.length; j++) {
    var isTarget = targets[j] === path[j];
    if (!isTarget && !state.bubbles) continue;
    state.target = shownTarget || targets[j];
    state.eventPhase = isTarget ? Event.AT_TARGET : Event.BUBBLING_PHASE;
    __invoke(path[j], event, false);
  }
  state.target = __isShadowRoot(path[path.length - 1]) ? null : shownTarget || targets[path.length - 1];
  state.eventPhase = Event.NONE;
  state.currentTarget = null;
  state.path = [];
  state.isDispatching = state.isStopped = state.isStoppedNow = false;
  return !state.isCanceled;
}

// DOM §2.10 "fire an event": what the browser itself sends is trusted.
function __fire(target, event, shownTarget) {
  __eventState(event).isTrusted = true;
  return __dispatch(target, event, shownTarget);
}

// MARK: - Handlers

function __setHandler(target, type, value) {
  var handlers = __ensureTargetState(target).handlers;
  var callback = typeof value === "function" ? value : null;
  var current = handlers[type];
  if (current && callback) {
    current.callback = callback;
    return;
  }
  if (current) __removeListener(target, current);
  handlers[type] = callback && {
    type: type, callback: callback, capture: false, isOnce: false, isPassive: false, isHandler: true, isRemoved: false,
  };
  if (callback) __addListener(target, handlers[type]);
}

function __defineHandlers(object, types) {
  types.forEach(function (type) {
    Object.defineProperty(object, "on" + type, {
      configurable: true,
      enumerable: true,
      get: function () {
        var state = __targetState(this === undefined ? __globalThis : this);
        var handler = state && state.handlers[type];
        return handler ? handler.callback : null;
      },
      set: function (value) {
        __setHandler(this === undefined ? __globalThis : this, type, value);
      },
    });
  });
}
