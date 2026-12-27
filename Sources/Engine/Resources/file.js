// MARK: - File states

var __files = (function () {
  var states = new WeakMap();

  function check(file) {
    var state = states.get(file);
    if (!state) throw new TypeError("Not a File");
    return state;
  }

  function hold(file, name, lastModified) {
    states.set(file, { name: name, lastModified: lastModified });
    return file;
  }

  return {
    has: function (value) { return states.has(value); },
    check: check,
    hold: hold,

    make: function (bytes, type, name, lastModified) {
      return hold(__blobs.hold(Object.create(File.prototype), bytes, type), name, lastModified);
    },
  };
})();

// MARK: - File

// File API §4
__exposeClass(class File extends Blob {
  constructor(parts, name, options) {
    __needArguments(arguments, 2);
    if (parts === undefined) throw new TypeError("The parts are not a list");
    super(parts, options);
    var time = options === undefined || options === null || options.lastModified === undefined ? Date.now() : Math.trunc(Number(options.lastModified)) || 0;
    __files.hold(this, __forms.text(name), time);
  }

  get name() { return __files.check(this).name; }
  get lastModified() { return __files.check(this).lastModified; }
  get [Symbol.toStringTag]() { return "File"; }
});
