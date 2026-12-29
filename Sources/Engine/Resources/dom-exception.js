// MARK: - DOMException

var __domExceptions = (function () {
  var states = new WeakMap();
  var apply = Reflect.apply, read = WeakMap.prototype.get, setPrototype = Object.setPrototypeOf, toObject = Object;
  var main = Error, leaveOut = Error.captureStackTrace;

  // Web IDL §2.8.1: the names with an old number. Three old numbers have no name any more.
  var names = [
    "IndexSizeError", null, "HierarchyRequestError", "WrongDocumentError", "InvalidCharacterError", null, "NoModificationAllowedError", "NotFoundError", "NotSupportedError",
    "InUseAttributeError", "InvalidStateError", "SyntaxError", "InvalidModificationError", "NamespaceError", "InvalidAccessError", null, "TypeMismatchError", "SecurityError",
    "NetworkError", "AbortError", "URLMismatchError", "QuotaExceededError", "TimeoutError", "InvalidNodeTypeError", "DataCloneError",
  ];
  var codes = { __proto__: null };
  names.forEach(function (name, index) { if (name !== null) codes[name] = index + 1; });

  function stateOf(value) { return apply(read, states, [value]); }

  // Web IDL §4.4
  var exception = class DOMException {
    constructor(message = "", name = "Error") {
      message = `${message}`;
      var error = make(`${name}`, message, new.target.prototype);
      apply(leaveOut, main, [error, exception]);
      return error;
    }
  };
  __exposeClass(exception);

  // Web IDL §3.14.1: it has everything an Error has, such as a stack.
  function make(name, message, prototype) {
    var error = new main();
    setPrototype(error, toObject(prototype) === prototype ? prototype : exception.prototype);
    states.set(error, { name: name, message: message, code: codes[name] || 0 });
    return error;
  }

  return { stateOf: stateOf, make: make };
})();

(function () {
  Object.setPrototypeOf(DOMException.prototype, Error.prototype);
  Object.defineProperty(DOMException.prototype, Symbol.toStringTag, { configurable: true, value: "DOMException" });

  ["name", "message", "code"].forEach(function (name) {
    Object.defineProperty(DOMException.prototype, name, {
      configurable: true,
      enumerable: true,
      get: function () {
        var state = __domExceptions.stateOf(this);
        if (!state) throw new TypeError("Not a DOMException");
        return state[name];
      },
    });
  });

  [
    "INDEX_SIZE_ERR", "DOMSTRING_SIZE_ERR", "HIERARCHY_REQUEST_ERR", "WRONG_DOCUMENT_ERR", "INVALID_CHARACTER_ERR", "NO_DATA_ALLOWED_ERR", "NO_MODIFICATION_ALLOWED_ERR", "NOT_FOUND_ERR",
    "NOT_SUPPORTED_ERR", "INUSE_ATTRIBUTE_ERR", "INVALID_STATE_ERR", "SYNTAX_ERR", "INVALID_MODIFICATION_ERR", "NAMESPACE_ERR", "INVALID_ACCESS_ERR", "VALIDATION_ERR", "TYPE_MISMATCH_ERR",
    "SECURITY_ERR", "NETWORK_ERR", "ABORT_ERR", "URL_MISMATCH_ERR", "QUOTA_EXCEEDED_ERR", "TIMEOUT_ERR", "INVALID_NODE_TYPE_ERR", "DATA_CLONE_ERR",
  ].forEach(function (name, index) {
    Object.defineProperty(DOMException, name, { value: index + 1, enumerable: true });
    Object.defineProperty(DOMException.prototype, name, { value: index + 1, enumerable: true });
  });
})();

function __domException(name, message) {
  return __domExceptions.make(name, message);
}
