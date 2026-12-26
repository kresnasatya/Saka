// MARK: - Plugins

// HTML §8.10.1.6: the lists are empty in a browser that does not show PDF files, as Saka.
class __EmptyPluginList {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  get length() {
    __needPluginList(this);
    return 0;
  }

  item(index) {
    __needPluginList(this);
    __needArguments(arguments, 1);
    return null;
  }

  namedItem(name) {
    __needPluginList(this);
    __needArguments(arguments, 1);
    return null;
  }

  [Symbol.iterator]() { return [][Symbol.iterator](); }
}

__exposeClass(class PluginArray extends __EmptyPluginList {
  refresh() { __needPluginList(this); }
  get [Symbol.toStringTag]() { return "PluginArray"; }
});

__exposeClass(class MimeTypeArray extends __EmptyPluginList {
  get [Symbol.toStringTag]() { return "MimeTypeArray"; }
});

__browserFacts.plugins = Object.create(PluginArray.prototype);
__browserFacts.mimeTypes = Object.create(MimeTypeArray.prototype);

function __needPluginList(object) {
  if (object !== __browserFacts.plugins && object !== __browserFacts.mimeTypes) throw new TypeError("Not a list of plugins");
}

// MARK: - Navigator

// HTML §8.10.1
__exposeClass(class Navigator {
  constructor() {
    throw new TypeError("Illegal constructor");
  }

  javaEnabled() {
    if (this !== __navigator) throw new TypeError("Not a Navigator");
    return false;
  }

  get [Symbol.toStringTag]() { return "Navigator"; }
});

var __navigator = __openNavigator(Navigator, __sharedFactNames.concat(["productSub", "vendor", "vendorSub", "cookieEnabled", "plugins", "mimeTypes",
  "pdfViewerEnabled", "webdriver", "maxTouchPoints"]));

Object.defineProperty(__globalThis, "clientInformation", {
  configurable: true,
  enumerable: true,
  get: function () { return __navigator; },
  set: function (value) {
    Object.defineProperty(__globalThis, "clientInformation", { value: value, writable: true, enumerable: true, configurable: true });
  },
});
