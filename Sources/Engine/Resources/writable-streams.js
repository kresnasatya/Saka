// MARK: - Writable stream machinery

var __writables = (function () {
  var resolved = __streams.resolved;
  var rejected = __streams.rejected;
  var handled = __streams.handled;
  var deferred = __streams.deferred;
  var settled = __streams.settled;
  var then = __streams.then;
  var closeMark = {};

  function nothing() {}

  // MARK: - Streams

  // Streams §5.5.2 "WritableStreamCloseQueuedOrInFlight"
  function isClosing(stream) {
    return stream.closeRequest !== null || stream.inFlightClose !== null;
  }

  function hasInFlight(stream) {
    return stream.inFlightWrite !== null || stream.inFlightClose !== null;
  }

  // Streams §5.5.1 "WritableStreamAbort"
  function abort(stream, reason) {
    if (stream.state === "closed" || stream.state === "errored") return resolved(undefined);
    __aborts.abort(stream.controller.signal, reason);
    if (stream.state === "closed" || stream.state === "errored") return resolved(undefined);
    if (stream.pendingAbort) return stream.pendingAbort.request.promise;
    var wasErroring = stream.state === "erroring";
    var request = deferred();
    stream.pendingAbort = { request: request, reason: wasErroring ? undefined : reason, wasErroring: wasErroring };
    if (!wasErroring) startErroring(stream, reason);
    return request.promise;
  }

  // Streams §5.5.1 "WritableStreamClose"
  function close(stream) {
    if (stream.state === "closed" || stream.state === "errored") return rejected(new TypeError("The stream cannot be closed"));
    var request = deferred();
    stream.closeRequest = request;
    if (stream.writer && stream.isFull && stream.state === "writable") stream.writer.ready.resolve();
    stream.controller.queue.push({ chunk: closeMark, size: 0 });
    advance(stream.controller);
    return request.promise;
  }

  // Streams §5.5.2 "WritableStreamStartErroring"
  function startErroring(stream, reason) {
    stream.state = "erroring";
    stream.error = reason;
    if (stream.writer) rejectReady(stream.writer, reason);
    if (!hasInFlight(stream) && stream.controller.isStarted) finishErroring(stream);
  }

  function dealWithRejection(stream, error) {
    if (stream.state === "writable") startErroring(stream, error);
    else finishErroring(stream);
  }

  // Streams §5.5.2 "WritableStreamFinishErroring"
  function finishErroring(stream) {
    stream.state = "errored";
    clearQueue(stream.controller);
    stream.writeRequests.splice(0).forEach(function (request) { request.reject(stream.error); });
    var pending = stream.pendingAbort;
    stream.pendingAbort = null;
    if (pending && !pending.wasErroring) {
      var aborted = stream.controller.sink.abort(pending.reason);
      dropSink(stream.controller);
      then(aborted, function () {
        pending.request.resolve();
        rejectClosing(stream);
      }, function (error) {
        pending.request.reject(error);
        rejectClosing(stream);
      });
      return;
    }
    if (pending) pending.request.reject(stream.error);
    rejectClosing(stream);
  }

  // Streams §5.5.2 "WritableStreamRejectCloseAndClosedPromiseIfNeeded"
  function rejectClosing(stream) {
    if (stream.closeRequest) stream.closeRequest.reject(stream.error);
    stream.closeRequest = null;
    if (!stream.writer) return;
    stream.writer.closed.reject(stream.error);
    handled(stream.writer.closed.promise);
  }

  // Streams §5.5.2 "WritableStreamUpdateBackpressure"
  function updateFull(stream, isFull) {
    if (stream.writer && isFull !== stream.isFull) {
      if (isFull) stream.writer.ready = deferred();
      else stream.writer.ready.resolve();
    }
    stream.isFull = isFull;
  }

  // MARK: - Finished writes

  // Streams §5.5.2 "WritableStreamFinishInFlightWriteWithError"
  function writeFailed(stream, error) {
    stream.inFlightWrite.reject(error);
    stream.inFlightWrite = null;
    dealWithRejection(stream, error);
  }

  // Streams §5.5.2 "WritableStreamFinishInFlightClose"
  function closeFinished(stream) {
    stream.inFlightClose.resolve();
    stream.inFlightClose = null;
    if (stream.state === "erroring") {
      stream.error = undefined;
      if (stream.pendingAbort) stream.pendingAbort.request.resolve();
      stream.pendingAbort = null;
    }
    stream.state = "closed";
    if (stream.writer) stream.writer.closed.resolve();
  }

  // Streams §5.5.2 "WritableStreamFinishInFlightCloseWithError"
  function closeFailed(stream, error) {
    stream.inFlightClose.reject(error);
    stream.inFlightClose = null;
    if (stream.pendingAbort) stream.pendingAbort.request.reject(error);
    stream.pendingAbort = null;
    dealWithRejection(stream, error);
  }

  // MARK: - Controllers

  function clearQueue(controller) {
    controller.queue = [];
    controller.total = 0;
  }

  function dropSink(controller) {
    controller.sink = controller.strategy = null;
  }

  function takeFirst(controller) {
    controller.total = Math.max(0, controller.total - controller.queue.shift().size);
  }

  function room(controller) {
    return controller.highWaterMark - controller.total;
  }

  function fail(controller, error) {
    dropSink(controller);
    startErroring(controller.stream, error);
  }

  function failIfWritable(controller, error) {
    if (controller.stream.state === "writable") fail(controller, error);
  }

  // Streams §5.5.4 "WritableStreamDefaultControllerAdvanceQueueIfNeeded"
  function advance(controller) {
    var stream = controller.stream;
    if (!controller.isStarted || stream.inFlightWrite) return;
    if (stream.state === "erroring") return finishErroring(stream);
    if (controller.queue.length === 0) return;
    var chunk = controller.queue[0].chunk;
    if (chunk === closeMark) processClose(controller);
    else processWrite(controller, chunk);
  }

  function processClose(controller) {
    var stream = controller.stream;
    stream.inFlightClose = stream.closeRequest;
    stream.closeRequest = null;
    takeFirst(controller);
    var closed = controller.sink.close();
    dropSink(controller);
    then(closed, function () { closeFinished(stream); }, function (error) { closeFailed(stream, error); });
  }

  // Streams §5.5.4 "WritableStreamDefaultControllerProcessWrite"
  function processWrite(controller, chunk) {
    var stream = controller.stream;
    stream.inFlightWrite = stream.writeRequests.shift();
    then(controller.sink.write(chunk), function () {
      stream.inFlightWrite.resolve();
      stream.inFlightWrite = null;
      takeFirst(controller);
      if (!isClosing(stream) && stream.state === "writable") updateFull(stream, room(controller) <= 0);
      advance(controller);
    }, function (error) {
      if (stream.state === "writable") dropSink(controller);
      writeFailed(stream, error);
    });
  }

  function sizeOf(controller, chunk) {
    if (!controller.strategy) return 1;
    try {
      return Number(controller.strategy.size(chunk));
    } catch (error) {
      failIfWritable(controller, error);
      return 1;
    }
  }

  // Streams §5.5.4 "WritableStreamDefaultControllerWrite"
  function store(controller, chunk, size) {
    if (!(size >= 0 && size < Infinity)) {
      failIfWritable(controller, new RangeError("The size of a chunk must be a finite number that is not negative"));
      return;
    }
    controller.queue.push({ chunk: chunk, size: size });
    controller.total += size;
    var stream = controller.stream;
    if (!isClosing(stream) && stream.state === "writable") updateFull(stream, room(controller) <= 0);
    advance(controller);
  }

  // Streams §5.5.4 "SetUpWritableStreamDefaultController"
  function initialize(object, sink, strategy) {
    var stream = {
      kind: "WritableStream", state: "writable", error: undefined, writer: null, controller: null, isFull: false,
      inFlightWrite: null, inFlightClose: null, closeRequest: null, pendingAbort: null, writeRequests: [],
    };
    var controller = {
      kind: "WritableStreamDefaultController", stream: stream, sink: sink, strategy: strategy, highWaterMark: strategy.highWaterMark, queue: [],
      total: 0, isStarted: false, signal: __aborts.make(), object: Object.create(WritableStreamDefaultController.prototype),
    };
    __streams.keep(object, stream);
    __streams.keep(controller.object, controller);
    stream.controller = controller;
    updateFull(stream, room(controller) <= 0);
    then(resolved(sink.start(controller)), function () {
      controller.isStarted = true;
      advance(controller);
    }, function (error) {
      controller.isStarted = true;
      dealWithRejection(stream, error);
    });
  }

  // MARK: - Writers

  // Streams §5.5.1 "SetUpWritableStreamDefaultWriter"
  function acquireWriter(stream) {
    if (stream.writer) throw new TypeError("The stream already has a writer");
    var writer = { kind: "WritableStreamDefaultWriter", stream: stream, ready: null, closed: null };
    if (stream.state === "writable" && !isClosing(stream) && stream.isFull) writer.ready = deferred();
    else if (stream.state === "writable" || stream.state === "closed") writer.ready = settled(resolved(undefined));
    else writer.ready = settled(handled(rejected(stream.error)));
    if (stream.state === "writable" || stream.state === "erroring") writer.closed = deferred();
    else writer.closed = settled(stream.state === "closed" ? resolved(undefined) : handled(rejected(stream.error)));
    stream.writer = writer;
    return writer;
  }

  function rejectReady(writer, error) {
    if (writer.ready.isPending) writer.ready.reject(error);
    else writer.ready = settled(rejected(error));
    handled(writer.ready.promise);
  }

  function rejectClosed(writer, error) {
    if (writer.closed.isPending) writer.closed.reject(error);
    else writer.closed = settled(rejected(error));
    handled(writer.closed.promise);
  }

  // Streams §5.5.3 "WritableStreamDefaultWriterRelease"
  function releaseWriter(writer) {
    if (!writer.stream) return;
    var error = new TypeError("The writer was released");
    rejectReady(writer, error);
    rejectClosed(writer, error);
    writer.stream.writer = null;
    writer.stream = null;
  }

  // Streams §5.5.3 "WritableStreamDefaultWriterWrite"
  function write(writer, chunk) {
    var stream = writer.stream;
    var size = sizeOf(stream.controller, chunk);
    if (stream !== writer.stream) return rejected(new TypeError("The writer was released"));
    if (stream.state === "errored") return rejected(stream.error);
    if (isClosing(stream) || stream.state === "closed") return rejected(new TypeError("The stream is closed or closing"));
    if (stream.state === "erroring") return rejected(stream.error);
    var request = deferred();
    stream.writeRequests.push(request);
    store(stream.controller, chunk, size);
    return request.promise;
  }

  // Streams §5.5.3 "WritableStreamDefaultWriterGetDesiredSize"
  function desiredSize(stream) {
    if (stream.state === "errored" || stream.state === "erroring") return null;
    return stream.state === "closed" ? 0 : room(stream.controller);
  }

  return {
    abort: abort,
    close: close,
    isClosing: isClosing,
    failIfWritable: failIfWritable,
    initialize: initialize,
    acquireWriter: acquireWriter,
    releaseWriter: releaseWriter,
    write: write,
    desiredSize: desiredSize,

    closeIfOpen: function (stream) {
      if (isClosing(stream)) return rejected(new TypeError("The stream is closing already"));
      return close(stream);
    },
  };
})();

// MARK: - WritableStream

// Streams §5.2
__exposeClass(class WritableStream {
  constructor(sink, strategy) {
    if (sink === undefined) sink = {};
    if (Object(sink) !== sink) throw new TypeError("The sink is not an object");
    strategy = __streams.strategy(strategy);
    var abort = __streams.callback(sink, "abort");
    var close = __streams.callback(sink, "close");
    var start = __streams.callback(sink, "start");
    if (sink.type !== undefined) throw new RangeError("There is no type of writable stream");
    var write = __streams.callback(sink, "write");
    __streams.checkLimit(strategy);

    var controller;
    __writables.initialize(this, {
      start: function (made) {
        controller = made.object;
        return start && __streams.apply(start, sink, [controller]);
      },
      write: function (chunk) { return __streams.attempt(function () { return write && __streams.apply(write, sink, [chunk, controller]); }); },
      close: function () { return __streams.attempt(function () { return close && __streams.apply(close, sink, []); }); },
      abort: function (reason) { return __streams.attempt(function () { return abort && __streams.apply(abort, sink, [reason]); }); },
    }, strategy);
  }

  get locked() { return __streams.stateOf(this, "WritableStream").writer !== null; }
  get [Symbol.toStringTag]() { return "WritableStream"; }

  abort(reason) {
    return __streams.promise(this, "WritableStream", function (stream) {
      if (stream.writer) throw new TypeError("The stream has a writer");
      return __writables.abort(stream, reason);
    });
  }

  close() {
    return __streams.promise(this, "WritableStream", function (stream) {
      if (stream.writer) throw new TypeError("The stream has a writer");
      return __writables.closeIfOpen(stream);
    });
  }

  getWriter() {
    __streams.stateOf(this, "WritableStream");
    return new WritableStreamDefaultWriter(this);
  }
});

// MARK: - WritableStreamDefaultWriter

// Streams §5.3
__exposeClass((function () {
  function promise(writer, work) {
    return __streams.promise(writer, "WritableStreamDefaultWriter", function (state) {
      if (!state.stream) throw new TypeError("The writer was released");
      return work(state);
    });
  }

  return class WritableStreamDefaultWriter {
    constructor(stream) {
      __streams.keep(this, __writables.acquireWriter(__streams.stateOf(stream, "WritableStream")));
    }

    get closed() { return __streams.promise(this, "WritableStreamDefaultWriter", function (writer) { return writer.closed.promise; }); }
    get ready() { return __streams.promise(this, "WritableStreamDefaultWriter", function (writer) { return writer.ready.promise; }); }

    get desiredSize() {
      var stream = __streams.stateOf(this, "WritableStreamDefaultWriter").stream;
      if (!stream) throw new TypeError("The writer was released");
      return __writables.desiredSize(stream);
    }

    get [Symbol.toStringTag]() { return "WritableStreamDefaultWriter"; }

    abort(reason) { return promise(this, function (writer) { return __writables.abort(writer.stream, reason); }); }
    close() { return promise(this, function (writer) { return __writables.closeIfOpen(writer.stream); }); }
    write(chunk) { return promise(this, function (writer) { return __writables.write(writer, chunk); }); }
    releaseLock() { __writables.releaseWriter(__streams.stateOf(this, "WritableStreamDefaultWriter")); }
  };
})());

// MARK: - WritableStreamDefaultController

// Streams §5.4
__exposeClass(class WritableStreamDefaultController {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get signal() { return __streams.stateOf(this, "WritableStreamDefaultController").signal; }
  get [Symbol.toStringTag]() { return "WritableStreamDefaultController"; }

  error(error) {
    __writables.failIfWritable(__streams.stateOf(this, "WritableStreamDefaultController"), error);
  }
});
