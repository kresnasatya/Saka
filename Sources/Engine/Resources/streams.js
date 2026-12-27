// MARK: - Stream machinery

var __streams = (function () {
  var NativePromise = Promise;
  var apply = Reflect.apply;
  var states = new WeakMap();

  function nothing() {}

  function stateOf(object, kind) {
    var state = states.get(object);
    if (!state || state.kind !== kind) throw new TypeError("Not a " + kind);
    return state;
  }

  // ECMAScript §27.7.5.3 "Await": the result is one of the engine's own promises, also when a page
  // has replaced Promise.
  async function then(promise, onValue, onError) {
    try {
      var value = await promise;
    } catch (error) {
      if (!onError) throw error;
      return onError(error);
    }
    return onValue ? onValue(value) : value;
  }

  function resolved(value) {
    return apply(NativePromise.resolve, NativePromise, [value]);
  }

  function rejected(error) {
    return new NativePromise(function (resolve, reject) { reject(error); });
  }

  function handled(promise) {
    then(promise, undefined, nothing);
    return promise;
  }

  function deferred() {
    var parts = { isPending: true };
    function settle(finish) {
      return function (value) {
        parts.isPending = false;
        finish(value);
      };
    }
    parts.promise = new NativePromise(function (resolve, reject) {
      parts.resolve = settle(resolve);
      parts.reject = settle(reject);
    });
    return parts;
  }

  function settled(promise) {
    return { isPending: false, promise: promise, resolve: nothing, reject: nothing };
  }

  function all(promises) {
    return new NativePromise(function (resolve, reject) {
      var left = promises.length;
      if (left === 0) resolve();
      promises.forEach(function (promise) { then(promise, function () { if (--left === 0) resolve(); }, reject); });
    });
  }

  function attempt(work) {
    try {
      return resolved(work());
    } catch (error) {
      return rejected(error);
    }
  }

  // MARK: - Streams

  // Streams §4.9.2 "ReadableStreamClose"
  function closeStream(stream) {
    stream.state = "closed";
    if (!stream.reader) return;
    stream.reader.closed.resolve();
    stream.reader.requests.splice(0).forEach(function (request) { request.close(); });
  }

  // Streams §4.9.2 "ReadableStreamError"
  function failStream(stream, error) {
    stream.state = "errored";
    stream.error = error;
    if (!stream.reader) return;
    stream.reader.closed.reject(error);
    handled(stream.reader.closed.promise);
    stream.reader.requests.splice(0).forEach(function (request) { request.error(error); });
  }

  // Streams §4.9.2 "ReadableStreamCancel"
  function cancelStream(stream, reason) {
    stream.isDisturbed = true;
    if (stream.state === "closed") return resolved(undefined);
    if (stream.state === "errored") return rejected(stream.error);
    closeStream(stream);
    return then(stream.controller.cancelSteps(reason), nothing);
  }

  function hasWaitingReads(stream) {
    return stream.reader !== null && stream.reader.requests.length > 0;
  }

  // MARK: - Controllers

  // Streams §4.9.4 "SetUpReadableStreamDefaultController"
  function setUpController(stream, source, strategy) {
    var queue = [];
    var total = 0;
    var isStarted = false;
    var isPulling = false;
    var pullsAgain = false;
    var isClosing = false;

    function clear() {
      queue = [];
      total = 0;
    }

    function dropSource() {
      source = strategy = null;
    }

    function canClose() {
      return !isClosing && stream.state === "readable";
    }

    function desiredSize() {
      if (stream.state === "errored") return null;
      return stream.state === "closed" ? 0 : strategy.highWaterMark - total;
    }

    function shouldPull() {
      return canClose() && isStarted && (hasWaitingReads(stream) || desiredSize() > 0);
    }

    // Streams §4.9.4 "ReadableStreamDefaultControllerCallPullIfNeeded"
    function pullIfNeeded() {
      if (!shouldPull()) return;
      if (isPulling) {
        pullsAgain = true;
        return;
      }
      isPulling = true;
      then(source.pull(), function () {
        isPulling = false;
        if (!pullsAgain) return;
        pullsAgain = false;
        pullIfNeeded();
      }, fail);
    }

    function fail(error) {
      if (stream.state !== "readable") return;
      clear();
      dropSource();
      failStream(stream, error);
    }

    // Streams §8.1 "EnqueueValueWithSize"
    function store(chunk) {
      try {
        var size = Number(strategy.size(chunk));
        if (!(size >= 0 && size < Infinity)) throw new RangeError("The size of a chunk must be a finite number that is not negative");
      } catch (error) {
        fail(error);
        throw error;
      }
      queue.push({ chunk: chunk, size: size });
      total += size;
    }

    var controller = {
      kind: "ReadableStreamDefaultController",
      canClose: canClose,
      desiredSize: desiredSize,
      fail: fail,

      // Streams §4.9.4 "ReadableStreamDefaultControllerClose"
      close: function () {
        if (!canClose()) return;
        isClosing = true;
        if (queue.length > 0) return;
        dropSource();
        closeStream(stream);
      },

      // Streams §4.9.4 "ReadableStreamDefaultControllerEnqueue"
      enqueue: function (chunk) {
        if (!canClose()) return;
        if (hasWaitingReads(stream)) stream.reader.requests.shift().chunk(chunk);
        else store(chunk);
        pullIfNeeded();
      },

      // Streams §4.6.4 "[[CancelSteps]]"
      cancelSteps: function (reason) {
        clear();
        var result = source.cancel(reason);
        dropSource();
        return result;
      },

      // Streams §4.6.4 "[[PullSteps]]"
      read: function (request) {
        if (queue.length === 0) {
          stream.reader.requests.push(request);
          pullIfNeeded();
          return;
        }
        var first = queue.shift();
        total = Math.max(0, total - first.size);
        if (isClosing && queue.length === 0) {
          dropSource();
          closeStream(stream);
        } else {
          pullIfNeeded();
        }
        request.chunk(first.chunk);
      },
    };
    stream.controller = controller;
    controller.object = Object.create(ReadableStreamDefaultController.prototype);
    states.set(controller.object, controller);

    then(resolved(source.start(controller)), function () {
      isStarted = true;
      pullIfNeeded();
    }, fail);
  }

  function initialize(object, source, strategy) {
    var stream = { kind: "ReadableStream", state: "readable", error: undefined, reader: null, controller: null, isDisturbed: false };
    states.set(object, stream);
    setUpController(stream, source, strategy);
    return object;
  }

  // Streams §4.9.1 "CreateReadableStream"
  function create(source, highWaterMark) {
    return initialize(Object.create(ReadableStream.prototype), source, { highWaterMark: highWaterMark, size: function () { return 1; } });
  }

  // MARK: - Readers

  // Streams §4.9.3 "SetUpReadableStreamDefaultReader"
  function acquireReader(stream) {
    if (stream.reader) throw new TypeError("The stream already has a reader");
    var reader = { kind: "ReadableStreamDefaultReader", stream: stream, requests: [], closed: null };
    if (stream.state === "readable") reader.closed = deferred();
    else reader.closed = settled(stream.state === "closed" ? resolved(undefined) : handled(rejected(stream.error)));
    stream.reader = reader;
    return reader;
  }

  // Streams §4.9.3 "ReadableStreamDefaultReaderRelease"
  function releaseReader(reader) {
    var stream = reader.stream;
    if (!stream) return;
    var error = new TypeError("The reader was released");
    if (stream.state === "readable") reader.closed.reject(error);
    else reader.closed = settled(rejected(error));
    handled(reader.closed.promise);
    stream.reader = null;
    reader.stream = null;
    reader.requests.splice(0).forEach(function (request) { request.error(error); });
  }

  // Streams §4.9.3 "ReadableStreamDefaultReaderRead"
  function read(reader, request) {
    var stream = reader.stream;
    stream.isDisturbed = true;
    if (stream.state === "closed") request.close();
    else if (stream.state === "errored") request.error(stream.error);
    else stream.controller.read(request);
  }

  // MARK: - Two branches

  // Streams §4.9.1 "ReadableStreamDefaultTee"
  function tee(stream) {
    var reader = acquireReader(stream);
    var branches = [];
    var canceled = [false, false];
    var reasons = [undefined, undefined];
    var allCanceled = deferred();
    var isReading = false;
    var readsAgain = false;

    function eachOpen(work) {
      branches.forEach(function (branch, index) { if (!canceled[index]) work(branch); });
    }

    function finish() {
      if (!canceled[0] || !canceled[1]) allCanceled.resolve();
    }

    function pull() {
      if (isReading) {
        readsAgain = true;
        return resolved(undefined);
      }
      isReading = true;
      read(reader, {
        chunk: function (chunk) {
          then(resolved(undefined), function () {
            readsAgain = false;
            eachOpen(function (branch) { branch.controller.enqueue(chunk); });
            isReading = false;
            if (readsAgain) pull();
          });
        },
        close: function () {
          isReading = false;
          eachOpen(function (branch) { branch.controller.close(); });
          finish();
        },
        error: function () { isReading = false; },
      });
      return resolved(undefined);
    }

    var objects = [0, 1].map(function (index) {
      return create({
        start: nothing,
        pull: pull,
        cancel: function (reason) {
          canceled[index] = true;
          reasons[index] = reason;
          if (canceled[1 - index]) allCanceled.resolve(cancelStream(stream, reasons.slice()));
          return allCanceled.promise;
        },
      }, 1);
    });
    objects.forEach(function (object) { branches.push(states.get(object)); });
    then(reader.closed.promise, undefined, function (error) {
      branches.forEach(function (branch) { branch.controller.fail(error); });
      finish();
    });
    return objects;
  }

  // MARK: - Loops

  // Streams §4.2.5 and Web IDL §3.7.10: each step waits for the one before it.
  function iterate(stream, preventsCancel) {
    var iterator = Object.create(iteratorPrototype);
    states.set(iterator, {
      kind: "ReadableStream iterator", reader: acquireReader(stream), stream: stream, preventsCancel: preventsCancel, isFinished: false, ongoing: null,
    });
    return iterator;
  }

  function endLoop(state) {
    state.isFinished = true;
    releaseReader(state.reader);
  }

  function nextStep(state) {
    if (state.isFinished) return resolved({ value: undefined, done: true });
    var result = new NativePromise(function (resolve, reject) {
      read(state.reader, {
        chunk: function (chunk) { resolve({ value: chunk, done: false }); },
        close: function () {
          endLoop(state);
          resolve({ value: undefined, done: true });
        },
        error: function (error) {
          endLoop(state);
          reject(error);
        },
      });
    });
    return then(result, function (value) { return value; });
  }

  function returnStep(state, value) {
    if (state.isFinished) return resolved({ value: value, done: true });
    var canceled = state.preventsCancel ? resolved(undefined) : cancelStream(state.stream, value);
    endLoop(state);
    return then(canceled, function () { return { value: value, done: true }; });
  }

  function inOrder(iterator, step) {
    return promise(iterator, "ReadableStream iterator", function (state) {
      function run() { return step(state); }
      state.ongoing = state.ongoing ? then(state.ongoing, run, run) : run();
      return state.ongoing;
    });
  }

  var iteratorPrototype = {
    next() { return inOrder(this, nextStep); },
    return(value) { return inOrder(this, function (state) { return returnStep(state, value); }); },
  };
  Object.setPrototypeOf(iteratorPrototype, Object.getPrototypeOf(Object.getPrototypeOf(async function* () {}).prototype));

  function promise(object, kind, work) {
    try {
      return work(stateOf(object, kind));
    } catch (error) {
      return rejected(error);
    }
  }

  function dictionary(value) {
    if (value === undefined || value === null) return {};
    if (Object(value) !== value) throw new TypeError("The options are not an object");
    return value;
  }

  function callback(object, name) {
    var value = object[name];
    if (value !== undefined && typeof value !== "function") throw new TypeError("'" + name + "' is not a function");
    return value;
  }

  return {
    apply: apply,
    then: then,
    all: all,
    handled: handled,
    deferred: deferred,
    settled: settled,
    stateOf: stateOf,
    resolved: resolved,
    rejected: rejected,
    attempt: attempt,
    initialize: initialize,
    create: create,
    cancelStream: cancelStream,
    acquireReader: acquireReader,
    releaseReader: releaseReader,
    read: read,
    tee: tee,
    iterate: iterate,

    has: function (value) { return states.has(value); },

    keep: function (object, state) { states.set(object, state); },

    promise: promise,
    dictionary: dictionary,
    callback: callback,

    // Streams §7.4: the limit is checked only after the source or sink was read.
    strategy: function (value) {
      var options = dictionary(value);
      var highWaterMark = options.highWaterMark === undefined ? 1 : Number(options.highWaterMark);
      var size = callback(options, "size");
      return { highWaterMark: highWaterMark, size: size ? function (chunk) { return size(chunk); } : function () { return 1; } };
    },

    checkLimit: function (strategy) {
      if (!(strategy.highWaterMark >= 0)) throw new RangeError("The high water mark must be a number that is not negative");
    },
  };
})();

// MARK: - ReadableStream

// Streams §4.2
__exposeClass(class ReadableStream {
  constructor(source, strategy) {
    if (source === undefined) source = {};
    if (Object(source) !== source) throw new TypeError("The source is not an object");
    strategy = __streams.strategy(strategy);
    var cancel = __streams.callback(source, "cancel");
    var pull = __streams.callback(source, "pull");
    var start = __streams.callback(source, "start");
    if (source.type !== undefined) throw new TypeError("Saka does not know streams of the type '" + source.type + "'");
    __streams.checkLimit(strategy);

    var controller;
    __streams.initialize(this, {
      start: function (made) {
        controller = made.object;
        return start && __streams.apply(start, source, [controller]);
      },
      pull: function () { return __streams.attempt(function () { return pull && __streams.apply(pull, source, [controller]); }); },
      cancel: function (reason) { return __streams.attempt(function () { return cancel && __streams.apply(cancel, source, [reason]); }); },
    }, strategy);
  }

  get locked() { return __streams.stateOf(this, "ReadableStream").reader !== null; }
  get [Symbol.toStringTag]() { return "ReadableStream"; }

  cancel(reason) {
    return __streams.promise(this, "ReadableStream", function (stream) {
      if (stream.reader) throw new TypeError("The stream has a reader");
      return __streams.cancelStream(stream, reason);
    });
  }

  getReader(options) {
    __streams.stateOf(this, "ReadableStream");
    var mode = __streams.dictionary(options).mode;
    if (mode !== undefined) throw new TypeError("This stream has no reader of the mode '" + mode + "'");
    return new ReadableStreamDefaultReader(this);
  }

  tee() {
    return __streams.tee(__streams.stateOf(this, "ReadableStream"));
  }

  values(options) {
    var stream = __streams.stateOf(this, "ReadableStream");
    return __streams.iterate(stream, !!__streams.dictionary(options).preventCancel);
  }
});

Object.defineProperty(ReadableStream.prototype, Symbol.asyncIterator, { value: ReadableStream.prototype.values, writable: true, configurable: true });

// MARK: - ReadableStreamDefaultReader

// Streams §4.4
__exposeClass(class ReadableStreamDefaultReader {
  constructor(stream) {
    __streams.keep(this, __streams.acquireReader(__streams.stateOf(stream, "ReadableStream")));
  }

  get closed() {
    return __streams.promise(this, "ReadableStreamDefaultReader", function (reader) { return reader.closed.promise; });
  }

  get [Symbol.toStringTag]() { return "ReadableStreamDefaultReader"; }

  cancel(reason) {
    return __streams.promise(this, "ReadableStreamDefaultReader", function (reader) {
      if (!reader.stream) throw new TypeError("The reader was released");
      return __streams.cancelStream(reader.stream, reason);
    });
  }

  read() {
    return __streams.promise(this, "ReadableStreamDefaultReader", function (reader) {
      if (!reader.stream) throw new TypeError("The reader was released");
      return new Promise(function (resolve, reject) {
        __streams.read(reader, {
          chunk: function (chunk) { resolve({ value: chunk, done: false }); },
          close: function () { resolve({ value: undefined, done: true }); },
          error: reject,
        });
      });
    });
  }

  releaseLock() {
    __streams.releaseReader(__streams.stateOf(this, "ReadableStreamDefaultReader"));
  }
});

// MARK: - ReadableStreamDefaultController

// Streams §4.6
__exposeClass(class ReadableStreamDefaultController {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get desiredSize() { return __streams.stateOf(this, "ReadableStreamDefaultController").desiredSize(); }
  get [Symbol.toStringTag]() { return "ReadableStreamDefaultController"; }

  close() {
    var controller = __streams.stateOf(this, "ReadableStreamDefaultController");
    if (!controller.canClose()) throw new TypeError("The stream is closed or closing");
    controller.close();
  }

  enqueue(chunk) {
    var controller = __streams.stateOf(this, "ReadableStreamDefaultController");
    if (!controller.canClose()) throw new TypeError("The stream is closed or closing");
    controller.enqueue(chunk);
  }

  error(error) {
    __streams.stateOf(this, "ReadableStreamDefaultController").fail(error);
  }
});

// MARK: - Queuing strategies

// Streams §7.2 and §7.3
(function () {
  function define(name, size) {
    var strategy = class {
      constructor(options) {
        __needArguments(arguments, 1);
        var highWaterMark = __streams.dictionary(options).highWaterMark;
        if (highWaterMark === undefined) throw new TypeError("The high water mark is missing");
        __streams.keep(this, { kind: name, highWaterMark: Number(highWaterMark) });
      }

      get highWaterMark() { return __streams.stateOf(this, name).highWaterMark; }

      get size() {
        __streams.stateOf(this, name);
        return size;
      }

      get [Symbol.toStringTag]() { return name; }
    };
    Object.defineProperty(strategy, "name", { value: name, configurable: true });
    __exposeClass(strategy);
  }

  define("ByteLengthQueuingStrategy", function size(chunk) { return chunk.byteLength; });
  define("CountQueuingStrategy", function size() { return 1; });
})();
