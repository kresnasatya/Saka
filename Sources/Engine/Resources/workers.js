// MARK: - Worker

// HTML §10.2.6.3
__exposeClass(class Worker extends EventTarget {
  constructor(address, options) {
    super();
    __needArguments(arguments, 1);
    options = options === undefined || options === null ? {} : options;
    var name = options.name === undefined ? "" : String(options.name);
    var type = options.type === undefined ? "classic" : String(options.type);
    if (type !== "classic" && type !== "module") throw new TypeError("'" + type + "' is not a type of worker");
    var url = _parseURL(String(address), _baseURL()).href;
    if (url === undefined) throw __domException("SyntaxError", "The address is not valid.");
    if (type === "module") throw __domException("NotSupportedError", "Saka cannot run a module as a worker yet.");
    __workers.add(this, _startWorker(url, name));
  }

  postMessage(message, options) {
    var id = __workers.check(this);
    __needArguments(arguments, 1);
    _postToWorker(id, __structured.serializeForWorker(message, options));
  }

  terminate() {
    var id = __workers.check(this);
    _terminateWorker(id);
    __workers.ended(id);
  }
});

__defineHandlers(Worker.prototype, ["message", "messageerror", "error"]);

// MARK: - Running workers

var __workers = (function () {
  var ids = new WeakMap();
  var running = new Map();

  function fire(id, event) {
    if (running.has(id)) __fire(running.get(id), event);
  }

  return {
    add: function (worker, id) {
      ids.set(worker, id);
      running.set(id, worker);
    },
    check: function (worker) {
      if (!ids.has(worker)) throw new TypeError("Not a Worker");
      return ids.get(worker);
    },
    message: function (id, data) {
      if (running.has(id)) __fireMessage(running.get(id), { data: data, ports: [] }, {});
    },
    error: function (id, error) { fire(id, __errorEvent(error)); },
    failed: function (id) {
      fire(id, new Event("error"));
      running.delete(id);
    },
    ended: function (id) { running.delete(id); },
  };
})();
