// MARK: - Nodes of other pages

var __adoption = (function () {
  // Only pages of the same origin can hold each other's nodes.
  function ownerOf(node) {
    if (__nodes.has(node)) return __scope;
    if (Object(node) !== node) return null;
    return __otherPage(function (page) { return page.__nodes.has(node); });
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
    __canvases.receive(node, handle, source);
  }

  // DOM §4.5 "adopt"
  function adopt(node) {
    var source = neededOwner(node);
    if (source === __scope) return node;
    source.__nodes.pin(node);
    source.__noteLeaving(null, [node]);
    source.__mutations.willLeavePage(source.__handleOf(node));
    var moved = _adoptNode(source.__windows.ownID, source.__handleOf(node));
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
    handleHere: function (node) { return __nodes.has(node) ? __handleOf(node) : -1; },
    isShadowRoot: function (node, owner) { return owner._shadowHost(owner.__handleOf(node)) !== -1; },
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
  if (owner !== __scope) return __ownedBy(this, __adoption.adopt(node));
  if (__handleOf(node) === _documentElement()) throw __domException("NotSupportedError", "Saka cannot remove the root element yet.");
  var parent = _getParent(__handleOf(node));
  if (parent !== -1) __nodes.get(parent).removeChild(node);
  _setOwnerDocument(__handleOf(node), this === __document ? -1 : __handleOf(this));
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
  var copy = __adoption.adopt(owner.__nodes.get(owner._cloneNode(owner.__handleOf(node), isDeep)));
  _setOwnerDocument(__handleOf(copy), this === __document ? -1 : __handleOf(this));
  return copy;
};
