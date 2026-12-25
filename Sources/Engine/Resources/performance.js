// MARK: - Performance

function Performance() {
  throw new TypeError("Illegal constructor");
}

Performance.prototype.now = function () {
  return _performanceNow();
};

Object.defineProperty(Performance.prototype, "timeOrigin", {
  configurable: true,
  enumerable: true,
  get: function () {
    return _timeOrigin();
  },
});

var performance = Object.create(Performance.prototype);
