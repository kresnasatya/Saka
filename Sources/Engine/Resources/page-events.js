// MARK: - Page events

var __pageHandlers = ["click", "submit", "keydown", "keypress", "keyup", "focus", "blur", "load", "error"];

// DOM §4.4, §4.5 and §4.8 "get the parent": a load event does not go from the document to the window,
// and an event that is not composed does not leave the shadow tree it starts in.
function __eventPath(target, state) {
  var path = [target];
  if (__isTreeNode(target)) {
    var border = null;
    for (var next = target; next; next = __parentForEvent(next, state.composed || next !== border)) {
      // DOM §2.9: an event between two nodes of one shadow tree is not seen outside.
      if (state.related && next !== target && __isShadowRoot(path[path.length - 1]) && __isTreeNode(state.related) && __retarget(state.related, next) === next) return path;
      if (next !== target) path.push(next);
      border = border || __isShadowRoot(next) && next;
    }
    if (__handleOf(path[path.length - 1]) !== _documentElement()) return path;
    path.push(document);
  } else if (target !== document) {
    return path;
  }
  if (state.type !== "load") path.push(window);
  return path;
}

function __parentForEvent(node, crosses) {
  var parent = _getParent(__handleOf(node));
  return __nodeOrNull(parent === -1 && crosses ? _shadowHost(__handleOf(node)) : parent);
}

function __isShadowRoot(value) {
  return value instanceof ShadowRoot;
}

// DOM §2.9 "dispatch": outside a shadow tree, its host stands for what is inside.
function __targetsAlong(path) {
  var target = path[0];
  return path.map(function (node, index) {
    if (index > 0 && __isShadowRoot(path[index - 1])) target = node;
    return target;
  });
}

// DOM §2.2 "composedPath()"
function __visiblePath(path, from) {
  var start = path.indexOf(from);
  while (start > 0 && !(__isShadowRoot(path[start - 1]) && path[start - 1].mode === "closed")) start--;
  return path.slice(Math.max(start, 0));
}

// HTML §8.1.8.1: an attribute such as onclick="..." counts until a script sets the property.
function __runHandlerAttribute(target, event) {
  if (!(target instanceof Element)) return;
  var state = __targetState(target);
  if (state && event.type in state.handlers) return;
  var code = target.getAttribute("on" + event.type);
  // HTML §8.1.8.1: where scripting is disabled, such an attribute gives no handler.
  if (code && _ownerDocument(__handleOf(target)) === -1 && __allowsEventHandler(__handleOf(target), code)) return __compileEventHandler(code).call(target, event);
}

var __compileEventHandler = (function (compile) {
  return function (code) { return compile("event", code); };
})(Function);
