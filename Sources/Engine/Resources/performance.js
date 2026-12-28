// MARK: - Performance

function Performance() {
  throw new TypeError("Illegal constructor");
}

__exposeClass(Performance);
Object.setPrototypeOf(Performance.prototype, EventTarget.prototype);

Performance.prototype.now = function now() {
  return _performanceNow();
};

Object.defineProperty(Performance.prototype, "timeOrigin", {
  configurable: true,
  enumerable: true,
  get: function () {
    return _timeOrigin();
  },
});

var __performance = Object.create(Performance.prototype);
__expose("performance", __performance);
