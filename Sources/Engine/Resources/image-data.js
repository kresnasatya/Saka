// MARK: - ImageData

// HTML §4.12.5.1.16
var __imageData = (function () {
  var states = new WeakMap();
  return {
    has: function (object) { return states.has(object); },
    stateOf: function (object) {
      if (!states.has(object)) throw new TypeError("Not an ImageData");
      return states.get(object);
    },
    hold: function (object, data, width, height) { states.set(object, { data: data, width: width, height: height }); },
  };
})();

__exposeClass(class ImageData {
  constructor(first, second, third) {
    __needArguments(arguments, 2);
    var width, height, data = null;
    if (first instanceof Uint8ClampedArray) {
      data = first;
      width = second >>> 0;
      if (data.length === 0 || data.length % 4 !== 0) throw __domException("InvalidStateError", "An image has four numbers for each pixel.");
      if (width === 0 || data.length / 4 % width !== 0) throw __domException("IndexSizeError", "The rows do not have this width.");
      height = data.length / 4 / width;
      if (third !== undefined && third >>> 0 !== height) throw __domException("IndexSizeError", "The image does not have this height.");
    } else {
      width = first >>> 0;
      height = second >>> 0;
      if (width === 0 || height === 0) throw __domException("IndexSizeError", "An image needs a width and a height.");
      data = new Uint8ClampedArray(width * height * 4);
    }
    __imageData.hold(this, data, width, height);
  }

  get width() { return __imageData.stateOf(this).width; }
  get height() { return __imageData.stateOf(this).height; }
  get data() { return __imageData.stateOf(this).data; }
  get colorSpace() {
    __imageData.stateOf(this);
    return "srgb";
  }
  get [Symbol.toStringTag]() { return "ImageData"; }
});
