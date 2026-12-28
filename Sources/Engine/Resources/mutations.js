// MARK: - Recording changes

// DOM §4.3.2. Every change a script makes to the page goes through a few functions of the browser.
// They record from the first time something is observed.
var __mutations = (function () {
  var registrations = new WeakMap();
  var active = { count: 0 };
  var isInstalled = false;
  var isSilent = false;
  var replaced = null;

  // MARK: - Registered observers

  function listOf(node) {
    var list = registrations.get(node);
    if (!list) return [];
    if (list.some(function (item) { return item.isRemoved; })) registrations.set(node, list = list.filter(function (item) { return !item.isRemoved; }));
    return list;
  }

  function drop(registration) {
    if (registration.isRemoved) return;
    registration.isRemoved = true;
    registration.counter.count -= 1;
  }

  function add(node, registration) {
    install();
    registration.isRemoved = false;
    registration.counter = active;
    active.count += 1;
    registrations.set(node, listOf(node).concat(registration));
  }

  function eachAround(handle, visit) {
    var top = handle;
    for (var next = handle; next !== -1; next = _getParent(next)) {
      var node = __nodes.known(next);
      if (node) listOf(node).forEach(function (item) { visit(item, next === handle); });
      top = next;
    }
    if (top === _documentElement()) listOf(__document).forEach(function (item) { visit(item, false); });
  }

  // MARK: - Queueing

  function wants(options, change) {
    if (!options[change.type]) return false;
    return change.type !== "attributes" || !options.attributeFilter || options.attributeFilter.indexOf(change.attributeName) !== -1;
  }

  // DOM §4.3.2 "queue a mutation record"
  function queue(handle, change) {
    var interested = new Map();
    eachAround(handle, function (item, isTarget) {
      if (!isTarget && !item.options.subtree || !wants(item.options, change)) return;
      var keepsOld = item.options[change.type + "OldValue"] || interested.get(item.observer) === true;
      interested.set(item.observer, !!keepsOld);
    });
    if (interested.size === 0) return;
    var target = __nodes.get(handle);
    interested.forEach(function (keepsOld, observer) {
      observer.enqueue({
        type: change.type, target: target, attributeName: change.attributeName === undefined ? null : change.attributeName, attributeNamespace: null,
        oldValue: keepsOld ? change.oldValue : null, addedNodes: (change.added || []).map(__nodes.get), removedNodes: (change.removed || []).map(__nodes.get),
        previousSibling: __nodeOrNull(change.previous === undefined ? -1 : change.previous), nextSibling: __nodeOrNull(change.next === undefined ? -1 : change.next),
      });
    });
  }

  function queueChildren(parent, added, removed, previous, next) {
    if (added.length || removed.length) queue(parent, { type: "childList", added: added, removed: removed, previous: previous, next: next });
  }

  // DOM §4.3 "add transient registered observers"
  function keepWatching(handle, parent) {
    var node = null;
    eachAround(parent, function (item) {
      if (!item.options.subtree) return;
      var source = item.source || item;
      node = node || __nodes.get(handle);
      if (listOf(node).some(function (other) { return other.source === source; })) return;
      var transient = { observer: item.observer, options: source.options, source: source };
      add(node, transient);
      item.observer.follow(transient);
    });
  }

  // MARK: - Children

  function at(list, index) {
    return index < 0 || index >= list.length ? -1 : list[index];
  }

  // DOM §4.2.3 "remove", for nodes that are about to go somewhere else.
  function leaving(handles) {
    var lists = new Map();
    handles.forEach(function (handle) {
      var parent = _getParent(handle);
      if (parent === -1) return;
      if (!lists.has(parent)) {
        lists.set(parent, _childNodes(parent));
        if (_nodeType(parent) === 11 && lists.get(parent).every(function (child) { return handles.indexOf(child) !== -1; })) {
          queueChildren(parent, [], lists.get(parent));
          lists.set(parent, []);
        }
      }
      var list = lists.get(parent), index = list.indexOf(handle);
      if (index === -1) return;
      queueChildren(parent, [], [handle], at(list, index - 1), at(list, index + 1));
      keepWatching(handle, parent);
      list.splice(index, 1);
    });
    return lists;
  }

  function inserting(parent, handles, reference, removed) {
    var list = leaving(handles).get(parent) || _childNodes(parent);
    queueChildren(parent, handles, removed, at(list, reference === -1 ? list.length - 1 : list.indexOf(reference) - 1), reference);
  }

  function replacingAll(parent, added, removed) {
    queueChildren(parent, added, removed);
    removed.forEach(function (child) { keepWatching(child, parent); });
  }

  // MARK: - Watched functions

  function watched(change, make) {
    var noted = make(change);
    return function () {
      return active.count === 0 || isSilent ? change(...arguments) : noted(...arguments);
    };
  }

  function attributeOf(handle, name) {
    var value = _getAttribute(handle, name);
    return value === undefined ? null : value;
  }

  function queueAttribute(handle, name, oldValue) {
    queue(handle, { type: "attributes", attributeName: name, oldValue: oldValue });
  }

  function install() {
    if (isInstalled) return;
    isInstalled = true;

    _setAttribute = watched(_setAttribute, function (change) {
      return function (handle, name, value) {
        queueAttribute(handle, name, attributeOf(handle, name));
        change(handle, name, value);
      };
    });

    _removeAttribute = watched(_removeAttribute, function (change) {
      return function (handle, name) {
        if (_hasAttribute(handle, name)) queueAttribute(handle, name, attributeOf(handle, name));
        change(handle, name);
      };
    });

    _setInlineStyle = watched(_setInlineStyle, function (change) {
      return function (handle, name, value, isImportant) {
        var old = attributeOf(handle, "style");
        change(handle, name, value, isImportant);
        if (attributeOf(handle, "style") !== old) queueAttribute(handle, "style", old);
      };
    });

    _setData = watched(_setData, function (change) {
      return function (handle, value) {
        queue(handle, { type: "characterData", oldValue: _getData(handle) });
        change(handle, value);
      };
    });

    _insertNodes = watched(_insertNodes, function (change) {
      return function (parent, handles, reference) {
        var gone = replaced;
        replaced = null;
        if (_checkInsertion(parent, handles, reference) === 0) inserting(parent, handles, reference, gone && gone.parent === parent ? [gone.child] : []);
        return change(parent, handles, reference);
      };
    });

    _removeChild = watched(_removeChild, function (change) {
      return function (parent, child) {
        if (_getParent(child) === parent) {
          if (replaced && replaced.child === child) keepWatching(child, parent);
          else leaving([child]);
        }
        return change(parent, child);
      };
    });

    // DOM §4.2.3 "replace all"
    _replaceChildren = watched(_replaceChildren, function (change) {
      return function (parent, handles, reference) {
        if (_checkInsertion(parent, handles, -1) === 0) {
          var isOwnChild = handles.length === 1 && _getParent(handles[0]) === parent;
          var list = !isOwnChild && leaving(handles).get(parent) || _childNodes(parent);
          replacingAll(parent, handles, list);
        }
        return change(parent, handles, reference);
      };
    });

    _setTextContent = watched(_setTextContent, function (change) {
      return function (handle, text) {
        if (_nodeType(handle) === 1 || _nodeType(handle) === 11) _replaceChildren(handle, text === "" ? [] : [_createText(text)], -1);
        else change(handle, text);
      };
    });

    _innerHTML = watched(_innerHTML, function (change) {
      return function (handle, markup) {
        var old = _childNodes(handle);
        change(handle, markup);
        replacingAll(handle, _childNodes(handle), old);
      };
    });

    // HTML §3.1.7 "title": the title element can be a new one.
    _setDocumentTitle = watched(_setDocumentTitle, function (change) {
      return function (text) {
        var old = new Map(_documentElementsByTagName("title").map(function (title) { return [title, _childNodes(title)]; }));
        change(text);
        _documentElementsByTagName("title").forEach(function (title) {
          var before = old.get(title) || [], now = _childNodes(title);
          if (!old.has(title)) queueChildren(_getParent(title), [title], [], _previousSibling(title), _nextSibling(title));
          if (before.join() !== now.join()) replacingAll(title, now, before);
        });
      };
    });
  }

  return {
    listOf: listOf,
    drop: drop,
    add: add,

    // DOM §4.2.3 "replace": taking the old child away and putting the new ones there is one change.
    willReplace: function (parent, child) {
      replaced = active.count === 0 ? null : { parent: __handleOf(parent), child: __handleOf(child) };
    },

    willLeavePage: function (handle) {
      if (active.count > 0) leaving([handle]);
    },

    silently: function (work) {
      isSilent = true;
      try { work(); } finally { isSilent = false; }
    },

    receive: function (node, source) {
      source.__mutations.listOf(node).forEach(function (item) {
        item.counter.count -= 1;
        add(node, item);
      });
    },
  };
})();
