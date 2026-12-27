// MARK: - Bodies

var __bodies = (function () {
  var states = new WeakMap();
  var parse = JSON.parse;

  function stateOf(object) {
    var state = states.get(object);
    if (!state) throw new TypeError("Not a Request or a Response");
    return state;
  }

  function ofBytes(bytes) {
    return { bytes: bytes, stream: null, isUsed: false };
  }

  function ofStream(stream) {
    return { bytes: null, stream: stream, isUsed: false };
  }

  // Fetch §5.2 "extract"
  function extract(value) {
    if (__streams.has(value) && value instanceof ReadableStream) {
      var state = __streams.stateOf(value, "ReadableStream");
      if (state.isDisturbed || state.reader) throw new TypeError("The stream is in use");
      return { body: ofStream(value), type: "" };
    }
    var content = __requestBody(value);
    return { body: ofBytes(content.bytes ? content.bytes.slice() : __utf8Bytes(content.text)), type: content.type };
  }

  // Fetch §5.3 "body used"
  function isUsed(body) {
    return body !== null && (body.stream ? __streams.stateOf(body.stream, "ReadableStream").isDisturbed : body.isUsed);
  }

  // Fetch §5.3 "unusable"
  function isUnusable(body) {
    return isUsed(body) || body !== null && body.stream !== null && __streams.stateOf(body.stream, "ReadableStream").reader !== null;
  }

  function streamOf(body) {
    if (body === null || body.stream) return body && body.stream;
    body.stream = __blobs.stream(body.bytes);
    if (body.isUsed) {
      var state = __streams.stateOf(body.stream, "ReadableStream");
      __streams.acquireReader(state);
      state.isDisturbed = true;
    }
    return body.stream;
  }

  function join(chunks) {
    var joined = new Uint8Array(chunks.reduce(function (size, chunk) { return size + chunk.length; }, 0)), offset = 0;
    chunks.forEach(function (chunk) {
      joined.set(chunk, offset);
      offset += chunk.length;
    });
    return joined;
  }

  // Streams §9.1.2 "read all bytes"
  function readStream(stream) {
    var reader = __streams.acquireReader(__streams.stateOf(stream, "ReadableStream")), chunks = [], result = __streams.deferred();
    function next() {
      __streams.read(reader, {
        chunk: function (chunk) {
          if (!(chunk instanceof Uint8Array)) return result.reject(new TypeError("The stream holds something else than bytes"));
          chunks.push(chunk);
          __streams.then(__streams.resolved(), next);
        },
        close: function () { result.resolve(join(chunks)); },
        error: result.reject,
      });
    }
    next();
    return result.promise;
  }

  function read(body) {
    if (body === null) return __streams.resolved(new Uint8Array(0));
    if (isUnusable(body)) return __streams.rejected(new TypeError("The body was read already"));
    if (body.stream) return readStream(body.stream);
    body.isUsed = true;
    return __streams.resolved(body.bytes);
  }

  // Fetch §5.3 "consume body"
  function consume(object, convert) {
    return __streams.attempt(function () { return __streams.then(read(stateOf(object).body), convert); });
  }

  function typeOf(object) {
    return __headerLists.valueOf(__headerLists.stateOf(stateOf(object).headers), "content-type") || "";
  }

  // Fetch §5.3 "formData()"
  function entriesOf(bytes, type) {
    var essence = type.split(";")[0].trim().toLowerCase();
    if (essence === "multipart/form-data") return __multipart.decode(bytes, type);
    if (essence === "application/x-www-form-urlencoded") return __forms.parse(__blobs.text(bytes));
    throw new TypeError("The body is not a form");
  }

  function split(body) {
    var branches = __streams.tee(__streams.stateOf(body.stream, "ReadableStream"));
    body.stream = branches[0];
    return ofStream(branches[1]);
  }

  return {
    extract: extract, ofBytes: ofBytes, read: read, consume: consume, isUnusable: isUnusable,

    open: function (object, body, headers) { states.set(object, { body: body, headers: headers }); },
    bodyOf: function (object) { return stateOf(object).body; },

    // Fetch §2.2.4 "clone a body"
    clone: function (object) {
      var body = stateOf(object).body;
      if (isUnusable(body)) throw new TypeError("The body was read already");
      if (body === null) return null;
      return body.stream ? split(body) : ofBytes(body.bytes);
    },

    // Fetch §5.4 "create a proxy": the first request cannot use its body any more.
    take: function (object) {
      var body = stateOf(object).body;
      if (isUnusable(body)) throw new TypeError("The body was read already");
      if (body === null) return null;
      if (body.stream) {
        var branches = __streams.tee(__streams.stateOf(body.stream, "ReadableStream"));
        __streams.stateOf(body.stream, "ReadableStream").isDisturbed = true;
        __streams.handled(branches[1].cancel());
        return ofStream(branches[0]);
      }
      body.isUsed = true;
      return ofBytes(body.bytes);
    },

    // Fetch §5.3
    mixInto: function (constructor) {
      var members = {
        get body() { return streamOf(stateOf(this).body); },
        get bodyUsed() { return isUsed(stateOf(this).body); },
        arrayBuffer() { return consume(this, function (bytes) { return bytes.slice().buffer; }); },
        blob() {
          var object = this;
          return consume(object, function (bytes) { return __blobs.make(bytes, __blobs.normalizedType(typeOf(object))); });
        },
        bytes() { return consume(this, function (bytes) { return bytes.slice(); }); },
        formData() {
          var object = this;
          return consume(object, function (bytes) { return __formData.make(entriesOf(bytes, typeOf(object))); });
        },
        json() { return consume(this, function (bytes) { return parse(__blobs.text(bytes)); }); },
        text() { return consume(this, __blobs.text); },
      };
      Object.keys(members).forEach(function (name) {
        Object.defineProperty(constructor.prototype, name, Object.getOwnPropertyDescriptor(members, name));
      });
    },
  };
})();
