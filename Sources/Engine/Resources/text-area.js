// MARK: - HTMLTextAreaElement

// HTML §4.10.11
__defineOn([HTMLTextAreaElement], "value", {
  get: function () { return _textAreaValue(__handleOf(this)); },
  set: function (value) {
    var handle = __handleOf(this), text = value === null ? "" : `${value}`;
    _noteScriptedValue(handle);
    _setTextAreaValue(handle, text);
  },
});

__defineOn([HTMLTextAreaElement], "defaultValue", {
  get: function () { return Array.from(this.childNodes).filter(function (node) { return node instanceof Text; }).map(function (node) { return node.data; }).join(""); },
  set: function (value) { this.textContent = `${value}`; },
});

__defineOn([HTMLTextAreaElement], "textLength", { get: function () { return this.value.length; } });
__defineOn([HTMLTextAreaElement], "type", { get: function () { __handleOf(this); return "textarea"; } });

// HTML §2.6.1: a number that is not above zero counts as the usual one.
[["rows", 2], ["cols", 20]].forEach(function (pair) {
  __defineOn([HTMLTextAreaElement], pair[0], {
    get: function () {
      var digits = /^[\t\n\f\r ]*\+?(\d+)/.exec(this.getAttribute(pair[0]) || "");
      return digits && +digits[1] > 0 && +digits[1] <= 0x7fffffff ? +digits[1] : pair[1];
    },
    set: function (value) { this.setAttribute(pair[0], String(value >>> 0 || pair[1])); },
  });
});
