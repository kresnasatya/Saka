// MARK: - Properties of fields

// HTML §2.6.1 "limited to only non-negative numbers"
[["maxLength", "maxlength"], ["minLength", "minlength"]].forEach(function (pair) {
  __defineOn([HTMLInputElement, HTMLTextAreaElement], pair[0], {
    get: function () {
      var digits = /^[\t\n\f\r ]*(?:\+?(\d+)|-0+(?!\d))/.exec(this.getAttribute(pair[1]) || "");
      var number = digits ? +(digits[1] || 0) : -1;
      return number <= 0x7fffffff ? number : -1;
    },
    set: function (value) {
      if ((value |= 0) < 0) throw __domException("IndexSizeError", "A length cannot be negative.");
      this.setAttribute(pair[1], String(value));
    },
  });
});

// HTML §4.10.3, §4.10.5, §4.10.6, §4.10.7 and §4.10.11
__reflectBoolean([HTMLInputElement, HTMLTextAreaElement, HTMLSelectElement], "required");
__reflectBoolean([HTMLInputElement, HTMLTextAreaElement], "readOnly", "readonly");
__reflectBoolean([HTMLFormElement], "noValidate", "novalidate");
__reflectBoolean([HTMLInputElement, HTMLButtonElement], "formNoValidate", "formnovalidate");
__reflectText([HTMLInputElement, HTMLTextAreaElement], "placeholder");

// HTML §4.10.19.2
__reflectText([HTMLInputElement, HTMLTextAreaElement], "dirName", "dirname");

["pattern", "min", "max", "step"].forEach(function (name) { __reflectText([HTMLInputElement], name); });
