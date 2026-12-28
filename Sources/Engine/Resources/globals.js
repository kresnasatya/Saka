// MARK: - Shared helpers

var __globalThis = this;

function __expose(name, value) {
  Object.defineProperty(__globalThis, name, { value: value, writable: true, enumerable: true, configurable: true });
}

function __exposeFunctions(...functions) {
  functions.forEach(function (body) { __expose(body.name, body); });
}

function __exposeClass(value) {
  Object.defineProperty(__globalThis, value.name, { value: value, writable: true, configurable: true });
}

function __domException(name, message) {
  var error = new Error(message);
  error.name = name;
  return error;
}

function __needArguments(args, count) {
  if (args.length < count) throw new TypeError("Not enough arguments");
}
