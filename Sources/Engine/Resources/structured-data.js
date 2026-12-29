// MARK: - Structured data

// HTML §2.7.4 and §2.7.7: a message is a copy, never the object itself. Saka turns it into text, so
// nothing a page made can reach a page of another origin. Every object is one numbered record and
// the values inside it point to records by number, which keeps loops and shared objects.
var __structured = (function () {
  var stringify = JSON.stringify;
  var parse = JSON.parse;
  var encodeBytes = btoa;
  var decodeBytes = atob;
  var tagOf = Object.prototype.toString;
  var typedArrayName = __typedArrayName;
  var detach = ArrayBuffer.prototype.transfer;

  var viewNames = ["DataView", "Int8Array", "Uint8Array", "Uint8ClampedArray", "Int16Array", "Uint16Array", "Int32Array", "Uint32Array",
    "Float32Array", "Float64Array", "BigInt64Array", "BigUint64Array"];
  var errorNames = ["Error", "EvalError", "RangeError", "ReferenceError", "SyntaxError", "TypeError", "URIError"];
  var uncopyable = ["Function", "Promise", "WeakMap", "WeakSet", "WeakRef", "Generator", "Symbol"];
  var constructors = { __proto__: null };
  viewNames.concat(errorNames).forEach(function (name) { constructors[name] = __globalThis[name]; });

  function getter(prototype, name) {
    return Object.getOwnPropertyDescriptor(prototype, name).get;
  }

  var readers = [
    ["Date", Date.prototype.getTime],
    ["RegExp", getter(RegExp.prototype, "source")],
    ["Map", getter(Map.prototype, "size")],
    ["Set", getter(Set.prototype, "size")],
    ["ArrayBuffer", getter(ArrayBuffer.prototype, "byteLength")],
    ["Boxed", Number.prototype.valueOf],
    ["Boxed", String.prototype.valueOf],
    ["Boxed", Boolean.prototype.valueOf],
    ["Boxed", BigInt.prototype.valueOf],
  ];

  function refuse(what) {
    throw __domException("DataCloneError", what + " cannot be copied.");
  }

  function isPlatformObject(value) {
    return value instanceof EventTarget || __eventStates.has(value) || __streams.has(value) || __aborts.has(value) || __formData.has(value) || __trustedTypes.has(value) || __cryptoKeys.has(value) || __isPageObject(value);
  }

  function kindOf(value) {
    if (__domExceptions.stateOf(value)) return "DOMException";
    if (__files.has(value)) return "File";
    if (__blobs.has(value)) return "Blob";
    if (Array.isArray(value)) return "Array";
    if (ArrayBuffer.isView(value)) return "View";
    var prototype = Object.getPrototypeOf(value);
    if (prototype === Object.prototype || prototype === null) return "Object";
    for (var i = 0; i < readers.length; i++) {
      try {
        readers[i][1].call(value);
        return readers[i][0];
      } catch (notThisKind) {}
    }
    var tag = tagOf.call(value).slice(8, -1);
    if (uncopyable.indexOf(tag) !== -1) refuse("A " + tag);
    return tag === "Error" ? "Error" : "Object";
  }

  // MARK: - Writing

  function bytesText(buffer) {
    var bytes = new Uint8Array(buffer);
    var parts = [];
    for (var i = 0; i < bytes.length; i += 8192) parts.push(String.fromCharCode.apply(null, bytes.subarray(i, i + 8192)));
    return encodeBytes(parts.join(""));
  }

  var writers = {
    __proto__: null,
    Array: function (list, token) {
      var keys = Object.keys(list);
      if (keys.length !== list.length || (keys.length && keys[keys.length - 1] !== String(keys.length - 1))) {
        return ["Array", list.length, properties(list, keys, token)];
      }
      var items = [];
      for (var i = 0; i < keys.length; i++) items.push(token(list[i]));
      return ["List", items];
    },
    Object: function (object, token) { return ["Object", properties(object, Object.keys(object), token)]; },
    Map: function (map, token) {
      var items = [];
      Map.prototype.forEach.call(map, function (value, key) { items.push(token(key), token(value)); });
      return ["Map", items];
    },
    Set: function (set, token) {
      var items = [];
      Set.prototype.forEach.call(set, function (value) { items.push(token(value)); });
      return ["Set", items];
    },
    Date: function (date, token) { return ["Date", token(Date.prototype.getTime.call(date))]; },
    RegExp: function (pattern) { return ["RegExp", pattern.source, pattern.flags]; },
    Boxed: function (box, token) { return ["Boxed", token(box.valueOf())]; },
    Error: function (error, token) {
      var name = String(error.name);
      var message = Object.getOwnPropertyDescriptor(error, "message");
      return ["Error", errorNames.indexOf(name) === -1 ? "Error" : name, token(message && "value" in message ? String(message.value) : undefined)];
    },
    DOMException: function (error) {
      var state = __domExceptions.stateOf(error);
      return ["DOMException", state.name, state.message];
    },
    ArrayBuffer: function (buffer) { return ["ArrayBuffer", bytesText(buffer)]; },
    Blob: function (blob) {
      var state = __blobs.check(blob);
      return ["Blob", bytesText(state.bytes), state.type];
    },
    File: function (file) {
      var state = __blobs.check(file), info = __files.check(file);
      return ["File", bytesText(state.bytes), state.type, info.name, info.lastModified];
    },
    View: function (view, token) {
      var name = typedArrayName.call(view);
      return ["View", name || "DataView", token(view.buffer), view.byteOffset, name ? view.length : view.byteLength];
    },
  };

  function properties(object, keys, token) {
    return keys.map(function (key) { return [key, token(object[key])]; });
  }

  // HTML §2.7.8: only an ArrayBuffer or a MessagePort can be handed over, and only once.
  function transferred(list) {
    var items = list === undefined ? [] : Array.from(list);
    items.forEach(function (item, index) {
      if (!__ports.idOf(item) && (Object(item) !== item || kindOf(item) !== "ArrayBuffer")) refuse("An object in the transfer list");
      if (items.indexOf(item) !== index) refuse("An object that is twice in the transfer list");
    });
    return items;
  }

  function serialize(value, transfer) {
    var handedOver = transferred(transfer);
    var ports = handedOver.filter(__ports.idOf);
    var numbers = new Map();
    var found = [];
    var records = [];

    function token(value) {
      if (value === null || typeof value === "string" || typeof value === "boolean") return value;
      if (value === undefined) return ["undefined"];
      if (typeof value === "number") return isFinite(value) && !Object.is(value, -0) ? value : ["number", Object.is(value, -0) ? "-0" : String(value)];
      if (typeof value === "bigint") return ["bigint", String(value)];
      if (ports.indexOf(value) !== -1) return ["port", ports.indexOf(value)];
      if (typeof value !== "object" || isPlatformObject(value)) refuse("A " + (typeof value === "object" ? "browser object" : typeof value));
      if (!numbers.has(value)) {
        numbers.set(value, found.length);
        found.push(value);
      }
      return ["ref", numbers.get(value)];
    }

    var root = token(value);
    for (var i = 0; i < found.length; i++) records.push(writers[kindOf(found[i])](found[i], token));
    if (detach) handedOver.forEach(function (item) { if (ports.indexOf(item) === -1) detach.call(item); });
    return { data: stringify([root, records]), ports: ports.map(__ports.detach) };
  }

  // MARK: - Reading

  function buffer(text) {
    var characters = decodeBytes(text);
    var bytes = new Uint8Array(characters.length);
    for (var i = 0; i < characters.length; i++) bytes[i] = characters.charCodeAt(i);
    return bytes.buffer;
  }

  function construct(names, name) {
    if (names.indexOf(name) === -1) throw new TypeError("Unknown type");
    return constructors[name];
  }

  var makers = {
    __proto__: null,
    List: function () { return []; },
    Array: function (record) { return new Array(record[1]); },
    Object: function () { return {}; },
    Map: function () { return new Map(); },
    Set: function () { return new Set(); },
    Date: function (record, value) { return new Date(value(record[1])); },
    RegExp: function (record) { return new RegExp(record[1], record[2]); },
    Boxed: function (record, value) { return Object(value(record[1])); },
    Error: function (record, value) { return new (construct(errorNames, record[1]))(value(record[2])); },
    DOMException: function (record) { return __domException(String(record[1]), String(record[2])); },
    ArrayBuffer: function (record) { return buffer(record[1]); },
    Blob: function (record) { return __blobs.make(new Uint8Array(buffer(record[1])), __blobs.normalizedType(String(record[2]))); },
    File: function (record) {
      return __files.make(new Uint8Array(buffer(record[1])), __blobs.normalizedType(String(record[2])), String(record[3]), Number(record[4]));
    },
    View: function (record, value) { return new (construct(viewNames, record[1]))(value(record[2]), record[3], record[4]); },
  };

  function setProperties(object, entries, value) {
    entries.forEach(function (entry) {
      if (entry[0] in object) {
        Object.defineProperty(object, entry[0], { value: value(entry[1]), writable: true, enumerable: true, configurable: true });
      } else {
        object[entry[0]] = value(entry[1]);
      }
    });
  }

  var fillers = {
    __proto__: null,
    List: function (list, record, value) { record[1].forEach(function (item) { list.push(value(item)); }); },
    Array: function (list, record, value) { setProperties(list, record[2], value); },
    Object: function (object, record, value) { setProperties(object, record[1], value); },
    Map: function (map, record, value) {
      for (var i = 0; i < record[1].length; i += 2) map.set(value(record[1][i]), value(record[1][i + 1]));
    },
    Set: function (set, record, value) { record[1].forEach(function (item) { set.add(value(item)); }); },
  };

  function deserialize(text, ports) {
    var message = parse(text);
    if (!Array.isArray(message) || !Array.isArray(message[1])) throw new TypeError("Not a message");
    var records = message[1];
    var made = [];

    function object(index) {
      if (index in made) return made[index];
      var record = records[index];
      if (!Array.isArray(record) || !makers[record[0]]) throw new TypeError("Unknown type");
      return made[index] = makers[record[0]](record, value);
    }

    function value(token) {
      if (!Array.isArray(token)) return token;
      switch (token[0]) {
        case "undefined": return undefined;
        case "number": return Number(token[1]);
        case "bigint": return BigInt(token[1]);
        case "ref": return object(token[1]);
        case "port":
          if (!ports[token[1]]) throw new TypeError("Unknown port");
          return ports[token[1]];
        default: throw new TypeError("Unknown type");
      }
    }

    records.forEach(function (record, index) {
      var target = object(index);
      if (fillers[record[0]]) fillers[record[0]](target, record, value);
    });
    return value(message[0]);
  }

  function isBuffer(value) {
    return Object(value) === value && kindOf(value) === "ArrayBuffer";
  }

  function serializeForWorker(value, options) {
    var transfer = __transferList(options);
    if (transfer !== undefined && Array.from(transfer).some(function (item) { return __ports.idOf(item) !== undefined; })) {
      throw __domException("NotSupportedError", "Saka cannot send a port to or from a worker yet.");
    }
    return serialize(value, transfer).data;
  }

  return { serialize: serialize, serializeForWorker: serializeForWorker, deserialize: deserialize, isBuffer: isBuffer, bytesText: bytesText, textBytes: function (text) { return new Uint8Array(buffer(text)); } };
})();

__exposeFunctions(structuredClone);

// HTML §2.7.11
function structuredClone(value, options) {
  __needArguments(arguments, 1);
  var copy = __structured.serialize(value, options ? options.transfer : undefined);
  if (copy.ports.length) _movePorts(copy.ports);
  return __structured.deserialize(copy.data, copy.ports.map(__ports.receive));
}
