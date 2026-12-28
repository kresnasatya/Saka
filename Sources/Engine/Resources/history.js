// MARK: - History state

var __sessionHistory = (function () {
  var isRead = false;
  var state = null;

  function restore() {
    var text = _historyState();
    state = text === undefined || text === null ? null : __structured.deserialize(text, []);
    isRead = true;
  }

  // HTML §7.2.5 "shared history push/replace state steps"
  function update(values, isPush) {
    __needArguments(values, 2);
    var address = values[2] === undefined || values[2] === null ? "" : String(values[2]);
    var text = __structured.serialize(values[0]).data;
    if (!_updateHistory(address, text, isPush)) throw __domException("SecurityError", "The address '" + address + "' is not on this page's origin.");
    restore();
  }

  return {
    update: update,
    restore: restore,

    check: function (object) {
      if (object !== history) throw new TypeError("Not a History");
      if (window.closed) throw __domException("SecurityError", "The page is not shown any more.");
    },

    state: function () {
      if (!isRead) restore();
      return state;
    },
  };
})();

// MARK: - History

// HTML §7.2.5
__exposeClass(class History {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get length() {
    __sessionHistory.check(this);
    return _historyLength();
  }

  get state() {
    __sessionHistory.check(this);
    return __sessionHistory.state();
  }

  get scrollRestoration() {
    __sessionHistory.check(this);
    return _scrollRestoration();
  }

  set scrollRestoration(value) {
    __sessionHistory.check(this);
    _setScrollRestoration(String(value));
  }

  get [Symbol.toStringTag]() { return "History"; }

  go(delta) {
    __sessionHistory.check(this);
    _travel(delta | 0);
  }

  back() {
    __sessionHistory.check(this);
    _travel(-1);
  }

  forward() {
    __sessionHistory.check(this);
    _travel(1);
  }

  pushState(data, unused) {
    __sessionHistory.check(this);
    __sessionHistory.update(arguments, true);
  }

  replaceState(data, unused) {
    __sessionHistory.check(this);
    __sessionHistory.update(arguments, false);
  }
});

var history = Object.create(History.prototype);
__expose("history", history);

// MARK: - Events

// HTML §7.2.7.2
__exposeClass(class PopStateEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    this.state = init.state === undefined ? null : init.state;
    this.hasUAVisualTransition = !!init.hasUAVisualTransition;
  }
});

// HTML §7.2.7.3
__exposeClass(class HashChangeEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    this.oldURL = init.oldURL === undefined ? "" : String(init.oldURL);
    this.newURL = init.newURL === undefined ? "" : String(init.newURL);
  }
});

function __hashChanged(addresses) {
  __fire(window, new HashChangeEvent("hashchange", addresses));
}

function __historyMoved() {
  __sessionHistory.restore();
  __fire(window, new PopStateEvent("popstate", { state: history.state }));
}
