// MARK: - Node

function Node() {
  throw new TypeError("Illegal constructor");
}

__exposeClass(Node);

// MARK: - Node numbers

var __identity = (function () {
  class Given {
    constructor(object) { return object; }
  }

  return class Identity extends Given {
    #handle;

    constructor(node, handle) {
      super(node);
      this.#handle = handle;
    }

    static give(node, handle) {
      if (#handle in node) node.#handle = handle;
      else new Identity(node, handle);
    }

    static take(node) { node.#handle = undefined; }

    static of(node) {
      return typeof node === "object" && node !== null && #handle in node ? node.#handle : undefined;
    }
  };
})();

function __handleOf(node) {
  var handle = __identity.of(node);
  if (handle !== undefined) return handle;
  if (__adoption.ownerOf(node)) throw __domException("NotFoundError", "The node is in another document.");
  throw new TypeError("The argument is not a Node");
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
    var node = Object.create(__prototypeOfKind(kind));
    if (kind === "#document") Object.defineProperty(node, "location", noLocation);
    return hold(node, handle);
  }

  // HTML §7.2.4 and Web IDL §3.3.10: a document that is not shown has no location, so none can take a new address.
  var noLocation = {
    enumerable: true,
    get: function () { return null; },
    set: function () { throw new TypeError("The document has no location"); },
  };

  function hold(node, handle) {
    __identity.give(node, handle);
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

    has: function (node) { return __identity.of(node) !== undefined; },

    release: function (handle) {
      var reference = references.get(handle), node = reference && reference.deref();
      references.delete(handle);
      pinned.delete(handle);
      if (node) __identity.take(node);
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
        pinned.set(__handleOf(member), member);
      });
    },

    sweep: function () {
      isScheduled = false;
      var nodes = living();
      var roots = _treeRoots(nodes.map(__handleOf));
      var page = _documentElement();
      var loading = new Set(_loadingImages());
      var removed = new Map();
      nodes.forEach(function (node, index) {
        if (roots[index] === page) {
          trees.delete(node);
          pinned.set(__handleOf(node), node);
          return;
        }
        if (!removed.has(roots[index])) removed.set(roots[index], new Set());
        trees.set(node, removed.get(roots[index]).add(node));
        // HTML §4.8.4.3.5: the document holds an image that is loading.
        if (loading.has(__handleOf(node))) pinned.set(__handleOf(node), node);
        else pinned.delete(__handleOf(node));
      });
      limit = Math.max(smallestLimit, nodes.length * 2);
      return Array.from(removed.keys());
    },
  };
})();

function __nodeOrNull(handle) {
  return handle === -1 ? null : __nodes.get(handle);
}
