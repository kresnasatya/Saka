// MARK: - MediaQueryList

// CSSOM View §4.2
__exposeClass(class MediaQueryList extends EventTarget {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get media() { return __mediaLists.stateOf(this).media; }

  get matches() { return _mediaMatches(__mediaLists.stateOf(this).query); }

  addListener(callback) {
    __mediaLists.stateOf(this);
    this.addEventListener("change", callback === undefined ? null : callback);
  }

  removeListener(callback) {
    __mediaLists.stateOf(this);
    this.removeEventListener("change", callback === undefined ? null : callback);
  }

  get [Symbol.toStringTag]() { return "MediaQueryList"; }
});

__defineHandlers(MediaQueryList.prototype, ["change"]);

__exposeClass(class MediaQueryListEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    __mediaEvents.set(this, { media: init.media === undefined ? "" : String(init.media), matches: !!init.matches });
  }

  get media() { return __mediaEvents.get(this).media; }

  get matches() { return __mediaEvents.get(this).matches; }

  get [Symbol.toStringTag]() { return "MediaQueryListEvent"; }
});

var __mediaEvents = new WeakMap();

// MARK: - Lists of the page

var __mediaLists = (function () {
  var states = new WeakMap();
  var lists = [];
  var limit = 64;

  function stateOf(list) {
    var state = states.get(list);
    if (!state) throw new TypeError("Not a MediaQueryList");
    return state;
  }

  function clean() {
    lists = lists.filter(function (item) { return item.held || item.reference.deref() !== undefined; });
    limit = Math.max(64, lists.length * 2);
  }

  return {
    stateOf: stateOf,

    make: function (query) {
      var list = Reflect.construct(EventTarget, [], MediaQueryList);
      var item = { reference: new WeakRef(list), held: null };
      states.set(list, { query: query, media: _mediaText(query), matches: _mediaMatches(query), item: item });
      if (lists.length >= limit) clean();
      lists.push(item);
      _watchMedia();
      return list;
    },

    // DOM §2.7: a list with a listener stays, also when no script holds it.
    listenersChanged: function (list) {
      var state = states.get(list);
      if (state) state.item.held = (__targetState(list).listeners.change || []).length ? list : null;
    },

    // CSSOM View §4.2 "evaluate media queries and report changes"
    update: function () {
      lists.slice().forEach(function (item) {
        var list = item.held || item.reference.deref();
        if (!list) return;
        var state = stateOf(list), matches = _mediaMatches(state.query);
        if (matches === state.matches) return;
        state.matches = matches;
        __fire(list, new MediaQueryListEvent("change", { media: state.media, matches: matches }));
      });
    },
  };
})();

__exposeFunctions(matchMedia);

// CSSOM View §4
function matchMedia(query) {
  __needArguments(arguments, 1);
  return __mediaLists.make(String(query));
}
