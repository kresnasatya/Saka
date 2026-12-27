// MARK: - Microtasks

// HTML §8.8
function queueMicrotask(callback) {
  __needArguments(arguments, 1);
  if (typeof callback !== "function") throw new TypeError("The callback is not a function");
  __streams.then(__streams.resolved(), function () {
    try {
      callback();
    } catch (error) {
      _reportException("microtask", __consoleText(error), __stackText(error));
    }
  });
}
