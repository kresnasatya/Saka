// MARK: - Inserting

// DOM §4.2.6 "convert nodes into a node": a text becomes a node, and a fragment stands for its children.
function __nodesToInsert(items) {
  var nodes = [];
  Array.prototype.forEach.call(items, function (item) {
    if (!(item instanceof Node) && !__adoption.ownerOf(item)) item = new Text(String(item));
    nodes = nodes.concat(__insertedNodes(item));
  });
  return nodes;
}

function __insertedNodes(node) {
  var owner = __adoption.neededOwner(node);
  var type = owner._nodeType(owner.__handleOf(node));
  if (type === 9) throw __domException("HierarchyRequestError", "A document cannot be put into another node.");
  if (type !== 11) return [node];
  if (__adoption.isShadowRoot(node, owner)) throw __domException("HierarchyRequestError", "A shadow root cannot be moved.");
  return owner.__childNodesOf(node);
}

function __handles(nodes) {
  return nodes.map(__handleOf);
}

function __checkEdit(outcome) {
  if (outcome === 1) throw __domException("HierarchyRequestError", "The node cannot be put there.");
  if (outcome === 2) throw __domException("NotFoundError", "The node is not a child of this node.");
}

// DOM §4.2.3 "ensure pre-insert validity": a document holds comments, one doctype and one element after it.
function __checkDocument(parent, nodes, reference, leaving) {
  if (!(parent instanceof Document)) return;
  var children = __childNodesOf(parent).filter(function (child) { return leaving.indexOf(child) === -1 && nodes.indexOf(child) === -1; });
  var place = reference ? children.indexOf(reference) : -1;
  children.splice(place === -1 ? children.length : place, 0, ...nodes);
  var types = children.map(function (child) { return child.nodeType; }).filter(function (type) { return type !== 8; });
  if (!/^(10)?,?1?$/.test(types.join())) throw __domException("HierarchyRequestError", "The document cannot hold the node there.");
}

function __insertNodes(parent, nodes, reference) {
  __checkDocument(parent, nodes, reference, []);
  nodes.forEach(__adoption.adopt);
  __nodes.pin(parent);
  nodes.forEach(function (node) { __nodes.pin(node); });
  if (__ranges.hasLive()) __checkInsertion(parent, nodes, reference);
  __noteLeaving(null, nodes);
  __ranges.inserting(parent, nodes, reference);
  __checkEdit(_insertNodes(__handleOf(parent), __handles(nodes), reference ? __handleOf(reference) : -1));
}

function __checkInsertion(parent, nodes, reference) {
  var own = nodes.filter(function (node) { return node instanceof Node; });
  __checkEdit(_checkInsertion(__handleOf(parent), __handles(own), reference ? __handleOf(reference) : -1));
}

// The first node from here on that is not going to move.
function __staying(node, moving) {
  while (node && moving.indexOf(node) !== -1) node = node.nextSibling;
  return node;
}

// MARK: - Node

Node.prototype.appendChild = function appendChild(child) {
  var nodes = __insertedNodes(child);
  __checkInsertion(this, child instanceof DocumentFragment ? [child] : nodes, null);
  __insertNodes(this, nodes, null);
  return child;
};

Node.prototype.insertBefore = function insertBefore(child, reference) {
  __needArguments(arguments, 2);
  if (reference === null || reference === undefined) return this.appendChild(child);
  var nodes = __insertedNodes(child);
  __handleOf(reference);
  __checkInsertion(this, nodes, reference);
  __insertNodes(this, nodes, __staying(reference, nodes));
  return child;
};

Node.prototype.removeChild = function removeChild(child) {
  var handle = __handleOf(child);
  if (_getParent(handle) === __handleOf(this)) __noteLeaving(null, child);
  __checkEdit(_removeChild(__handleOf(this), handle));
  return child;
};

// DOM §4.2.3 "replace"
Node.prototype.replaceChild = function replaceChild(child, old) {
  var nodes = __insertedNodes(child);
  __handleOf(old);
  __checkInsertion(this, nodes, old);
  var next = __staying(old.nextSibling, nodes);
  __checkDocument(this, nodes, next, [old]);
  if (nodes.indexOf(old) === -1) {
    __mutations.willReplace(this, old);
    this.removeChild(old);
  }
  __insertNodes(this, nodes, next);
  return old;
};

// MARK: - ParentNode

// DOM §4.2.6
var __parentMembers = {
  querySelectorAll: function querySelectorAll(selectors) {
    __handleOf(this);
    return __nodeLists.fixed(__selectIn(this, selectors));
  },

  querySelector: function querySelector(selectors) {
    __handleOf(this);
    return __selectIn(this, selectors)[0] || null;
  },

  append: function append() {
    __insertNodes(this, __nodesToInsert(arguments), null);
  },

  prepend: function prepend() {
    var nodes = __nodesToInsert(arguments);
    __insertNodes(this, nodes, __staying(this.firstChild, nodes));
  },

  replaceChildren: function replaceChildren() {
    var nodes = __nodesToInsert(arguments);
    __checkInsertion(this, nodes, null);
    __checkDocument(this, nodes, null, __childNodesOf(this));
    nodes.forEach(__adoption.adopt);
    __nodes.pin(this);
    nodes.forEach(function (node) { __nodes.pin(node); });
    __noteLeaving(this, nodes);
    __checkEdit(_replaceChildren(__handleOf(this), __handles(nodes), -1));
  },
};

Object.keys(__parentMembers).forEach(function (name) {
  __defineOn([Element, DocumentFragment], name, { writable: true, value: __parentMembers[name] });
});

// MARK: - Markup

// HTML §8.5.7
Element.prototype.insertAdjacentHTML = function insertAdjacentHTML(position, markup) {
  __needArguments(arguments, 2);
  position = String(position).toLowerCase();
  var isOutside = position === "beforebegin" || position === "afterend";
  if (!isOutside && position !== "afterbegin" && position !== "beforeend") throw __domException("SyntaxError", "'" + position + "' is not a place beside or inside an element.");
  __handleOf(this);
  var parent = isOutside ? this.parentNode : this;
  if (parent === null || parent === __document) throw __domException("NoModificationAllowedError", "There is no element around this one.");
  var context = parent instanceof Element ? parent : this;
  var fragment = __nodes.get(_parseMarkup(__handleOf(context), String(markup), false));
  parent.insertBefore(fragment, position === "beforebegin" ? this : position === "afterbegin" ? this.firstChild : position === "afterend" ? this.nextSibling : null);
  __defineIDs();
};

// MARK: - ChildNode

// DOM §4.2.8
var __childMembers = {
  before: function before() {
    var parent = this.parentNode;
    if (!parent) return;
    var nodes = __nodesToInsert(arguments);
    __insertNodes(parent, nodes, __staying(this, nodes));
  },

  after: function after() {
    var parent = this.parentNode;
    if (!parent) return;
    var nodes = __nodesToInsert(arguments);
    __insertNodes(parent, nodes, __staying(this.nextSibling, nodes));
  },

  replaceWith: function replaceWith() {
    var parent = this.parentNode;
    if (!parent) return;
    var nodes = __nodesToInsert(arguments);
    __checkInsertion(parent, nodes, null);
    var next = __staying(this.nextSibling, nodes);
    __checkDocument(parent, nodes, next, [this]);
    if (nodes.indexOf(this) === -1) {
      __mutations.willReplace(parent, this);
      parent.removeChild(this);
    }
    __insertNodes(parent, nodes, next);
  },

  remove: function remove() {
    var parent = this.parentNode;
    if (parent) parent.removeChild(this);
  },
};

Object.keys(__childMembers).forEach(function (name) {
  __defineOn([Element, CharacterData, DocumentType], name, { writable: true, value: __childMembers[name] });
});
