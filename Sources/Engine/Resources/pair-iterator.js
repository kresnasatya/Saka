// MARK: - Pair iterators

// Web IDL §3.7.9.1 and §3.7.9.2: what is added on the way is visited too.
function __makePairIterators(name, listOf) {
  var walks = new WeakMap();
  var prototype = Object.create(Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]())), {
    next: {
      configurable: true, enumerable: true, writable: true,
      value: function next() {
        var walk = walks.get(this);
        if (!walk) throw new TypeError("Not a " + name + " Iterator");
        var pair = listOf(walk.object)[walk.index++];
        return { value: pair && walk.pick(pair), done: !pair };
      },
    },
  });
  Object.defineProperty(prototype, Symbol.toStringTag, { configurable: true, value: name + " Iterator" });

  return function (object, pick) {
    listOf(object);
    var iterator = Object.create(prototype);
    walks.set(iterator, { object: object, index: 0, pick: pick });
    return iterator;
  };
}
