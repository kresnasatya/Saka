// MARK: - NodeFilter

// DOM §6.3
var NodeFilter = (function () {
  var constants = {
    FILTER_ACCEPT: 1, FILTER_REJECT: 2, FILTER_SKIP: 3, SHOW_ALL: 0xFFFFFFFF, SHOW_ELEMENT: 1, SHOW_ATTRIBUTE: 2, SHOW_TEXT: 4, SHOW_CDATA_SECTION: 8, SHOW_ENTITY_REFERENCE: 16,
    SHOW_ENTITY: 32, SHOW_PROCESSING_INSTRUCTION: 64, SHOW_COMMENT: 128, SHOW_DOCUMENT: 256, SHOW_DOCUMENT_TYPE: 512, SHOW_DOCUMENT_FRAGMENT: 1024, SHOW_NOTATION: 2048,
  };
  function NodeFilter() {
    throw new TypeError("Illegal constructor");
  }
  Object.keys(constants).forEach(function (name) { Object.defineProperty(NodeFilter, name, { enumerable: true, value: constants[name] }); });
  return NodeFilter;
})();
__exposeClass(NodeFilter);

// MARK: - Moving in a tree

function __followingNode(node, root, skipsInside) {
  if (!skipsInside && node.firstChild) return node.firstChild;
  for (; node && node !== root; node = node.parentNode) if (node.nextSibling) return node.nextSibling;
  return null;
}

function __lastInside(node) {
  while (node.lastChild) node = node.lastChild;
  return node;
}

function __precedingNode(node, root) {
  if (node === root) return null;
  return node.previousSibling ? __lastInside(node.previousSibling) : node.parentNode;
}

// MARK: - Traversers

var __traversers = (function () {
  var states = new WeakMap();
  var iterators = new Set();

  function state(traverser) {
    var found = states.get(traverser);
    if (!found) throw new TypeError("Not a NodeIterator or TreeWalker");
    return found;
  }

  // DOM §6.1 "adjust a node pointer"
  function adjust(pointer, root, leaving, previous) {
    if (!leaving.contains(pointer.node) || leaving.contains(root)) return pointer;
    if (pointer.isBefore) {
      var next = __followingNode(leaving, root, true);
      if (next) return { node: next, isBefore: true };
    }
    return { node: previous ? __lastInside(previous) : leaving.parentNode, isBefore: false };
  }

  return {
    state: state,

    make: function (constructor, root, whatToShow, filter) {
      if (!(root instanceof Node)) throw new TypeError("The root must be a node");
      if (filter !== null && filter !== undefined && Object(filter) !== filter) throw new TypeError("The filter must be a function or an object");
      var traverser = Object.create(constructor.prototype);
      states.set(traverser, {
        root: root, whatToShow: whatToShow === undefined ? NodeFilter.SHOW_ALL : whatToShow >>> 0, filter: filter || null, isActive: false,
        current: root, pointer: { node: root, isBefore: true }, candidate: null,
      });
      if (traverser instanceof NodeIterator) iterators.add(new WeakRef(traverser));
      return traverser;
    },

    // DOM §6 "filter"
    filter: function (own, node) {
      if (own.isActive) throw __domException("InvalidStateError", "The filter is running already.");
      if (!(own.whatToShow >>> (node.nodeType - 1) & 1)) return NodeFilter.FILTER_SKIP;
      if (!own.filter) return NodeFilter.FILTER_ACCEPT;
      own.isActive = true;
      try {
        return Number(typeof own.filter === "function" ? own.filter(node) : own.filter.acceptNode(node));
      } finally {
        own.isActive = false;
      }
    },

    // DOM §6.1 "NodeIterator pre-remove steps". The nodes leave one after another, so those before a node are gone already.
    leaving: function (nodes) {
      iterators.forEach(function (reference) {
        var iterator = reference.deref();
        if (!iterator) return iterators.delete(reference);
        var own = states.get(iterator);
        nodes.forEach(function (node, index) {
          var previous = node.previousSibling;
          while (previous && nodes.lastIndexOf(previous, index) !== -1) previous = previous.previousSibling;
          own.pointer = adjust(own.pointer, own.root, node, previous);
          if (own.candidate) own.candidate = adjust(own.candidate, own.root, node, previous);
        });
      });
    },

    hasIterators: function () { return iterators.size > 0; },
  };
})();

function __noteLeaving(parent, moving) {
  if (!__traversers.hasIterators() && !__ranges.hasLive()) return;
  var nodes = (parent ? __childNodesOf(parent) : []).concat(moving || []).filter(function (node) { return node.parentNode; });
  __traversers.leaving(nodes);
  __ranges.leaving(nodes);
}

function __defineTraverser(constructor, getters) {
  Object.keys(getters).forEach(function (name) {
    Object.defineProperty(constructor.prototype, name, {
      configurable: true, enumerable: true, get: function () { return getters[name](__traversers.state(this)); },
    });
  });
  Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: constructor.name });
}

var __traverserGetters = {
  root: function (own) { return own.root; }, whatToShow: function (own) { return own.whatToShow; }, filter: function (own) { return own.filter; },
};

// MARK: - NodeIterator

// DOM §6.1
__exposeClass(class NodeIterator {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  nextNode() { return __iterate(__traversers.state(this), false); }
  previousNode() { return __iterate(__traversers.state(this), true); }
  detach() {}
});

__defineTraverser(NodeIterator, Object.assign({
  referenceNode: function (own) { return own.pointer.node; }, pointerBeforeReferenceNode: function (own) { return own.pointer.isBefore; },
}, __traverserGetters));

// DOM §6.1 "traverse"
function __iterate(own, isBackwards) {
  own.candidate = own.pointer;
  try {
    for (;;) {
      var node = own.candidate.node;
      if (own.candidate.isBefore === isBackwards) node = isBackwards ? __precedingNode(node, own.root) : __followingNode(node, own.root);
      if (!node) return null;
      own.candidate = { node: node, isBefore: isBackwards };
      if (__traversers.filter(own, node) === NodeFilter.FILTER_ACCEPT) {
        own.pointer = own.candidate;
        return node;
      }
    }
  } finally {
    own.candidate = null;
  }
}

// MARK: - TreeWalker

// DOM §6.2
__exposeClass(class TreeWalker {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  parentNode() {
    var own = __traversers.state(this), node = own.current;
    while (node && node !== own.root) {
      node = node.parentNode;
      if (node && __accepts(own, node)) return own.current = node;
    }
    return null;
  }

  firstChild() { return __walkChildren(__traversers.state(this), "firstChild", "nextSibling"); }
  lastChild() { return __walkChildren(__traversers.state(this), "lastChild", "previousSibling"); }
  nextSibling() { return __walkSiblings(__traversers.state(this), "nextSibling", "firstChild"); }
  previousSibling() { return __walkSiblings(__traversers.state(this), "previousSibling", "lastChild"); }

  previousNode() {
    var own = __traversers.state(this), node = own.current;
    while (node !== own.root) {
      for (var sibling = node.previousSibling; sibling; sibling = node.previousSibling) {
        node = sibling;
        var result = __traversers.filter(own, node);
        while (result !== NodeFilter.FILTER_REJECT && node.lastChild) {
          node = node.lastChild;
          result = __traversers.filter(own, node);
        }
        if (result === NodeFilter.FILTER_ACCEPT) return own.current = node;
      }
      if (node === own.root || !node.parentNode) return null;
      node = node.parentNode;
      if (__accepts(own, node)) return own.current = node;
    }
    return null;
  }

  nextNode() {
    var own = __traversers.state(this), node = own.current, result = NodeFilter.FILTER_ACCEPT;
    for (;;) {
      while (result !== NodeFilter.FILTER_REJECT && node.firstChild) {
        node = node.firstChild;
        result = __traversers.filter(own, node);
        if (result === NodeFilter.FILTER_ACCEPT) return own.current = node;
      }
      node = __followingNode(node, own.root, true);
      if (!node) return null;
      result = __traversers.filter(own, node);
      if (result === NodeFilter.FILTER_ACCEPT) return own.current = node;
    }
  }
});

__defineTraverser(TreeWalker, __traverserGetters);

Object.defineProperty(TreeWalker.prototype, "currentNode", {
  configurable: true,
  enumerable: true,
  get: function () { return __traversers.state(this).current; },
  set: function (node) {
    if (!(node instanceof Node)) throw new TypeError("Not a node");
    __traversers.state(this).current = node;
  },
});

function __accepts(own, node) {
  return __traversers.filter(own, node) === NodeFilter.FILTER_ACCEPT;
}

// DOM §6.2 "traverse children"
function __walkChildren(own, child, sibling) {
  var node = own.current[child];
  while (node) {
    var result = __traversers.filter(own, node);
    if (result === NodeFilter.FILTER_ACCEPT) return own.current = node;
    if (result === NodeFilter.FILTER_SKIP && node[child]) {
      node = node[child];
      continue;
    }
    while (!node[sibling]) {
      node = node.parentNode;
      if (!node || node === own.root || node === own.current) return null;
    }
    node = node[sibling];
  }
  return null;
}

// DOM §6.2 "traverse siblings"
function __walkSiblings(own, sibling, child) {
  var node = own.current;
  if (node === own.root) return null;
  for (;;) {
    var next = node[sibling];
    while (next) {
      node = next;
      var result = __traversers.filter(own, node);
      if (result === NodeFilter.FILTER_ACCEPT) return own.current = node;
      next = node[child];
      if (result === NodeFilter.FILTER_REJECT || !next) next = node[sibling];
    }
    node = node.parentNode;
    if (!node || node === own.root || __accepts(own, node)) return null;
  }
}

// MARK: - Document

// DOM §4.5
[["createNodeIterator", NodeIterator], ["createTreeWalker", TreeWalker]].forEach(function (pair) {
  __defineOn([Document], pair[0], {
    writable: true,
    value: function (root, whatToShow, filter) {
      __needDocument(this);
      __needArguments(arguments, 1);
      return __traversers.make(pair[1], root, whatToShow, filter);
    },
  });
});
