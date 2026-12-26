// MARK: - Node

function Node() {
  throw new TypeError("Illegal constructor");
}

// MARK: - Node objects

var __nodes = (function () {
  var smallestLimit = 256;
  var limit = smallestLimit;
  var isScheduled = false;
  var references = new Map();
  var pinned = new Map();
  var trees = new WeakMap();

  function make(handle, kind) {
    var node = Object.create(__prototypeOfKind(kind), { handle: { value: handle } });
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
      var removed = new Map();
      nodes.forEach(function (node, index) {
        if (roots[index] === page) {
          trees.delete(node);
          pinned.set(node.handle, node);
          return;
        }
        if (!removed.has(roots[index])) removed.set(roots[index], new Set());
        trees.set(node, removed.get(roots[index]).add(node));
        pinned.delete(node.handle);
      });
      limit = Math.max(smallestLimit, nodes.length * 2);
      return Array.from(removed.keys());
    },
  };
})();

function __nodeOrNull(handle) {
  return handle === -1 ? null : __nodes.get(handle);
}
