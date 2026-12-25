// MARK: - MessagePort

// HTML §9.4.4: a port that was closed or handed over is detached. Saka gives it the number 0, which
// no real port has.
__exposeClass(class MessagePort extends EventTarget {
  constructor() {
    super();
    throw new TypeError("Illegal constructor");
  }

  postMessage(message, options) {
    var id = __ports.check(this);
    __needArguments(arguments, 1);
    var transfer = __transferList(options);
    if (transfer !== undefined && Array.from(transfer).indexOf(this) !== -1) {
      throw __domException("DataCloneError", "A port cannot be sent through itself.");
    }
    var sent = __structured.serialize(message, transfer);
    _portPost(id, sent.data, sent.ports);
  }

  start() {
    _portStart(__ports.check(this));
  }

  close() {
    __ports.check(this);
    _closePorts([__ports.detach(this)]);
  }
});

var __ports = (function () {
  var numbers = new WeakMap();
  var held = new Map();

  return {
    idOf: function (value) {
      return numbers.get(value);
    },
    check: function (port) {
      if (!numbers.has(port)) throw new TypeError("Not a MessagePort");
      return numbers.get(port);
    },
    receive: function (id) {
      var port = Object.create(MessagePort.prototype);
      numbers.set(port, id);
      held.set(id, port);
      return port;
    },
    detach: function (port) {
      var id = numbers.get(port);
      numbers.set(port, 0);
      held.delete(id);
      return id;
    },
    get: function (id) {
      return held.get(id);
    },
  };
})();

__defineHandlers(MessagePort.prototype, ["message", "messageerror"]);

// HTML §9.4.4: setting onmessage starts the port.
(function () {
  var handler = Object.getOwnPropertyDescriptor(MessagePort.prototype, "onmessage");
  var set = handler.set;
  handler.set = function (value) {
    set.call(this, value);
    this.start();
  };
  Object.defineProperty(MessagePort.prototype, "onmessage", handler);
})();

// MARK: - MessageChannel

// HTML §9.4.2
__exposeClass(class MessageChannel {
  constructor() {
    var ports = _makeChannel().map(__ports.receive);
    Object.defineProperty(this, "port1", { value: ports[0], enumerable: true });
    Object.defineProperty(this, "port2", { value: ports[1], enumerable: true });
  }
});

// MARK: - Messages

function __transferList(options) {
  if (options === undefined || options === null) return undefined;
  return typeof options[Symbol.iterator] === "function" ? Array.from(options) : options.transfer;
}

function __fireMessage(target, message, init) {
  var type = "message";
  var data = null;
  init.ports = message.ports.map(__ports.receive);
  try {
    data = __structured.deserialize(message.data, init.ports);
  } catch (unreadable) {
    type = "messageerror";
  }
  var event = new MessageEvent(type, init);
  event.data = data;
  __fire(target, event);
}

function __dispatchPortMessage(id, message) {
  var port = __ports.get(id);
  if (port) __fireMessage(port, message, {});
}
