// MARK: - Pipes

// Streams §4.9.1 "ReadableStreamPipeTo"
var __pipe = (function () {
  var then = __streams.then;
  var resolved = __streams.resolved;

  function nothing() {}

  return function (source, target, options) {
    var reader = __streams.acquireReader(source);
    var writer = __writables.acquireWriter(target);
    var signal = options.signal && __aborts.state(options.signal);
    var result = __streams.deferred();
    var isEnding = false;
    var lastWrite = resolved(undefined);
    source.isDisturbed = true;

    function finish(failure) {
      __writables.releaseWriter(writer);
      __streams.releaseReader(reader);
      if (signal) signal.steps.delete(stop);
      if (failure) result.reject(failure.error);
      else result.resolve();
    }

    function waitForWrites() {
      var write = lastWrite;
      return then(write, function () { return write === lastWrite ? undefined : waitForWrites(); });
    }

    // Streams §4.9.1 "Shutdown with an action"
    function end(action, failure) {
      if (isEnding) return;
      isEnding = true;
      function act() {
        if (!action) return finish(failure);
        then(action(), function () { finish(failure); }, function (error) { finish({ error: error }); });
      }
      if (target.state === "writable" && !__writables.isClosing(target)) then(waitForWrites(), act);
      else act();
    }

    function cancelSource(error) {
      return function () { return __streams.cancelStream(source, error); };
    }

    function abortTarget(error) {
      return function () { return __writables.abort(target, error); };
    }

    function stop() {
      var error = signal.reason;
      end(function () {
        var actions = [];
        if (!options.preventAbort) actions.push(target.state === "writable" ? __writables.abort(target, error) : resolved(undefined));
        if (!options.preventCancel) actions.push(source.state === "readable" ? __streams.cancelStream(source, error) : resolved(undefined));
        return __streams.all(actions);
      }, { error: error });
    }

    function sourceFailed(error) {
      end(options.preventAbort ? null : abortTarget(error), { error: error });
    }

    function targetFailed(error) {
      end(options.preventCancel ? null : cancelSource(error), { error: error });
    }

    function sourceClosed() {
      end(options.preventClose ? null : function () {
        if (__writables.isClosing(target) || target.state === "closed") return resolved(undefined);
        return target.state === "errored" ? __streams.rejected(target.error) : __writables.close(target);
      });
    }

    function copyNext() {
      if (isEnding) return;
      then(writer.ready.promise, function () {
        if (isEnding) return;
        __streams.read(reader, {
          chunk: function (chunk) {
            lastWrite = then(resolved(undefined), function () {
              var written = then(__writables.write(writer, chunk), nothing, nothing);
              then(resolved(undefined), copyNext);
              return written;
            });
          },
          close: nothing,
          error: nothing,
        });
      }, nothing);
    }

    if (signal && signal.isAborted) {
      stop();
      return result.promise;
    }
    if (signal) signal.steps.add(stop);

    if (source.state === "errored") sourceFailed(source.error);
    else then(reader.closed.promise, undefined, sourceFailed);
    if (target.state === "errored") targetFailed(target.error);
    else then(writer.closed.promise, undefined, targetFailed);
    if (source.state === "closed") sourceClosed();
    else then(reader.closed.promise, sourceClosed, nothing);
    if (__writables.isClosing(target) || target.state === "closed") targetFailed(new TypeError("The stream to write to is closed or closing"));
    copyNext();
    return result.promise;
  };
})();

// MARK: - ReadableStream

(function () {
  function pipeOptions(value) {
    var options = __streams.dictionary(value);
    var read = { preventAbort: !!options.preventAbort, preventCancel: !!options.preventCancel, preventClose: !!options.preventClose, signal: options.signal };
    if (read.signal !== undefined) __aborts.state(read.signal);
    return read;
  }

  function checkUnlocked(source, target) {
    if (source.reader || target.writer) throw new TypeError("One of the streams is already in use");
  }

  // Streams §4.2.4
  var methods = {
    pipeTo(destination, options) {
      return __streams.promise(this, "ReadableStream", function (source) {
        var target = __streams.stateOf(destination, "WritableStream");
        var read = pipeOptions(options);
        checkUnlocked(source, target);
        return __pipe(source, target, read);
      });
    },

    pipeThrough(transform, options) {
      var source = __streams.stateOf(this, "ReadableStream");
      __needArguments(arguments, 1);
      var ends = __streams.dictionary(transform);
      var readable = ends.readable;
      __streams.stateOf(readable, "ReadableStream");
      var target = __streams.stateOf(ends.writable, "WritableStream");
      var read = pipeOptions(options);
      checkUnlocked(source, target);
      __streams.handled(__pipe(source, target, read));
      return readable;
    },
  };

  Object.keys(methods).forEach(function (name) {
    Object.defineProperty(ReadableStream.prototype, name, { value: methods[name], writable: true, configurable: true });
  });
  Object.defineProperty(ReadableStream.prototype.pipeTo, "length", { value: 1, configurable: true });
  Object.defineProperty(ReadableStream.prototype.pipeThrough, "length", { value: 1, configurable: true });
})();
