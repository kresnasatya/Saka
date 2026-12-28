// MARK: - HTMLImageElement

// HTML §4.8.3
__reflectText([HTMLImageElement], "alt");

// HTML §2.5.7
__defineOn([HTMLImageElement], "loading", {
  get: function () { return (this.getAttribute("loading") || "").toLowerCase() === "lazy" ? "lazy" : "eager"; },
  set: function (value) { this.setAttribute("loading", value); },
});

__defineOn([HTMLImageElement], "complete", { get: function () { return _imageState(__handleOf(this))[0] === 1; } });

__defineOn([HTMLImageElement], "currentSrc", {
  get: function () {
    var address = _imageAddress(__handleOf(this));
    return address && (_parseURL(address, "").href || address);
  },
});

[["width", "naturalWidth", 0], ["height", "naturalHeight", 1]].forEach(function (row) {
  var name = row[0], natural = row[1], index = row[2];

  __defineOn([HTMLImageElement], natural, { get: function () { return _imageState(__handleOf(this))[index + 1]; } });

  __defineOn([HTMLImageElement], name, {
    get: function () {
      var box = _imageBox(__handleOf(this));
      if (box.length) return box[index];
      // HTML §2.3.4.2 "rules for parsing non-negative integers"
      var written = /^[\t\n\f\r ]*\+?(\d+)/.exec(this.getAttribute(name) || "");
      return written ? Number(written[1]) : this[natural];
    },
    set: function (value) {
      value = value >>> 0;
      this.setAttribute(name, String(value > 2147483647 ? 0 : value));
    },
  });
});

// HTML §4.8.3 "decode()"
HTMLImageElement.prototype.decode = function decode() {
  var image = this;
  return new Promise(function (resolve, reject) {
    function settle(isDecoded) {
      if (isDecoded) resolve();
      else reject(__domException("EncodingError", "The image cannot be decoded."));
    }
    if (image.complete) return settle(image.naturalWidth > 0);
    image.addEventListener("load", function () { settle(true); }, { once: true });
    image.addEventListener("error", function () { settle(false); }, { once: true });
  });
};

// HTML §4.8.3 "Image(width, height)"
(function () {
  function Image(width, height) {
    if (!new.target) throw new TypeError("Constructor Image requires 'new'");
    var image = document.createElement("img");
    if (width !== undefined) image.width = width;
    if (height !== undefined) image.height = height;
    return image;
  }
  Reflect.defineProperty(Image, "prototype", { value: HTMLImageElement.prototype, writable: false });
  Object.defineProperty(__globalThis, "Image", { value: Image, configurable: true, enumerable: false, writable: true });
})();
