(function () {
  var lists = _webAPINames();
  var known = { __proto__: null };
  Object.keys(lists).forEach(function (kind) { known[kind] = new Set(lists[kind].split(" ")); });

  function note(kind, name) {
    if (typeof name === "string" && known[kind] && known[kind].has(name)) _noteMissingAPI(kind + "." + name);
  }

  function noteElement(name, node) {
    if (typeof name !== "string") return;
    if (!node || !Object.prototype.hasOwnProperty.call(node, "handle")) return note("element", name);
    var tag = _tagName(node.handle);
    var kind = "<" + tag + ">";
    if (known.element.has(name) || known[kind] && known[kind].has(name)) _noteMissingAPI(kind + "." + name);
  }

  function watch(object, report) {
    var parent = Object.getPrototypeOf(object);
    Object.setPrototypeOf(object, new Proxy(Object.create(parent), {
      get: function (target, name, receiver) {
        if (!Reflect.has(target, name)) report(name, receiver);
        return Reflect.get(target, name, receiver);
      },
      has: function (target, name) {
        if (Reflect.has(target, name)) return true;
        report(name, null);
        return false;
      },
    }));
  }

  watch(Element.prototype, noteElement);
  watch(CSSStyleDeclaration.prototype, function (name) {
    if (typeof name === "string" && /^[a-z]+([-A-Z][a-zA-Z]*)*$/.test(name) && name !== "then" && name !== "toJSON") _noteMissingAPI("style." + name);
  });
  watch(CharacterData.prototype, function (name) {
    if (typeof name === "string" && known.node.has(name)) _noteMissingAPI("text." + name);
  });
  [["document", Document.prototype], ["event", Event.prototype], ["request", XMLHttpRequest.prototype], ["performance", Performance.prototype],
    ["crypto", Crypto.prototype], ["navigator", Navigator.prototype], ["location", location], ["history", history], ["canvas", CanvasRenderingContext2D.prototype],
    ["stream", ReadableStream.prototype], ["ReadableStream", ReadableStream], ["reader", ReadableStreamDefaultReader.prototype], ["blob", Blob.prototype],
    ["URL", URL], ["url", URL.prototype], ["params", URLSearchParams.prototype], ["worker", Worker.prototype], ["port", MessagePort.prototype], ["encoder", TextEncoder.prototype],
    ["decoder", TextDecoder.prototype], ["writable", WritableStream.prototype], ["writer", WritableStreamDefaultWriter.prototype],
    ["controller", AbortController.prototype], ["signal", AbortSignal.prototype], ["AbortSignal", AbortSignal],
    ["PerformanceObserver", PerformanceObserver], ["performanceObserver", PerformanceObserver.prototype],
    ["observedEntries", PerformanceObserverEntryList.prototype]].forEach(function (pair) {
    watch(pair[1], function (name) { note(pair[0], name); });
  });
})();
