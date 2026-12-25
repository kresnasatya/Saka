// MARK: - Shared helpers

var __globalThis = this;

function __domException(name, message) {
  var error = new Error(message);
  error.name = name;
  return error;
}

function __needArguments(args, count) {
  if (args.length < count) throw new TypeError("Not enough arguments");
}
