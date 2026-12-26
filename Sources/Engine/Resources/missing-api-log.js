(function () {
  var lists = _webAPINames();
  var known = { __proto__: null };
  Object.keys(lists).forEach(function (kind) { known[kind] = new Set(lists[kind].split(" ")); });

  function note(kind, name) {
    if (typeof name === "string" && known[kind] && known[kind].has(name)) _noteMissingAPI(kind + "." + name);
  }

  function noteNode(name, node) {
    var tag = node instanceof Node ? _tagName(node.handle) : "";
    if (!tag) return known.node.has(name) && _noteMissingAPI("text." + name);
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

  watch(Node.prototype, function (name, node) {
    if (typeof name === "string" && node) noteNode(name, node);
    else note("element", name);
  });
  [["document", document], ["event", Event.prototype], ["request", XMLHttpRequest.prototype], ["performance", Performance.prototype],
    ["crypto", Crypto.prototype], ["navigator", Navigator.prototype], ["location", location], ["history", history], ["canvas", CanvasRenderingContext2D.prototype],
    ["stream", ReadableStream.prototype], ["ReadableStream", ReadableStream], ["reader", ReadableStreamDefaultReader.prototype], ["blob", Blob.prototype],
    ["URL", URL], ["url", URL.prototype], ["worker", Worker.prototype], ["port", MessagePort.prototype], ["encoder", TextEncoder.prototype],
    ["decoder", TextDecoder.prototype], ["writable", WritableStream.prototype], ["writer", WritableStreamDefaultWriter.prototype],
    ["controller", AbortController.prototype], ["signal", AbortSignal.prototype], ["AbortSignal", AbortSignal],
    ["PerformanceObserver", PerformanceObserver], ["performanceObserver", PerformanceObserver.prototype],
    ["observedEntries", PerformanceObserverEntryList.prototype]].forEach(function (pair) {
    watch(pair[1], function (name) { note(pair[0], name); });
  });
})();
