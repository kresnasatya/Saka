// MARK: - Shadow hosts

// DOM §4.9 "valid shadow host name" and HTML §4.13.2 "valid custom element name"
var __isShadowHostName = (function () {
  var names = "article aside blockquote body div footer h1 h2 h3 h4 h5 h6 header main nav p section span".split(" ");
  var reserved = "annotation-xml color-profile font-face font-face-src font-face-uri font-face-format font-face-name missing-glyph".split(" ");
  return function (name) {
    return names.indexOf(name) !== -1 || /^[a-z][^A-Z]*$/.test(name) && name.indexOf("-") > 0 && reserved.indexOf(name) === -1;
  };
})();

// DOM §4.9 "attach a shadow root"
Element.prototype.attachShadow = function attachShadow(init) {
  var handle = __handleOf(this);
  var mode = String(Object(init).mode);
  if (mode !== "open" && mode !== "closed") throw new TypeError("The mode of a shadow root must be open or closed.");
  if (!__isShadowHostName(_nodeKind(handle))) throw __domException("NotSupportedError", "This element cannot have a shadow root.");
  var root = _attachShadow(handle, mode);
  if (root === -1) throw __domException("NotSupportedError", "The element already has a shadow root.");
  return __nodes.get(root);
};

__defineOn([Element], "shadowRoot", {
  get: function () {
    var root = __nodeOrNull(_shadowRoot(__handleOf(this)));
    return root && root.mode === "open" ? root : null;
  },
});

// MARK: - ShadowRoot

// DOM §4.8
__defineOn([ShadowRoot], "host", {
  get: function () { return __nodes.get(_shadowHost(__handleOf(this))); },
});

__defineOn([ShadowRoot], "mode", {
  get: function () { return _shadowMode(__handleOf(this)); },
});

// HTML §8.5.4
__defineOn([ShadowRoot], "innerHTML", {
  get: function () { return _serializeInner(__handleOf(this)); },
  set: function (value) {
    __noteLeaving(this);
    _innerHTML(__handleOf(this), value === null ? "" : String(value));
  },
});

// MARK: - Roots

// DOM §4.4
Node.prototype.getRootNode = function getRootNode(options) {
  if (this === __document) return this;
  var composed = !!(options && options.composed);
  var top = __handleOf(this);
  for (var next = top; next !== -1; next = __parentAcross(next, composed)) top = next;
  return top === _documentElement() ? __document : __nodes.get(top);
};

function __parentAcross(handle, composed) {
  var parent = _getParent(handle);
  return parent === -1 && composed ? _shadowHost(handle) : parent;
}

__defineOn([Node], "isConnected", {
  get: function () { return this.getRootNode({ composed: true }) instanceof Document; },
});
