// MARK: - CharacterData

// DOM §4.10 "replace data"
function __replaceData(node, offset, count, text) {
  var data = _getData(__handleOf(node));
  count = Math.min(count, data.length - offset);
  _setData(__handleOf(node), data.slice(0, offset) + text + data.slice(offset + count));
  __ranges.replacing(node, offset, count, text.length);
}

// DOM §4.4 "normalize()"
(function () {
  function isText(handle) { return _nodeType(handle) === 3; }

  function joinTexts(handles, at) {
    var data = _getData(handles[at]), node = __nodes.get(handles[at]);
    if (data === "") {
      node.remove();
      return at + 1;
    }
    var end = at + 1;
    while (end < handles.length && isText(handles[end])) end++;
    if (end === at + 1) return end;
    var length = data.length, others = handles.slice(at + 1, end).map(__nodes.get);
    __replaceData(node, length, 0, others.map(function (other) { return _getData(__handleOf(other)); }).join(""));
    others.forEach(function (other) {
      var size = _getData(__handleOf(other)).length;
      __ranges.joining(node, length, other);
      length += size;
    });
    others.forEach(function (other) { other.remove(); });
    return end;
  }

  Node.prototype.normalize = function normalize() {
    var levels = [{ handles: this === __document ? [_documentElement()] : _childNodes(__handleOf(this)), at: 0 }];
    while (levels.length > 0) {
      var level = levels[levels.length - 1], handle = level.handles[level.at];
      if (level.at === level.handles.length) {
        levels.pop();
      } else if (isText(handle)) {
        level.at = joinTexts(level.handles, level.at);
      } else {
        level.at += 1;
        levels.push({ handles: _childNodes(handle), at: 0 });
      }
    }
  };
})();

// DOM §4.10
(function () {
  function dataOf(node) {
    if (!(node instanceof CharacterData)) throw new TypeError("Not a text or a comment");
    return _getData(__handleOf(node));
  }

  // DOM §4.10 "substring data"
  function checkOffset(data, offset) {
    if (offset > data.length) throw __domException("IndexSizeError", "There is no such place in the text.");
  }

  function replace(node, offset, count, text) {
    checkOffset(dataOf(node), offset);
    __replaceData(node, offset, count, text);
  }

  function define(constructor, methods) {
    Object.keys(methods).forEach(function (name) { __defineOn([constructor], name, { writable: true, value: methods[name] }); });
  }

  __defineOn([CharacterData], "length", { get: function () { return dataOf(this).length; } });

  define(CharacterData, {
    substringData(offset, count) {
      __needArguments(arguments, 2);
      var data = dataOf(this);
      offset = offset >>> 0;
      count = count >>> 0;
      checkOffset(data, offset);
      return data.slice(offset, offset + count);
    },

    appendData(data) {
      __needArguments(arguments, 1);
      data = `${data}`;
      _setData(__handleOf(this), dataOf(this) + data);
    },

    insertData(offset, data) {
      __needArguments(arguments, 2);
      replace(this, offset >>> 0, 0, `${data}`);
    },

    deleteData(offset, count) {
      __needArguments(arguments, 2);
      replace(this, offset >>> 0, count >>> 0, "");
    },

    replaceData(offset, count, data) {
      __needArguments(arguments, 3);
      replace(this, offset >>> 0, count >>> 0, `${data}`);
    },
  });

  // MARK: - Text

  function needText(node) {
    if (!(node instanceof Text)) throw new TypeError("Not a text");
  }

  // DOM §4.11 "split"
  define(Text, {
    splitText(offset) {
      __needArguments(arguments, 1);
      needText(this);
      offset = offset >>> 0;
      var data = dataOf(this);
      checkOffset(data, offset);
      var made = __ownedBy(this.ownerDocument, new Text(data.slice(offset)));
      var parent = this.parentNode;
      if (parent) {
        parent.insertBefore(made, this.nextSibling);
        __ranges.splitting(this, offset, made);
      }
      replace(this, offset, data.length - offset, "");
      return made;
    },
  });

  // DOM §4.11 "contiguous Text nodes"
  __defineOn([Text], "wholeText", {
    get: function () {
      needText(this);
      var first = this;
      while (first.previousSibling instanceof Text) first = first.previousSibling;
      var text = "";
      for (var node = first; node instanceof Text; node = node.nextSibling) text += _getData(__handleOf(node));
      return text;
    },
  });
})();
