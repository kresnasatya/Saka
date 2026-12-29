// MARK: - Microtasks

// ECMAScript §27.7.5.3 "Await": it never asks the page's Promise, which a page can replace.
var __afterScript = (0, async function (work) {
  await undefined;
  work();
});

__exposeFunctions(queueMicrotask);

// HTML §8.8
function queueMicrotask(callback) {
  __needArguments(arguments, 1);
  if (typeof callback !== "function") throw new TypeError("The callback is not a function");
  __afterScript(function () {
    try {
      callback();
    } catch (error) {
      _reportException("microtask", __consoleText(error), __stackText(error));
    }
  });
}
