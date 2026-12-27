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

function __dispatchSubmit(form, submitter) {
  return __fire(__nodes.get(form), new SubmitEvent("submit", { bubbles: true, cancelable: true, submitter: __nodeOrNull(submitter) }));
}

// MARK: - HTMLFormElement

// HTML §4.10.3
HTMLFormElement.prototype.submit = function submit() {
  _submitForm(this.handle);
};

HTMLFormElement.prototype.requestSubmit = function requestSubmit(submitter) {
  if (submitter !== undefined && submitter !== null) {
    if (!__isSubmitButton(submitter)) throw new TypeError("Not a submit button");
    if (submitter.form !== this) throw __domException("NotFoundError", "The button belongs to another form.");
  }
  _requestSubmit(this.handle, submitter ? submitter.handle : -1);
};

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
        return __handles(__selectIn(form, "button, fieldset, input, object, output, select, textarea").filter(function (field) { return field.type !== "image"; }));
      });
    });
  },
});

__defineOn([HTMLFormElement], "length", {
  get: function () { return this.elements.length; },
});

// HTML §4.10.18.3
__defineOn([HTMLButtonElement, HTMLFieldSetElement, HTMLInputElement, HTMLObjectElement, HTMLOutputElement, HTMLSelectElement, HTMLTextAreaElement], "form", {
  get: function () { return this.closest("form"); },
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
[["forms", "form"], ["images", "img"]].forEach(function (pair) {
  __defineOnDocument(pair[0], function () {
    return __nodeLists.ownedBy(__document, pair[0], function () {
      return __nodeLists.elements(function () { return _documentElementsByTagName(pair[1]); });
    });
  });
});

__defineOnDocument("links", function () {
  return __nodeLists.ownedBy(__document, "links", function () {
    return __nodeLists.elementsByAttribute(function () { return __handles(__selectIn(__document, "a[href], area[href]")); });
  });
});

// MARK: - CSS

// CSSOM §8.1 and CSS Conditional 3 §7.5
var CSS = Object.create({}, { [Symbol.toStringTag]: { value: "CSS" } });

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
