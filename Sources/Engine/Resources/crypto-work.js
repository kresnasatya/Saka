// MARK: - Crypto work

var __cryptoWork = (function () {
  var waiting = new Map();
  var last = 0;
  var encode = btoa, decode = atob, stringify = JSON.stringify, parse = JSON.parse;

  function text(bytes) {
    var parts = [];
    for (var i = 0; i < bytes.length; i += 8192) parts.push(String.fromCharCode.apply(null, bytes.subarray(i, i + 8192)));
    return encode(parts.join(""));
  }

  function written(request) {
    var fields = {};
    Object.keys(request).forEach(function (name) {
      var value = request[name];
      if (value === undefined) return;
      if (value instanceof __KeyMaterial) fields[name + "ID"] = String(value.id);
      else fields[name] = value instanceof Uint8Array ? text(value) : String(value);
    });
    return stringify(fields);
  }

  function read(answer) {
    var material = answer.key === undefined ? undefined : new __KeyMaterial(Number(answer.key), Number(answer.length));
    if (answer.jwk !== undefined) return { members: parse(answer.jwk), secret: material };
    return material || Uint8Array.from(decode(answer.data), function (letter) { return letter.charCodeAt(0); });
  }

  function isFailure(answer) {
    return answer.data === undefined && answer.key === undefined && answer.jwk === undefined;
  }

  function failure(name) {
    return __domException(name || "OperationError", "The operation failed.");
  }

  return {
    kept: function (isExtractable) { return isExtractable ? "extractable" : "secret"; },

    now: function (request, name) {
      var answer = _cryptoNow(written(request));
      if (isFailure(answer)) throw failure(name);
      return read(answer);
    },

    run: function (request, name) {
      var fields = written(request);
      return new Promise(function (resolve, reject) {
        last += 1;
        waiting.set(last, { resolve: resolve, reject: reject, failure: name });
        _cryptoStart(last, fields);
      });
    },

    finish: function (id, answer) {
      var task = waiting.get(id);
      if (!task) return;
      waiting.delete(id);
      if (isFailure(answer)) task.reject(failure(task.failure));
      else task.resolve(read(answer));
    },
  };
})();

function __finishCrypto(id, answer) {
  __cryptoWork.finish(id, answer);
}
