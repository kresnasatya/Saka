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

  var isLooking = false;

  function isMissing(target, name) {
    if (isLooking) return !Reflect.has(target, name);
    isLooking = true;
    try { return !Reflect.has(target, name); } finally { isLooking = false; }
  }

  function watch(object, report) {
    var parent = Object.getPrototypeOf(object);
    Object.setPrototypeOf(object, new Proxy(Object.create(parent), {
      get: function (target, name, receiver) {
        if (!isMissing(target, name)) return Reflect.get(target, name, receiver);
        if (!isLooking) report(name, receiver);
        return undefined;
      },
      has: function (target, name) {
        if (!isMissing(target, name)) return true;
        if (!isLooking) report(name, null);
        return false;
      },
    }));
  }

  watch(Element.prototype, noteElement);
  watch(CSSStyleDeclaration.prototype, function (name) {
    if (typeof name === "string" && /^[a-z]+([-A-Z][a-zA-Z]*)*$/.test(name) && name !== "then" && name !== "toJSON") _noteMissingAPI("style." + name);
  });
  watch(DocumentFragment.prototype, function (name, node) {
    note(node === null || node instanceof ShadowRoot ? "shadow" : "fragment", name);
  });
  watch(CharacterData.prototype, function (name) {
    if (typeof name === "string" && known.node.has(name)) _noteMissingAPI("text." + name);
  });
  [["document", Document.prototype], ["event", Event.prototype], ["request", XMLHttpRequest.prototype], ["headers", Headers.prototype], ["fetchRequest", Request.prototype],
    ["response", Response.prototype], ["Response", Response], ["formData", FormData.prototype], ["file", File.prototype], ["resizeObserver", ResizeObserver.prototype], ["resizeEntry", ResizeObserverEntry.prototype], ["intersectionObserver", IntersectionObserver.prototype],
    ["intersectionEntry", IntersectionObserverEntry.prototype], ["mutationObserver", MutationObserver.prototype], ["mutation", MutationRecord.prototype], ["performance", Performance.prototype],
    ["crypto", Crypto.prototype], ["navigator", Navigator.prototype], ["location", location], ["history", History.prototype], ["canvas", CanvasRenderingContext2D.prototype],
    ["stream", ReadableStream.prototype], ["ReadableStream", ReadableStream], ["reader", ReadableStreamDefaultReader.prototype], ["blob", Blob.prototype],
    ["URL", URL], ["url", URL.prototype], ["params", URLSearchParams.prototype], ["worker", Worker.prototype], ["port", MessagePort.prototype], ["encoder", TextEncoder.prototype],
    ["decoder", TextDecoder.prototype], ["writable", WritableStream.prototype], ["writer", WritableStreamDefaultWriter.prototype],
    ["controller", AbortController.prototype], ["signal", AbortSignal.prototype], ["AbortSignal", AbortSignal],
    ["PerformanceObserver", PerformanceObserver], ["performanceObserver", PerformanceObserver.prototype],
    ["observedEntries", PerformanceObserverEntryList.prototype], ["screen", Screen.prototype], ["list", NodeList.prototype], ["collection", HTMLCollection.prototype],
    ["storage", Storage.prototype], ["classList", DOMTokenList.prototype], ["rect", DOMRectReadOnly.prototype], ["attributes", NamedNodeMap.prototype], ["attribute", Attr.prototype],
    ["iterator", NodeIterator.prototype], ["walker", TreeWalker.prototype], ["sheet", StyleSheet.prototype], ["sheets", StyleSheetList.prototype], ["rules", CSSRuleList.prototype],
    ["entry", PerformanceEntry.prototype], ["gradient", CanvasGradient.prototype], ["CSS", CSS], ["Node", Node], ["console", console]].forEach(function (pair) {
    watch(pair[1], function (name) { note(pair[0], name); });
  });

  var typedArray = Object.getPrototypeOf(Uint8Array.prototype), arrayIterator = Object.getPrototypeOf([][Symbol.iterator]());
  [["Error", Error.prototype], ["Function", Function.prototype], ["Array", Array.prototype], ["String", String.prototype], ["Number", Number.prototype], ["Boolean", Boolean.prototype],
    ["Symbol", Symbol.prototype], ["Promise", Promise.prototype], ["RegExp", RegExp.prototype], ["Date", Date.prototype], ["Map", Map.prototype], ["Set", Set.prototype],
    ["WeakMap", WeakMap.prototype], ["WeakSet", WeakSet.prototype], ["ArrayBuffer", ArrayBuffer.prototype], ["DataView", DataView.prototype], ["TypedArray", typedArray],
    ["ArrayIterator", arrayIterator]].forEach(function (pair) {
    watch(pair[1], function (name) {
      if (typeof name === "string" && /^[a-z][A-Za-z]+$/.test(name)) _noteMissingAPI("JavaScript " + pair[0] + "." + name);
    });
  });
})();
