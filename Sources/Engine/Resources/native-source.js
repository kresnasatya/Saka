// MARK: - Function.prototype.toString

// ECMAScript §20.2.3.5: a function without source text of its own is shown as native code.
(function () {
  var sourceOf = Function.prototype.toString, propertyOf = Object.getOwnPropertyDescriptor, apply = Reflect.apply;
  var indexOf = String.prototype.indexOf, exec = RegExp.prototype.exec;
  var propertyName = /^(?:[gs]et )?(?:[\w$]+|\[[\w$. ]+\])$/;

  function nameOf(body) {
    var name = propertyOf(body, "name");
    return name && typeof name.value === "string" && apply(exec, propertyName, [name.value]) ? name.value : "";
  }

  Object.defineProperty(Function.prototype, "toString", {
    writable: true,
    configurable: true,
    value: {
      toString() {
        var text = apply(sourceOf, this, []);
        return apply(indexOf, text, ["/*\u0001*/"]) === -1 ? text : "function " + nameOf(this) + "()" + " {\n    [native code]\n}";
      },
    }.toString,
  });
})();
