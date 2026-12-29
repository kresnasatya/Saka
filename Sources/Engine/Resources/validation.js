// MARK: - ValidityState

// HTML §4.10.21.3
var __validation = (function () {
  var names = ["valueMissing", "typeMismatch", "patternMismatch", "tooLong", "tooShort", "rangeUnderflow", "rangeOverflow", "stepMismatch", "badInput", "customError"];
  var elements = new WeakMap(), states = new WeakMap();
  var isMaking = false;

  class ValidityState {
    constructor() { if (!isMaking) throw new TypeError("Illegal constructor"); }
  }
  __exposeClass(ValidityState);

  function problems(state) {
    if (!elements.has(state)) throw new TypeError("Illegal invocation");
    return _fieldProblems(__handleOf(elements.get(state)));
  }

  names.forEach(function (name, index) {
    __defineOn([ValidityState], name, { get: function () { return (problems(this) & 1 << index) !== 0; } });
  });

  __defineOn([ValidityState], "valid", { get: function () { return problems(this) === 0; } });

  function isInvalid(element) {
    return _isValidated(__handleOf(element)) && _fieldProblems(__handleOf(element)) !== 0;
  }

  // Gives back whether the page leaves the report to the browser.
  function announce(element) {
    return __fire(element, new Event("invalid", { cancelable: true }));
  }

  return {
    stateOf: function (element) {
      if (!states.has(element)) {
        isMaking = true;
        var state = new ValidityState();
        isMaking = false;
        elements.set(state, element);
        states.set(element, state);
      }
      return states.get(element);
    },
    check: function (element, reports) {
      if (!isInvalid(element)) return true;
      if (announce(element) && reports) _showInvalidField(__handleOf(element));
      return false;
    },
    // HTML §4.10.21.2
    checkForm: function (form, reports) {
      var invalid = _invalidFields(__handleOf(form)).map(__nodes.get);
      var unhandled = invalid.filter(announce);
      if (reports && unhandled.length > 0) _showInvalidField(__handleOf(unhandled[0]));
      return invalid.length === 0;
    },
  };
})();

// MARK: - Validation of fields

// HTML §4.10.21.3
(function () {
  var fields = [HTMLButtonElement, HTMLFieldSetElement, HTMLInputElement, HTMLObjectElement, HTMLOutputElement, HTMLSelectElement, HTMLTextAreaElement];
  __defineOn(fields, "validity", { get: function () { __handleOf(this); return __validation.stateOf(this); } });
  __defineOn(fields, "willValidate", { get: function () { return _isValidated(__handleOf(this)); } });
  __defineOn(fields, "validationMessage", { get: function () { return _validationMessage(__handleOf(this)); } });
  __defineOn(fields, "checkValidity", { writable: true, value: function checkValidity() { return __validation.check(this, false); } });
  __defineOn(fields, "reportValidity", { writable: true, value: function reportValidity() { return __validation.check(this, true); } });
  __defineOn(fields, "setCustomValidity", {
    writable: true,
    value: function setCustomValidity(message) {
      __needArguments(arguments, 1);
      _setCustomError(__handleOf(this), String(message).replace(/\r\n?/g, "\n"));
    },
  });

  // HTML §4.10.3
  __defineOn([HTMLFormElement], "checkValidity", { writable: true, value: function checkValidity() { return __validation.checkForm(this, false); } });
  __defineOn([HTMLFormElement], "reportValidity", { writable: true, value: function reportValidity() { return __validation.checkForm(this, true); } });
})();
