// MARK: - Node

function Node() {
  throw new TypeError("Illegal constructor");
}

__exposeClass(Node);

// MARK: - Node objects

var __nodes = (function () {
  var smallestLimit = 256;
  var limit = smallestLimit;
  var isScheduled = false;
  var references = new Map();
  var pinned = new Map();
  var trees = new WeakMap();

  function make(handle, kind) {
    return hold(Object.create(__prototypeOfKind(kind)), handle);
  }

  function hold(node, handle) {
    Object.defineProperty(node, "handle", { value: handle, configurable: true });
    references.set(handle, new WeakRef(node));
    pinned.set(handle, node);
    if (references.size > limit && !isScheduled) {
      isScheduled = true;
      _scheduleNodeSweep();
    }
    return node;
  }

  function living() {
    var found = [];
    references.forEach(function (reference, handle) {
      var node = reference.deref();
      if (node) found.push(node);
      else references.delete(handle);
    });
    return found;
  }

  return {
    get: function (handle) {
      var reference = references.get(handle);
      return reference && reference.deref() || make(handle, _nodeKind(handle));
    },

    add: make,

    known: function (handle) {
      var reference = references.get(handle);
      return reference && reference.deref();
    },

    has: function (node) {
      if (Object(node) !== node || !Object.prototype.hasOwnProperty.call(node, "handle")) return false;
      var reference = references.get(node.handle);
      return reference !== undefined && reference.deref() === node;
    },

    release: function (handle) {
      var reference = references.get(handle), node = reference && reference.deref();
      references.delete(handle);
      pinned.delete(handle);
      return node;
    },

    receive: function (node, handle, prototype) {
      Object.setPrototypeOf(node, prototype);
      hold(node, handle);
    },

    pin: function (node) {
      var tree = trees.get(node);
      if (!tree) return;
      tree.forEach(function (member) {
        trees.delete(member);
        pinned.set(member.handle, member);
      });
    },

    sweep: function () {
      isScheduled = false;
      var nodes = living();
      var roots = _treeRoots(nodes.map(function (node) { return node.handle; }));
      var page = _documentElement();
      var loading = new Set(_loadingImages());
      var removed = new Map();
      nodes.forEach(function (node, index) {
        if (roots[index] === page) {
          trees.delete(node);
          pinned.set(node.handle, node);
          return;
        }
        if (!removed.has(roots[index])) removed.set(roots[index], new Set());
        trees.set(node, removed.get(roots[index]).add(node));
        // HTML §4.8.4.3.5: the document holds an image that is loading.
        if (loading.has(node.handle)) pinned.set(node.handle, node);
        else pinned.delete(node.handle);
      });
      limit = Math.max(smallestLimit, nodes.length * 2);
      return Array.from(removed.keys());
    },
  };
})();

function __nodeOrNull(handle) {
  return handle === -1 ? null : __nodes.get(handle);
}
