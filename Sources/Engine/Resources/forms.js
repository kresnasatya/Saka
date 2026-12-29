// MARK: - SubmitEvent

// HTML §4.10.22.10
var __submitters = new WeakMap();

__exposeClass(class SubmitEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    __submitters.set(this, init && init.submitter || null);
  }

  get submitter() {
    return __submitters.get(this);
  }
});

// HTML §4.10.22.3: whether the form may be sent. One that is already on its way does not start again.
var __mayBeSent = (function () {
  var firing = new WeakSet();
  return function (form, submitter) {
    if (firing.has(form)) return false;
    firing.add(form);
    try {
      if (!skipsValidation(form, submitter) && !__validation.checkForm(form, true)) return false;
      return __fire(form, new SubmitEvent("submit", { bubbles: true, cancelable: true, submitter: submitter }));
    } finally {
      firing.delete(form);
    }
  };

  // HTML §4.10.19.6 "no-validate state"
  function skipsValidation(form, submitter) {
    return form.hasAttribute("novalidate") || submitter !== null && __isSubmitButton(submitter) && submitter.hasAttribute("formnovalidate");
  }
})();

function __dispatchSubmit(form, submitter) {
  return __mayBeSent(__nodes.get(form), __nodeOrNull(submitter));
}

// MARK: - FormDataEvent

// HTML §4.10.22.11
var __eventForms = new WeakMap();

__exposeClass(class FormDataEvent extends Event {
  constructor(type, init) {
    __needArguments(arguments, 2);
    super(type, init);
    if (!init || !__formData.has(init.formData)) throw new TypeError("The event needs a FormData");
    __eventForms.set(this, init.formData);
  }

  get formData() {
    return __eventForms.get(this);
  }
});

// MARK: - Entry lists of forms

// HTML §4.10.22.4 "construct the entry list": null while the list of the same form is being made.
var __entryListOf = (function () {
  var building = new WeakSet();

  function valueOf(entry) {
    return entry.isFile ? __files.make(new Uint8Array(0), "application/octet-stream", "", Date.now()) : entry.value;
  }

  return function (form, submitter) {
    if (building.has(form)) return null;
    building.add(form);
    try {
      var found = _formEntries(__handleOf(form), submitter ? __handleOf(submitter) : -1);
      var data = __formData.make(Array.from({ length: found.count }, function (_, index) { return [found[index].name, valueOf(found[index])]; }));
      __fire(form, new FormDataEvent("formdata", { bubbles: true, formData: data }));
      return __formData.listOf(data).slice();
    } finally {
      building.delete(form);
    }
  };
})();

// XMLHttpRequest §4, the constructor
function __entriesOfForm(form, submitter) {
  if (!(form instanceof HTMLFormElement)) throw new TypeError("Not a form");
  if (submitter !== undefined && submitter !== null) __needSubmitButton(form, submitter);
  var entries = __entryListOf(form, submitter);
  if (entries === null) throw __domException("InvalidStateError", "The entries of the form are being collected.");
  return entries;
}

// HTML §4.10.22.6 and URL Standard §5.2. Nothing at all stands for a form that is not sent.
function __submittedEntries(form, submitter) {
  var entries = __entryListOf(__nodes.get(form), __nodeOrNull(submitter));
  if (entries === null) return "";
  return "?" + __forms.serialize(entries.map(function (entry) {
    return [entry[0], __files.has(entry[1]) ? __files.check(entry[1]).name : entry[1]].map(__forms.withLineBreaks);
  }));
}

// MARK: - HTMLFormElement

// HTML §4.10.3
HTMLFormElement.prototype.submit = function submit() {
  _submitForm(__handleOf(this));
};

HTMLFormElement.prototype.requestSubmit = function requestSubmit(submitter) {
  if (submitter !== undefined && submitter !== null) __needSubmitButton(this, submitter);
  _requestSubmit(__handleOf(this), submitter ? __handleOf(submitter) : -1);
};

function __needSubmitButton(form, submitter) {
  if (!__isSubmitButton(submitter)) throw new TypeError("Not a submit button");
  if (submitter.form !== form) throw __domException("NotFoundError", "The button belongs to another form.");
}

function __isSubmitButton(value) {
  if (value instanceof HTMLButtonElement) return value.type === "submit";
  return value instanceof HTMLInputElement && (value.type === "submit" || value.type === "image");
}

// HTML §4.10.2: an image button is not listed, for historical reasons.
__defineOn([HTMLFormElement], "elements", {
  get: function () {
    var form = this;
    __handleOf(form);
    return __nodeLists.ownedBy(form, "elements", function () {
      return __nodeLists.controls(function () {
        return __handles(_fieldsOf(__handleOf(form)).map(__nodes.get).filter(function (field) { return field.type !== "image"; }));
      });
    });
  },
});

__defineOn([HTMLFormElement], "length", {
  get: function () { return this.elements.length; },
});

// HTML §4.10.18.3
__defineOn([HTMLButtonElement, HTMLFieldSetElement, HTMLInputElement, HTMLObjectElement, HTMLOutputElement, HTMLSelectElement, HTMLTextAreaElement], "form", {
  get: function () { return __nodeOrNull(_formOf(__handleOf(this))); },
});

// HTML §4.10.18.6
__defineOn([HTMLFormElement], "action", {
  get: function () {
    var action = this.getAttribute("action");
    return action ? _parseURL(action, _baseURL()).href || action : __location.href;
  },
  set: function (value) { this.setAttribute("action", value); },
});

__defineOn([HTMLFormElement], "method", {
  get: function () {
    var method = (this.getAttribute("method") || "").toLowerCase();
    return method === "post" || method === "dialog" ? method : "get";
  },
  set: function (value) { this.setAttribute("method", value); },
});

// HTML §4.10.6
__defineOn([HTMLButtonElement], "type", {
  get: function () {
    var type = (this.getAttribute("type") || "").toLowerCase();
    return type === "button" || type === "reset" ? type : "submit";
  },
  set: function (value) { this.setAttribute("type", value); },
});

// HTML §3.1.6
(function () {
  function list(owner) {
    return __nodeLists.ownedBy(owner, "links", function () {
      return __nodeLists.elementsByAttribute(function () { return __handles(__selectIn(owner, "a[href], area[href]")); });
    });
  }
  __defineOnDocument("links", function () { return list(__document); }, list);
})();

// MARK: - CSS

// CSSOM §8.1 and CSS Conditional 3 §7.5
var CSS = Object.create({}, { [Symbol.toStringTag]: { value: "CSS" } });
Object.defineProperty(__globalThis, "CSS", { value: CSS, writable: true, configurable: true });

CSS.escape = function escape(text) {
  __needArguments(arguments, 1);
  var characters = Array.from(String(text));
  return characters.map(function (character, index) {
    var code = character.codePointAt(0);
    var isDigit = code >= 48 && code <= 57;
    if (code === 0) return "\uFFFD";
    if (code < 32 || code === 127 || isDigit && (index === 0 || index === 1 && characters[0] === "-")) return "\\" + code.toString(16) + " ";
    if (character === "-" && characters.length === 1) return "\\-";
    return code >= 128 || /[-_0-9A-Za-z]/.test(character) ? character : "\\" + character;
  }).join("");
};

CSS.supports = function supports(property, value) {
  __needArguments(arguments, 1);
  if (arguments.length > 1) return _supportsDeclaration(String(property), String(value));
  return _supportsCondition(String(property)) || _supportsCondition("(" + property + ")");
};
