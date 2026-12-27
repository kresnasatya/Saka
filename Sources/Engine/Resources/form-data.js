// MARK: - Entry lists

var __formData = (function () {
  var lists = new WeakMap();

  function listOf(data) {
    var list = lists.get(data);
    if (!list) throw new TypeError("Not a FormData");
    return list;
  }

  return {
    has: function (value) { return lists.has(value); },
    listOf: listOf,
    walk: __makePairIterators("FormData", listOf),

    open: function (data, entries) {
      lists.set(data, entries);
      return data;
    },

    make: function (entries) {
      return this.open(Object.create(FormData.prototype), entries);
    },

    // HTML §4.10.22.4 "create an entry"
    entry: function (values) {
      __needArguments(values, 2);
      var name = __forms.text(values[0]), value = values[1], filename = values[2];
      if (!__blobs.has(value)) {
        if (values.length > 2) throw new TypeError("Only a Blob can have a file name");
        return [name, __forms.text(value)];
      }
      if (__files.has(value) && filename === undefined) return [name, value];
      var state = __blobs.check(value), time = __files.has(value) ? __files.check(value).lastModified : Date.now();
      return [name, __files.make(state.bytes, state.type, filename === undefined ? "blob" : __forms.text(filename), time)];
    },
  };
})();

// MARK: - FormData

// XMLHttpRequest §4
__exposeClass(class FormData {
  constructor(form, submitter) {
    __formData.open(this, form === undefined ? [] : __entriesOfForm(form, submitter));
  }

  get [Symbol.toStringTag]() { return "FormData"; }

  append(name, value, filename) {
    var list = __formData.listOf(this);
    list.push(__formData.entry(arguments));
  }

  delete(name) {
    var list = __formData.listOf(this);
    __needArguments(arguments, 1);
    name = __forms.text(name);
    __formData.open(this, list.filter(function (entry) { return entry[0] !== name; }));
  }

  get(name) {
    var list = __formData.listOf(this);
    __needArguments(arguments, 1);
    name = __forms.text(name);
    var found = list.find(function (entry) { return entry[0] === name; });
    return found ? found[1] : null;
  }

  getAll(name) {
    var list = __formData.listOf(this);
    __needArguments(arguments, 1);
    name = __forms.text(name);
    return list.filter(function (entry) { return entry[0] === name; }).map(function (entry) { return entry[1]; });
  }

  has(name) {
    var list = __formData.listOf(this);
    __needArguments(arguments, 1);
    name = __forms.text(name);
    return list.some(function (entry) { return entry[0] === name; });
  }

  set(name, value, filename) {
    var list = __formData.listOf(this), entry = __formData.entry(arguments);
    var first = list.findIndex(function (old) { return old[0] === entry[0]; });
    if (first === -1) return void list.push(entry);
    list[first] = entry;
    __formData.open(this, list.filter(function (old, index) { return index <= first || old[0] !== entry[0]; }));
  }

  forEach(callback, self) {
    __needArguments(arguments, 1);
    if (typeof callback !== "function") throw new TypeError("The callback is not a function");
    for (var entry of this.entries()) callback.call(self, entry[1], entry[0], this);
  }

  entries() { return __formData.walk(this, function (entry) { return entry.slice(); }); }
  keys() { return __formData.walk(this, function (entry) { return entry[0]; }); }
  values() { return __formData.walk(this, function (entry) { return entry[1]; }); }
});

Object.defineProperty(FormData.prototype, Symbol.iterator, { value: FormData.prototype.entries, writable: true, configurable: true });
