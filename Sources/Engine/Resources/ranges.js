// MARK: - Boundary points

// DOM §5
var __ranges = (function () {
  var states = new WeakMap();
  var live = new Set();

  function stateOf(range) {
    var found = Object(range) === range && states.get(range);
    if (!found) throw new TypeError("Not a range");
    return found;
  }

  function childHandles(parent) {
    return parent === __document ? [_documentElement()] : _childNodes(__handleOf(parent));
  }

  function indexOf(node) {
    var index = childHandles(node.parentNode).indexOf(__handleOf(node));
    if (index === -1) throw __domException("NotSupportedError", "Saka does not list the doctype of the page as a child yet.");
    return index;
  }

  // DOM §4.2 "length"
  function lengthOf(node) {
    if (node instanceof DocumentType) return 0;
    return node instanceof CharacterData ? _getData(__handleOf(node)).length : childHandles(node).length;
  }

  // DOM §5.6 "set the start or end"
  function pointAt(node, offset) {
    if (!(node instanceof Node)) throw new TypeError("Not a node of this page");
    if (node instanceof Attr) throw __domException("NotSupportedError", "Saka cannot put a range into an attribute yet.");
    if (node instanceof DocumentType) throw __domException("InvalidNodeTypeError", "A doctype cannot hold a range.");
    if (offset > lengthOf(node)) throw __domException("IndexSizeError", "There is no such place in the node.");
    return { node: node, offset: offset };
  }

  function pointBeside(node, distance) {
    if (!(node instanceof Node)) throw new TypeError("Not a node of this page");
    var parent = node.parentNode;
    if (!parent) throw __domException("InvalidNodeTypeError", "The node has no parent.");
    return { node: parent, offset: indexOf(node) + distance };
  }

  // DOM §5.2 "position"
  function compare(a, b) {
    if (a.node === b.node) return Math.sign(a.offset - b.offset);
    var place = a.node.compareDocumentPosition(b.node);
    if (place & Node.DOCUMENT_POSITION_CONTAINS) return -compare(b, a);
    if (place & Node.DOCUMENT_POSITION_CONTAINED_BY) return indexOf(childHolding(a.node, b.node)) < a.offset ? 1 : -1;
    return place & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1;
  }

  function childHolding(parent, node) {
    while (node.parentNode !== parent) node = node.parentNode;
    return node;
  }

  function around(node) {
    var found = new Set();
    for (; node; node = node.parentNode) found.add(node);
    return found;
  }

  // MARK: - Moving live ranges

  function eachLive(visit) {
    live.forEach(function (reference) {
      var range = reference.deref();
      if (range) visit(states.get(range));
      else live.delete(reference);
    });
  }

  function movePoints(move) {
    eachLive(function (own) {
      own.start = move(own.start) || own.start;
      own.end = move(own.end) || own.end;
    });
  }

  // DOM §5.6 "live range pre-remove steps". The nodes leave one after another.
  function leaving(nodes) {
    var points = [], lists = new Map();
    eachLive(function (own) {
      points.push({ own: own, side: "start", around: around(own.start.node) }, { own: own, side: "end", around: around(own.end.node) });
    });
    nodes.forEach(function (node) {
      var parent = node.parentNode;
      if (!lists.has(parent)) lists.set(parent, childHandles(parent));
      var list = lists.get(parent), index = list.indexOf(__handleOf(node));
      if (index === -1) return;
      points.forEach(function (point) {
        var place = point.own[point.side];
        if (point.around.has(node)) {
          point.own[point.side] = { node: parent, offset: index };
          point.around = around(parent);
        } else if (place.node === parent && place.offset > index) {
          point.own[point.side] = { node: parent, offset: place.offset - 1 };
        }
      });
      list.splice(index, 1);
    });
  }

  return {
    stateOf: stateOf, lengthOf: lengthOf, indexOf: indexOf, pointAt: pointAt, pointBeside: pointBeside, compare: compare, childHolding: childHolding, around: around, leaving: leaving,

    hold: function (range, start, end) { states.set(range, { start: start, end: end }); },

    follow: function (range) { live.add(new WeakRef(range)); },

    hasLive: function () { return live.size > 0; },

    children: function (node) { return childHandles(node).map(__nodes.get); },

    rootOf: function (own) { return own.start.node.getRootNode(); },

    isCollapsed: function (own) { return own.start.node === own.end.node && own.start.offset === own.end.offset; },

    // DOM §5.6 "get the common ancestor"
    commonAncestor: function (own) {
      var node = own.start.node, holders = around(own.end.node);
      while (!holders.has(node)) node = node.parentNode;
      return node;
    },

    // Every node that begins between the two ends, in tree order.
    eachBetween: function (own, visit) {
      var root = own.start.node.getRootNode(), start = own.start, end = own.end;
      function from(point) {
        if (point.node instanceof CharacterData) return point.node;
        var handles = childHandles(point.node);
        return point.offset < handles.length ? __nodes.get(handles[point.offset]) : __followingNode(point.node, root, true);
      }
      var stop = end.node instanceof CharacterData ? __followingNode(end.node, root, true) : from(end);
      for (var node = from(start), skipsInside; node && node !== stop; node = __followingNode(node, root, skipsInside)) skipsInside = visit(node);
    },

    // DOM §4.2.3 "insert"
    inserting: function (parent, nodes, reference) {
      if (live.size === 0 || !reference) return;
      var moving = new Set(__handles(nodes));
      var index = childHandles(parent).filter(function (handle) { return !moving.has(handle); }).indexOf(__handleOf(reference));
      movePoints(function (point) {
        if (point.node === parent && point.offset > index) return { node: parent, offset: point.offset + nodes.length };
      });
    },

    // DOM §4.10 "replace data"
    replacing: function (node, offset, count, added) {
      if (live.size === 0) return;
      movePoints(function (point) {
        if (point.node !== node || point.offset <= offset) return null;
        return { node: node, offset: point.offset <= offset + count ? offset : point.offset + added - count };
      });
    },

    // DOM §4.4 "normalize()": a text goes into the one before it.
    joining: function (node, length, joined) {
      if (live.size === 0) return;
      var parent = joined.parentNode, index = indexOf(joined);
      movePoints(function (point) {
        if (point.node === joined) return { node: node, offset: point.offset + length };
        if (point.node === parent && point.offset === index) return { node: node, offset: length };
      });
    },

    // DOM §4.11 "split"
    splitting: function (node, offset, made) {
      if (live.size === 0) return;
      var parent = node.parentNode, next = indexOf(node) + 1;
      movePoints(function (point) {
        if (point.node === node && point.offset > offset) return { node: made, offset: point.offset - offset };
        if (point.node === parent && point.offset === next) return { node: parent, offset: next + 1 };
      });
    },
  };
})();

// MARK: - AbstractRange

// DOM §5.3
__exposeClass(class AbstractRange {
  constructor() {
    if (new.target === AbstractRange) throw new TypeError("Illegal constructor");
  }

  get startContainer() { return __ranges.stateOf(this).start.node; }
  get startOffset() { return __ranges.stateOf(this).start.offset; }
  get endContainer() { return __ranges.stateOf(this).end.node; }
  get endOffset() { return __ranges.stateOf(this).end.offset; }
  get collapsed() { return __ranges.isCollapsed(__ranges.stateOf(this)); }
  get [Symbol.toStringTag]() { return "AbstractRange"; }
});

// MARK: - StaticRange

// DOM §5.5
__exposeClass(class StaticRange extends AbstractRange {
  constructor(init) {
    super();
    __needArguments(arguments, 1);
    var points = ["start", "end"].map(function (side) {
      var node = init[side + "Container"], offset = init[side + "Offset"];
      if (!(node instanceof Node) || offset === undefined) throw new TypeError("A range needs two nodes and two offsets");
      if (node instanceof DocumentType || node instanceof Attr) throw __domException("InvalidNodeTypeError", "The node cannot hold a range.");
      return { node: node, offset: offset >>> 0 };
    });
    __ranges.hold(this, points[0], points[1]);
  }

  get [Symbol.toStringTag]() { return "StaticRange"; }
});

// MARK: - Range

// DOM §5.6
__exposeClass(class Range extends AbstractRange {
  constructor() {
    super();
    var start = { node: __document, offset: 0 };
    __ranges.hold(this, start, start);
    __ranges.follow(this);
  }

  get commonAncestorContainer() { return __ranges.commonAncestor(__ranges.stateOf(this)); }

  setStart(node, offset) {
    __needArguments(arguments, 2);
    __setRangeStart(__ranges.stateOf(this), __ranges.pointAt(node, offset >>> 0));
  }

  setEnd(node, offset) {
    __needArguments(arguments, 2);
    __setRangeEnd(__ranges.stateOf(this), __ranges.pointAt(node, offset >>> 0));
  }

  setStartBefore(node) { __setRangeStart(__ranges.stateOf(this), __ranges.pointBeside(node, 0)); }
  setStartAfter(node) { __setRangeStart(__ranges.stateOf(this), __ranges.pointBeside(node, 1)); }
  setEndBefore(node) { __setRangeEnd(__ranges.stateOf(this), __ranges.pointBeside(node, 0)); }
  setEndAfter(node) { __setRangeEnd(__ranges.stateOf(this), __ranges.pointBeside(node, 1)); }

  collapse(toStart) {
    var own = __ranges.stateOf(this);
    if (toStart) own.end = own.start;
    else own.start = own.end;
  }

  selectNode(node) {
    var own = __ranges.stateOf(this), start = __ranges.pointBeside(node, 0);
    own.start = start;
    own.end = { node: start.node, offset: start.offset + 1 };
  }

  selectNodeContents(node) {
    var own = __ranges.stateOf(this), start = __ranges.pointAt(node, 0);
    own.start = start;
    own.end = { node: node, offset: __ranges.lengthOf(node) };
  }

  compareBoundaryPoints(how, source) {
    var own = __ranges.stateOf(this);
    __needArguments(arguments, 2);
    var other = __ranges.stateOf(source);
    how = how & 0xffff;
    if (how > 3) throw __domException("NotSupportedError", "There is no such comparison.");
    if (__ranges.rootOf(own) !== __ranges.rootOf(other)) throw __domException("WrongDocumentError", "The ranges are in different trees.");
    return __ranges.compare(how === Range.START_TO_START || how === Range.END_TO_START ? own.start : own.end, how === Range.START_TO_START || how === Range.START_TO_END ? other.start : other.end);
  }

  cloneRange() {
    var own = __ranges.stateOf(this), copy = new Range();
    __ranges.hold(copy, own.start, own.end);
    return copy;
  }

  detach() { __ranges.stateOf(this); }

  comparePoint(node, offset) {
    var own = __ranges.stateOf(this);
    __needArguments(arguments, 2);
    if (!(node instanceof Node)) throw new TypeError("Not a node of this page");
    if (node.getRootNode() !== __ranges.rootOf(own)) throw __domException("WrongDocumentError", "The node is in another tree.");
    var point = __ranges.pointAt(node, offset >>> 0);
    if (__ranges.compare(point, own.start) < 0) return -1;
    return __ranges.compare(point, own.end) > 0 ? 1 : 0;
  }

  isPointInRange(node, offset) {
    var own = __ranges.stateOf(this);
    __needArguments(arguments, 2);
    if (!(node instanceof Node)) throw new TypeError("Not a node of this page");
    return node.getRootNode() === __ranges.rootOf(own) && this.comparePoint(node, offset) === 0;
  }

  intersectsNode(node) {
    var own = __ranges.stateOf(this);
    if (!(node instanceof Node)) throw new TypeError("Not a node of this page");
    if (node.getRootNode() !== __ranges.rootOf(own)) return false;
    if (!node.parentNode) return true;
    return __ranges.compare(__ranges.pointBeside(node, 0), own.end) < 0 && __ranges.compare(__ranges.pointBeside(node, 1), own.start) > 0;
  }

  toString() {
    var own = __ranges.stateOf(this), text = "";
    __ranges.eachBetween(own, function (node) {
      if (node instanceof Text) text += _getData(__handleOf(node)).slice(node === own.start.node ? own.start.offset : 0, node === own.end.node ? own.end.offset : undefined);
    });
    return text;
  }

  get [Symbol.toStringTag]() { return "Range"; }
});

["START_TO_START", "START_TO_END", "END_TO_END", "END_TO_START"].forEach(function (name, value) {
  [Range, Range.prototype].forEach(function (object) { Object.defineProperty(object, name, { enumerable: true, value: value }); });
});

function __setRangeStart(own, point) {
  if (point.node.getRootNode() !== __ranges.rootOf(own) || __ranges.compare(point, own.end) > 0) own.end = point;
  own.start = point;
}

function __setRangeEnd(own, point) {
  if (point.node.getRootNode() !== __ranges.rootOf(own) || __ranges.compare(point, own.start) < 0) own.start = point;
  own.end = point;
}

// MARK: - Document

// DOM §4.5
__defineOn([Document], "createRange", {
  writable: true,
  value: function createRange() {
    __needDocument(this);
    var range = new Range(), start = { node: this, offset: 0 };
    __ranges.hold(range, start, start);
    return range;
  },
});
