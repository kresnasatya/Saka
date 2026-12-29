// MARK: - document.open, write and close

(function () {
  var round = 0;

  function needPage(object) {
    __needDocument(object);
    if (object !== __document) throw __domException("NotSupportedError", "Saka cannot write into a document that is not shown yet.");
  }

  function forgetListeners(target) {
    var state = __targetState(target);
    if (!state) return;
    Object.keys(state.listeners).forEach(function (type) {
      state.listeners[type].forEach(function (listener) { listener.isRemoved = true; });
    });
    __eventTargets.delete(target);
  }

  // HTML §8.4.1 "document open steps"
  function open() {
    round += 1;
    __selectIn(__document, "*").concat([__document, __globalThis]).forEach(forgetListeners);
    __noteLeaving(__nodeOrNull(_documentElement()));
    _openDocument();
    __readyState = "loading";
  }

  // HTML §8.4.3 "document write steps"
  function write(object, parts, ending) {
    var text = parts.map(function (part) { return `${part}`; }).join("") + ending;
    needPage(object);
    var target = _writingTarget();
    if (target === "ignored") return;
    if (target === "closed") open();
    if (_writeToDocument(text)) __defineIDs();
  }

  Object.assign(Document.prototype, {
    open() {
      needPage(this);
      if (arguments.length > 2) throw __domException("NotSupportedError", "Saka cannot open a new window yet.");
      if (_writingTarget() !== "script") open();
      return this;
    },

    write(...text) { write(this, text, ""); },
    writeln(...text) { write(this, text, "\n"); },

    // HTML §8.4.2 and §13.2.7 "the end"
    close() {
      needPage(this);
      if (!_closeDocument()) return;
      var own = round;
      __setReadyState("interactive");
      __queueTask(function () {
        if (own !== round) return;
        __fire(document, new Event("DOMContentLoaded", { bubbles: true }));
        __queueTask(function () {
          if (own !== round) return;
          __setReadyState("complete");
          __fire(window, new Event("load"), document);
          _announceToContainer();
        });
      });
    },
  });
})();
