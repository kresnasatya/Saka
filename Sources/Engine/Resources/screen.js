// MARK: - Screen

// CSSOM View §4.3
__exposeClass(class Screen {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get [Symbol.toStringTag]() { return "Screen"; }
});

(function () {
  var screen = Object.create(Screen.prototype);

  function expose(name, read) {
    Object.defineProperty(Screen.prototype, name, {
      configurable: true,
      enumerable: true,
      get: function () {
        if (this !== screen) throw new TypeError("Not a Screen");
        return read();
      },
    });
  }

  ["width", "height", "availWidth", "availHeight"].forEach(function (name, index) {
    expose(name, function () { return _screenSizes()[index]; });
  });
  // CSSOM View §4.3: 24 stands for a color depth that is not known.
  ["colorDepth", "pixelDepth"].forEach(function (name) {
    expose(name, function () { return 24; });
  });

  // Screen Orientation §4
  expose("orientation", function () { return __screenOrientation.object; });

  // CSSOM View §4
  Object.defineProperty(__globalThis, "screen", {
    configurable: true,
    enumerable: true,
    get: function () { return screen; },
    set: function (value) { Object.defineProperty(__globalThis, "screen", { configurable: true, enumerable: true, writable: true, value: value }); },
  });
})();
