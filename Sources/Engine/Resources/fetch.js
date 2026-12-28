// MARK: - fetch

// Fetch §5.6
function fetch(input) {
  var init = arguments[1], count = arguments.length;
  var result = __streams.deferred();
  try {
    if (count === 0) throw new TypeError("An address is missing");
    __fetches.start(new __fetches.Request(input, init), result.resolve, result.reject);
  } catch (error) {
    result.reject(error);
  }
  return result.promise;
}

__exposeFunctions(fetch);

var __fetches = (function () {
  function open(id, request, bytes) {
    var state = __fetchRequests.stateOf(request);
    _requestOpen(id, state.method, state.url);
    __headerLists.sorted(state.headers).forEach(function (header) { _requestHeader(id, header[0], header[1]); });
    _requestModes(id, state.mode, state.redirect, state.credentials);
    _requestReferrer(id, state.referrer, state.referrerPolicy);
    _requestIntegrity(id, state.integrity);
    if (bytes) _requestBytes(id, __structured.bytesText(bytes));
  }

  return {
    Request: Request,

    start: function (request, resolve, reject) {
      var state = __fetchRequests.stateOf(request), abort = __aborts.state(state.signal), id = 0, isOver = false;
      if (abort.isAborted) return reject(abort.reason);

      function finish() {
        isOver = true;
        abort.steps.delete(stop);
        delete __requests[id];
      }

      function stop() {
        if (id) _requestCancel(id);
        finish();
        reject(abort.reason);
      }

      function fail(error) {
        finish();
        reject(error);
      }

      function send(bytes) {
        if (isOver) return;
        id = ++__requestCounter;
        open(id, request, bytes);
        __requests[id] = function (answer) {
          finish();
          if (answer.status === undefined) reject(new TypeError("The request to " + state.url + " failed"));
          else resolve(__fetchResponses.arrived(answer, state.method));
        };
        _fetchSend(id);
      }

      abort.steps.add(stop);
      var body = __bodies.bodyOf(request);
      if (body === null) return send(null);
      var reading = __bodies.read(body);
      if (body.stream) __streams.then(reading, send, fail);
      else send(body.bytes);
    },
  };
})();
