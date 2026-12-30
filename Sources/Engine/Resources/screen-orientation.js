// MARK: - ScreenOrientation

// Screen Orientation §5
__exposeClass(class ScreenOrientation extends EventTarget {
  constructor() { throw new TypeError("Illegal constructor"); }

  get type() { return __screenOrientation.check(this).type; }

  // Screen Orientation §12.2: the direction that the page started with counts as the natural one.
  get angle() {
    var state = __screenOrientation.check(this);
    return state.type === state.initialType ? 0 : 90;
  }

  // Screen Orientation §5.2: Saka cannot turn the screen.
  async lock(orientation) {
    __screenOrientation.check(this);
    __needArguments(arguments, 1);
    orientation = `${orientation}`;
    if (["any", "natural", "landscape", "portrait", "portrait-primary", "portrait-secondary", "landscape-primary", "landscape-secondary"].indexOf(orientation) === -1) {
      throw new TypeError("'" + orientation + "' is not an orientation");
    }
    __screenOrientation.needAttention();
    throw __domException("NotSupportedError", "The screen cannot be locked.");
  }

  unlock() {
    __screenOrientation.check(this);
    __screenOrientation.needAttention();
  }

  get [Symbol.toStringTag]() { return "ScreenOrientation"; }
});

__defineHandlers(ScreenOrientation.prototype, ["change"]);

var __screenOrientation = (function () {
  var object = Reflect.construct(EventTarget, [], ScreenOrientation);
  var type = current(), state = { initialType: type, type: type };

  // Screen Orientation §12.2: only the shape of the screen decides, so a page cannot tell how it is held.
  function current() {
    var sizes = _screenSizes();
    return sizes[1] > sizes[0] ? "portrait-primary" : "landscape-primary";
  }

  return {
    object: object,

    check: function (value) {
      if (value !== object) throw new TypeError("Not a ScreenOrientation");
      return state;
    },

    // Screen Orientation §5.4: a page that is visible has the attention of the user in Saka.
    needAttention: function () {
      if (!_isPageVisible()) throw __domException("InvalidStateError", "The page is not visible.");
    },

    // Screen Orientation §8.4
    update: function () {
      if (!_isPageVisible() || state.type === current()) return;
      state.type = current();
      __fire(object, new Event("change"));
    },
  };
})();
