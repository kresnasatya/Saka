// MARK: - Nodes of other pages

var __adoption = (function () {
  // Only pages of the same origin can hold each other's nodes.
  function ownerOf(node) {
    if (__nodes.has(node)) return __globalThis;
    if (Object(node) !== node || !Object.prototype.hasOwnProperty.call(node, "handle")) return null;
    var waiting = [_parentWindow(__windows.ownID), _topWindow()], seen = new Set([-1]);
    while (waiting.length) {
      var id = waiting.shift();
      if (seen.has(id)) continue;
      seen.add(id);
      var other = id === __windows.ownID ? undefined : _windowGlobal(id);
      if (other && other.__nodes.has(node)) return other;
      waiting = waiting.concat(_childWindows(id));
    }
    return null;
  }

  function neededOwner(node) {
    var owner = ownerOf(node);
    if (!owner) throw new TypeError("The argument is not a Node");
    return owner;
  }

  // Each page has its own classes and functions, so a node gets those of the page it moves to.
  function take(node, handle, source) {
    var place = source.__nodeInterfaces.findIndex(function (constructor) { return constructor.prototype === Object.getPrototypeOf(node); });
    __nodes.receive(node, handle, place === -1 ? __prototypeOfKind(_nodeKind(handle)) : __nodeInterfaces[place].prototype);
    var state = source.__targetState(node), style = source.__inlineStyles.get(node);
    if (state) __eventTargets.set(node, state);
    if (style) __inlineStyles.set(node, style);
    __attrs.adopt(node, source.__attrs);
    __mutations.receive(node, source);
  }

  // DOM §4.5 "adopt"
  function adopt(node) {
    var source = neededOwner(node);
    if (source === __globalThis) return node;
    source.__nodes.pin(node);
    source.__noteLeaving(null, [node]);
    source.__mutations.willLeavePage(node.handle);
    var moved = _adoptNode(source.__windows.ownID, node.handle);
    if (moved.length === 0) throw __domException("NotSupportedError", "Saka cannot move the root element, or a frame into itself, yet.");
    for (var i = 0; i < moved.length; i += 2) {
      var object = source.__nodes.release(moved[i]);
      if (object) take(object, moved[i + 1], source);
    }
    return node;
  }

  return {
    ownerOf: ownerOf,
    neededOwner: neededOwner,
    adopt: adopt,
    handleHere: function (node) { return __nodes.has(node) ? node.handle : -1; },
    isShadowRoot: function (node, owner) { return owner._shadowHost(node.handle) !== -1; },
  };
})();

// MARK: - Document

// DOM §4.5
Document.prototype.adoptNode = function adoptNode(node) {
  __needDocument(this);
  __needArguments(arguments, 1);
  if (Object(node) === node && node.nodeType === 9) throw __domException("NotSupportedError", "A document cannot be adopted.");
  var owner = __adoption.neededOwner(node);
  if (__adoption.isShadowRoot(node, owner)) throw __domException("HierarchyRequestError", "A shadow root cannot be moved.");
  if (owner !== __globalThis) return __ownedBy(this, __adoption.adopt(node));
  if (node.handle === _documentElement()) throw __domException("NotSupportedError", "Saka cannot remove the root element yet.");
  var parent = _getParent(node.handle);
  if (parent !== -1) __nodes.get(parent).removeChild(node);
  _setOwnerDocument(node.handle, this === __document ? -1 : this.handle);
  return node;
};

// DOM §4.5
Document.prototype.importNode = function importNode(node, deep) {
  __needDocument(this);
  __needArguments(arguments, 1);
  var isDeep = deep !== null && typeof deep === "object" ? !deep.selfOnly : !!deep;
  var owner = __adoption.neededOwner(node);
  if (node.nodeType === 9) throw __domException("NotSupportedError", "A document cannot be imported.");
  if (__adoption.isShadowRoot(node, owner)) throw __domException("NotSupportedError", "A shadow root cannot be copied.");
  var copy = __adoption.adopt(owner.__nodes.get(owner._cloneNode(node.handle, isDeep)));
  _setOwnerDocument(copy.handle, this === __document ? -1 : this.handle);
  return copy;
};
