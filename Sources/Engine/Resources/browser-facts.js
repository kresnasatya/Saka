// MARK: - Browser facts

// HTML §8.10.1: Navigator and WorkerNavigator share these values.
var __browserFacts = (function () {
  var given = _browserFacts();
  var languages = Object.freeze(given.languages.split(","));

  return {
    // HTML §8.10.1.1: Saka uses JavaScriptCore, so its navigator compatibility mode is WebKit.
    appCodeName: "Mozilla", appName: "Netscape", product: "Gecko", productSub: "20030107", vendor: "Apple Computer, Inc.", vendorSub: "",
    userAgent: given.userAgent, appVersion: given.userAgent.slice("Mozilla/".length), platform: given.platform,
    language: languages[0], languages: languages, hardwareConcurrency: Number(given.processors),

    // HTML §8.10.1.3: false means definitely offline. Saka does not watch the connection, so it never says that.
    onLine: true,

    cookieEnabled: true, pdfViewerEnabled: false, webdriver: false, maxTouchPoints: 0,
  };
})();

function __openNavigator(constructor, names) {
  var navigator = Object.create(constructor.prototype);
  names.forEach(function (name) {
    Object.defineProperty(constructor.prototype, name, {
      configurable: true,
      enumerable: true,
      get: function () {
        if (this !== navigator) throw new TypeError("Not a " + constructor.name);
        return __browserFacts[name];
      },
    });
  });
  Object.defineProperty(__globalThis, "navigator", { configurable: true, enumerable: true, get: function () { return navigator; } });
  return navigator;
}

var __sharedFactNames = ["appCodeName", "appName", "appVersion", "platform", "product", "userAgent", "language", "languages", "onLine", "hardwareConcurrency"];
