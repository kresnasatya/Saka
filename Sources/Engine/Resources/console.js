// MARK: - Console

function __consoleText(value) {
  try {
    return String(value);
  } catch (error) {
    return Object.prototype.toString.call(value);
  }
}

function __stackText(error) {
  try {
    return typeof error.stack === "string" ? error.stack : null;
  } catch (unreadable) {
    return null;
  }
}

// Console Standard §2.1: a call without arguments prints nothing.
function __consoleMethod(prefix) {
  return function () {
    if (arguments.length === 0) return;
    _log(prefix + Array.prototype.map.call(arguments, __consoleText).join(" "));
  };
}

console = {
  log: __consoleMethod(""),
  warn: __consoleMethod("[warn] "),
  error: __consoleMethod("[error] "),
};
