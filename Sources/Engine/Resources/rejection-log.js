(function () {
  var NativePromise = Promise;
  var nativeThen = NativePromise.prototype.then;
  var handled = new WeakSet();
  var isWatching = false;

  function report(promise, reason) {
    if (handled.has(promise)) return;
    _reportException("promise rejection", __consoleText(reason), __stackText(reason));
  }

  function watch(promise) {
    isWatching = true;
    try {
      nativeThen.call(promise, undefined, function (reason) {
        setTimeout(report, 0, promise, reason);
      });
    } finally {
      isWatching = false;
    }
    return promise;
  }

  var WatchedPromise = function Promise(executor) {
    if (!new.target) throw new TypeError("Promise must be called with new");
    return watch(Reflect.construct(NativePromise, [executor], new.target));
  };

  Object.getOwnPropertyNames(NativePromise).forEach(function (name) {
    if (name === "prototype") return;
    Object.defineProperty(WatchedPromise, name, Object.getOwnPropertyDescriptor(NativePromise, name));
  });
  Object.defineProperty(WatchedPromise, "prototype", { value: NativePromise.prototype, writable: false });

  Object.defineProperty(WatchedPromise, Symbol.species, {
    configurable: true,
    get: function () {
      return isWatching ? NativePromise : this;
    },
  });

  NativePromise.prototype.constructor = WatchedPromise;
  NativePromise.prototype.then = function then(onFulfilled, onRejected) {
    var result = nativeThen.call(this, onFulfilled, onRejected);
    handled.add(this);
    return result;
  };

  Promise = WatchedPromise;
})();
