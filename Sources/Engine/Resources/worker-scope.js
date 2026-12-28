// MARK: - Worker events

function __isPageObject(value) {
  return value instanceof Headers || value instanceof Request || value instanceof Response;
}

function __entriesOfForm() {
  throw new TypeError("Not a form");
}

function __eventPath(target) {
  return [target];
}

function __targetsAlong(path) {
  return path;
}

function __isShadowRoot() {
  return false;
}

function __visiblePath(path) {
  return path.slice();
}

function __runHandlerAttribute() {}

// MARK: - WorkerGlobalScope

// HTML §10.2.1.1
__exposeClass(class WorkerGlobalScope extends EventTarget {
  constructor() {
    super();
    throw new TypeError("Illegal constructor");
  }

  static [Symbol.hasInstance](value) {
    return value === __globalThis;
  }
});

// HTML §10.2.1.2
__exposeClass(class DedicatedWorkerGlobalScope extends WorkerGlobalScope {});

["addEventListener", "removeEventListener", "dispatchEvent"].forEach(function (name) {
  __globalThis[name] = EventTarget.prototype[name];
});
__defineHandlers(__globalThis, ["error", "message", "messageerror"]);

__expose("self", __globalThis);
__expose("name", _workerName());
__expose("origin", _workerOrigin());
__exposeFunctions(postMessage, close);

function postMessage(message, options) {
  __needArguments(arguments, 1);
  _postToPage(__structured.serializeForWorker(message, options));
}

function close() {
  _closeWorker();
}

function __dispatchWorkerMessage(message) {
  __fireMessage(__globalThis, message, {});
}

delete __globalThis.MessageChannel;
delete __globalThis.MessagePort;

// MARK: - WorkerLocation

// HTML §10.3.3
__exposeClass(class WorkerLocation {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  toString() { return this.href; }
});

var __location = (function () {
  var parts = _parseURL(_baseURL(), "");
  var location = Object.create(WorkerLocation.prototype);
  ["href", "origin", "protocol", "host", "hostname", "port", "pathname", "search", "hash"].forEach(function (name) {
    Object.defineProperty(location, name, { value: parts[name] || "", enumerable: true });
  });
  Object.defineProperty(__globalThis, "location", { enumerable: true, configurable: true, get: function () { return location; } });
  return location;
})();

// MARK: - WorkerNavigator

// HTML §10.3.2
__exposeClass(class WorkerNavigator {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get [Symbol.toStringTag]() { return "WorkerNavigator"; }
});

__openNavigator(WorkerNavigator, __sharedFactNames);

// MARK: - Errors

var __isReportingError = false;

// HTML §8.1.4.6: an error while another one is reported is not sent to the scripts again.
function __handleError(error) {
  if (__isReportingError) return false;
  __isReportingError = true;
  var event = __errorEvent(error);
  __fire(__globalThis, event);
  __isReportingError = false;
  return event.defaultPrevented;
}
