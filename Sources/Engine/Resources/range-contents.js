// MARK: - Taking contents

// DOM §5.6 "extract" and "clone the contents"
function __takeContents(own, isMoving) {
  var start = own.start, end = own.end;
  var fragment = (start.node instanceof Document ? start.node : start.node.ownerDocument).createDocumentFragment();
  if (__ranges.isCollapsed(own)) return fragment;
  if (start.node === end.node && start.node instanceof CharacterData) {
    fragment.appendChild(__takeText(start.node, start.offset, end.offset - start.offset, isMoving));
    return fragment;
  }

  var common = __ranges.commonAncestor(own), children = __ranges.children(common);
  var first = start.node === common ? null : __ranges.childHolding(common, start.node);
  var last = end.node === common ? null : __ranges.childHolding(common, end.node);
  var from = first ? children.indexOf(first) + 1 : start.offset;
  var whole = children.slice(from, last ? children.indexOf(last) : end.offset);
  if (whole.some(function (node) { return node instanceof DocumentType; })) throw __domException("HierarchyRequestError", "A doctype cannot be put into a fragment.");

  function take(node) { return isMoving ? node : node.cloneNode(true); }
  if (first) fragment.appendChild(__takeSide(start, first, take, isMoving, true));
  whole.forEach(function (node) { fragment.appendChild(take(node)); });
  if (last) fragment.appendChild(__takeSide(end, last, take, isMoving, false));
  if (isMoving) own.start = own.end = first ? { node: common, offset: from } : start;
  return fragment;
}

// The part of a child that is only partly in the range, from the inside out.
function __takeSide(point, child, take, isMoving, isStart) {
  function shell(node, items) {
    var copy = node.cloneNode(false);
    items.forEach(function (item) { copy.appendChild(item); });
    return copy;
  }
  var node = point.node, piece;
  if (node instanceof CharacterData) {
    piece = isStart ? __takeText(node, point.offset, Infinity, isMoving) : __takeText(node, 0, point.offset, isMoving);
  } else {
    var inside = __ranges.children(node);
    piece = shell(node, (isStart ? inside.slice(point.offset) : inside.slice(0, point.offset)).map(take));
  }
  for (; node !== child; node = node.parentNode) {
    var beside = __ranges.children(node.parentNode), index = beside.indexOf(node);
    piece = shell(node.parentNode, isStart ? [piece].concat(beside.slice(index + 1).map(take)) : beside.slice(0, index).map(take).concat(piece));
  }
  return piece;
}

// DOM §5.6 "clone part of a CharacterData node"
function __takeText(node, offset, count, isMoving) {
  var copy = node.cloneNode(false);
  copy.data = _getData(__handleOf(node)).slice(offset, offset + count);
  if (isMoving) __replaceData(node, offset, count, "");
  return copy;
}

(function () {
  // DOM §5.6 "deleteContents()"
  function deleteContents(own) {
    var start = own.start, end = own.end;
    if (__ranges.isCollapsed(own)) return;
    if (start.node === end.node && start.node instanceof CharacterData) return __replaceData(start.node, start.offset, end.offset - start.offset, "");
    var whole = [], holders = __ranges.around(end.node);
    __ranges.eachBetween(own, function (node) {
      if (node instanceof CharacterData && node === start.node || holders.has(node)) return false;
      whole.push(node);
      return true;
    });
    var common = __ranges.commonAncestor(own);
    own.start = own.end = start.node === common ? start : { node: common, offset: __ranges.indexOf(__ranges.childHolding(common, start.node)) + 1 };
    if (start.node instanceof CharacterData) __replaceData(start.node, start.offset, Infinity, "");
    whole.forEach(function (node) { node.parentNode.removeChild(node); });
    if (end.node instanceof CharacterData) __replaceData(end.node, 0, end.offset, "");
  }

  // DOM §5.6 "insert"
  function insertNode(own, node) {
    var start = own.start, inText = start.node instanceof Text;
    if (node instanceof Document) throw __domException("HierarchyRequestError", "A document cannot be put into another node.");
    var nodes = __insertedNodes(node);
    if (start.node instanceof Comment || inText && !start.node.parentNode || start.node === node) throw __domException("HierarchyRequestError", "The node cannot be put there.");
    var reference = inText ? start.node : __ranges.children(start.node)[start.offset] || null;
    var parent = reference ? reference.parentNode : start.node;
    __checkInsertion(parent, node instanceof DocumentFragment ? [node] : nodes, reference);
    __checkDocument(parent, nodes, reference, []);
    if (inText) reference = start.node.splitText(start.offset);
    if (node === reference) reference = reference.nextSibling;
    if (node.parentNode) node.parentNode.removeChild(node);
    var place = (reference ? __ranges.indexOf(reference) : __ranges.lengthOf(parent)) + nodes.length;
    parent.insertBefore(node, reference);
    if (__ranges.isCollapsed(own)) own.end = { node: parent, offset: place };
  }

  // DOM §5.6 "partially contained"
  function cutsAnElement(own) {
    var common = __ranges.commonAncestor(own);
    return [own.start.node, own.end.node].some(function (node) {
      return node !== common && !(node instanceof Text && node.parentNode === common);
    });
  }

  // HTML §8.5.8
  function contextOf(node) {
    var element = node instanceof Element ? node : node instanceof CharacterData ? node.parentElement : null;
    return element && !(element instanceof HTMLHtmlElement) ? element : __document.createElement("body");
  }

  // MARK: - Rectangles

  // CSSOM View §9: the elements that are fully inside, without those in them, and every text.
  function rectsOf(own) {
    var rects = [], isInside = false, afterOuter = null, isCollapsed = __ranges.isCollapsed(own);
    var root = __ranges.rootOf(own), holders = __ranges.around(own.end.node);
    __ranges.eachBetween(own, function (node) {
      if (node === afterOuter) isInside = false;
      if (node instanceof Text) {
        var from = node === own.start.node ? own.start.offset : 0;
        var to = node === own.end.node ? own.end.offset : _getData(__handleOf(node)).length;
        if (from < to || isCollapsed) rects = rects.concat(__rectsFrom(_textRects(__handleOf(node), from, to)));
      } else if (node instanceof Element && !holders.has(node) && !isInside) {
        isInside = true;
        afterOuter = __followingNode(node, root, true);
        rects = rects.concat(__rectsFrom(_clientRects(__handleOf(node))));
      }
      return false;
    });
    return rects;
  }

  function boundsOf(rects) {
    var sized = rects.filter(function (rect) { return rect.width > 0 && rect.height > 0; });
    if (sized.length === 0) return rects[0] || new __DOMRect(0, 0, 0, 0);
    function edge(pick, name) { return pick.apply(null, sized.map(function (rect) { return rect[name]; })); }
    var left = edge(Math.min, "left"), top = edge(Math.min, "top");
    return new __DOMRect(left, top, edge(Math.max, "right") - left, edge(Math.max, "bottom") - top);
  }

  // MARK: - Range members

  var members = {
    deleteContents() { deleteContents(__ranges.stateOf(this)); },
    extractContents() { return __takeContents(__ranges.stateOf(this), true); },
    cloneContents() { return __takeContents(__ranges.stateOf(this), false); },

    insertNode(node) {
      __needArguments(arguments, 1);
      insertNode(__ranges.stateOf(this), node);
    },

    surroundContents(parent) {
      var own = __ranges.stateOf(this);
      __needArguments(arguments, 1);
      if (!(parent instanceof Node)) throw new TypeError("Not a node of this page");
      if (cutsAnElement(own)) throw __domException("InvalidStateError", "The range cuts through an element.");
      if (parent instanceof Document || parent instanceof DocumentType || parent instanceof DocumentFragment) throw __domException("InvalidNodeTypeError", "The node cannot stand around others.");
      var fragment = __takeContents(own, true);
      if (parent.firstChild) parent.replaceChildren();
      insertNode(own, parent);
      parent.appendChild(fragment);
      this.selectNode(parent);
    },

    createContextualFragment(markup) {
      var own = __ranges.stateOf(this);
      __needArguments(arguments, 1);
      return __nodes.get(_parseMarkup(__handleOf(contextOf(own.start.node)), String(markup), true));
    },

    getClientRects() { return __rectLists.make(rectsOf(__ranges.stateOf(this))); },
    getBoundingClientRect() { return boundsOf(rectsOf(__ranges.stateOf(this))); },
  };
  Object.keys(members).forEach(function (name) { __defineOn([Range], name, { writable: true, value: members[name] }); });
})();
