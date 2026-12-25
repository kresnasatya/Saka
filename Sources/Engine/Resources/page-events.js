// MARK: - Navigation times

function __navigationTime(name) {
  if (name === "navigationStart") return 0;
  throw __domException("InvalidAccessError", "The time of '" + name + "' is not known.");
}

// MARK: - Page events

var __pageHandlers = ["click", "submit", "keydown", "focus", "blur", "load", "error"];

// DOM §4.4 and §4.5 "get the parent": a load event does not go from the document to the window.
function __eventPath(target, type) {
  var path = [target];
  if (target instanceof Node) {
    for (var parent = target.parentNode; parent; parent = parent.parentNode) path.push(parent);
    if (path[path.length - 1].handle !== _documentElement()) return path;
    path.push(document);
  } else if (target !== document) {
    return path;
  }
  if (type !== "load") path.push(window);
  return path;
}

// HTML §8.1.8.1: an attribute such as onclick="..." counts until a script sets the property.
function __runHandlerAttribute(target, event) {
  if (!(target instanceof Node)) return;
  var state = __targetState(target);
  if (state && event.type in state.handlers) return;
  var code = target.getAttribute("on" + event.type);
  if (code && __allowsEventHandler(target.handle, code)) return __compileEventHandler(code).call(target, event);
}

var __compileEventHandler = (function (compile) {
  return function (code) { return compile("event", code); };
})(Function);
