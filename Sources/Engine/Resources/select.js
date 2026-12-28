// MARK: - HTMLOptionElement

// HTML §4.10.10
(function () {
  function selectOf(option) { return _selectOf(__handleOf(option)).map(__nodes.get)[0] || null; }

  __reflectBoolean([HTMLSelectElement], "multiple");
  __defineOn([HTMLOptionElement], "defaultSelected", {
    get: function () { return this.hasAttribute("selected"); },
    set: function (value) { this.toggleAttribute("selected", !!value); },
  });

  __defineOn([HTMLOptionElement], "text", {
    get: function () { return _optionText(__handleOf(this)); },
    set: function (value) { this.textContent = value; },
  });

  __defineOn([HTMLOptionElement], "value", {
    get: function () { return this.hasAttribute("value") ? this.getAttribute("value") : this.text; },
    set: function (value) { this.setAttribute("value", value); },
  });

  __defineOn([HTMLOptionElement], "label", {
    get: function () { return this.getAttribute("label") || this.text; },
    set: function (value) { this.setAttribute("label", value); },
  });

  __defineOn([HTMLOptionElement], "selected", {
    get: function () {
      var select = selectOf(this);
      return select ? _selectedOptions(__handleOf(select)).indexOf(__handleOf(this)) !== -1 : _isChecked(__handleOf(this));
    },
    set: function (value) { _setSelected(__handleOf(this), value ? 1 : 0); },
  });

  __defineOn([HTMLOptionElement], "index", {
    get: function () {
      var select = selectOf(this);
      return select ? _selectOptions(__handleOf(select)).indexOf(__handleOf(this)) : 0;
    },
  });

  __defineOn([HTMLOptionElement], "form", {
    get: function () {
      var select = selectOf(this);
      return select && select.form;
    },
  });

  // HTML §4.10.10 "Option(text, value, defaultSelected, selected)"
  function Option(text, value, defaultSelected, selected) {
    if (!new.target) throw new TypeError("Constructor Option requires 'new'");
    var option = __document.createElement("option");
    if (text !== undefined && String(text) !== "") option.append(String(text));
    if (value !== undefined) option.setAttribute("value", value);
    if (defaultSelected) option.setAttribute("selected", "");
    option.selected = !!selected;
    return option;
  }
  Reflect.defineProperty(Option, "prototype", { value: HTMLOptionElement.prototype, writable: false });
  Object.defineProperty(__globalThis, "Option", { value: Option, configurable: true, enumerable: false, writable: true });
})();

// MARK: - HTMLSelectElement

// HTML §4.10.7 and §2.6.4.3
(function () {
  function optionAt(select, index) {
    var handles = _selectOptions(__handleOf(select));
    return index >= 0 && index < handles.length ? __nodes.get(handles[index]) : null;
  }

  function add(select, option, before) {
    if (!(option instanceof HTMLOptionElement) && !(option instanceof HTMLOptGroupElement)) throw new TypeError("Not an option or a group of options");
    if (before !== undefined && before !== null && !(before instanceof HTMLElement)) before = optionAt(select, before | 0);
    if (!before) return void select.appendChild(option);
    if (before === select || !select.contains(before)) throw __domException("NotFoundError", "The place is not in this list.");
    if (before !== option) before.parentNode.insertBefore(option, before);
  }

  function remove(select, index) {
    var option = optionAt(select, index | 0);
    if (option) option.remove();
  }

  function setLength(select, length) {
    var known = _selectOptions(__handleOf(select));
    length = length >>> 0;
    if (length > 100000) return;
    known.slice(length).forEach(function (handle) { __nodes.get(handle).remove(); });
    if (length > known.length) select.append(...Array.from({ length: length - known.length }, function () { return __document.createElement("option"); }));
  }

  function put(select, index, option) {
    if (option === null || option === undefined) return remove(select, index);
    if (!(option instanceof HTMLOptionElement)) throw new TypeError("Not an option");
    var old = optionAt(select, index);
    if (old) return void old.parentNode.replaceChild(option, old);
    setLength(select, index);
    select.appendChild(option);
  }

  function selectedIndex(select) {
    var chosen = _selectedOptions(__handleOf(select));
    return chosen.length ? _selectOptions(__handleOf(select)).indexOf(chosen[0]) : -1;
  }

  __defineOn([HTMLSelectElement], "options", {
    get: function () {
      var select = this;
      __handleOf(select);
      return __nodeLists.ownedBy(select, "options", function () {
        return __nodeLists.options(select, function (index, option) { put(select, index, option); });
      });
    },
  });

  __defineOn([HTMLSelectElement], "selectedOptions", {
    get: function () {
      var select = this;
      __handleOf(select);
      return __nodeLists.ownedBy(select, "selectedOptions", function () {
        return __nodeLists.elementsByAttribute(function () { return _selectedOptions(__handleOf(select)); });
      });
    },
  });

  function defineOnBoth(name, property) {
    function through(find) {
      var found = { ...property };
      if (property.get) found.get = function () { return property.get(find(this)); };
      if (property.set) found.set = function (value) { property.set(find(this), value); };
      return found;
    }
    __defineOn([HTMLSelectElement], name, through(function (select) { return select; }));
    __defineOn([HTMLOptionsCollection], name, through(function (list) { return __nodeLists.stateOf(list).select; }));
  }

  defineOnBoth("length", { get: function (select) { return _selectOptions(__handleOf(select)).length; }, set: setLength });
  defineOnBoth("selectedIndex", { get: selectedIndex, set: function (select, index) { _setSelectedIndex(__handleOf(select), index | 0); } });

  __defineOn([HTMLSelectElement], "value", {
    get: function () {
      var option = _selectedOptions(__handleOf(this)).map(__nodes.get)[0];
      return option ? option.value : "";
    },
    set: function (value) {
      value = String(value);
      _setSelectedIndex(__handleOf(this), _selectOptions(__handleOf(this)).findIndex(function (handle) { return __nodes.get(handle).value === value; }));
    },
  });

  __defineOn([HTMLSelectElement], "type", { get: function () { return this.multiple ? "select-multiple" : "select-one"; } });

  __defineOn([HTMLSelectElement], "size", {
    get: function () {
      var number = /^[ \t\n\f\r]*\+?(\d+)/.exec(this.getAttribute("size") || "");
      return number && Number(number[1]) <= 2147483647 ? Number(number[1]) : 0;
    },
    set: function (value) { this.setAttribute("size", String(value >>> 0)); },
  });

  function define(constructor, methods) {
    Object.keys(methods).forEach(function (name) { __defineOn([constructor], name, { writable: true, value: methods[name] }); });
  }

  define(HTMLSelectElement, {
    item(index) {
      __needArguments(arguments, 1);
      return this.options.item(index);
    },

    namedItem(name) {
      __needArguments(arguments, 1);
      return this.options.namedItem(name);
    },

    add(option, before) {
      __handleOf(this);
      __needArguments(arguments, 1);
      add(this, option, before);
    },

    remove(index) {
      if (arguments.length === 0) return Element.prototype.remove.call(this);
      remove(this, index);
    },
  });

  define(HTMLOptionsCollection, {
    add(option, before) {
      var select = __nodeLists.stateOf(this).select;
      __needArguments(arguments, 1);
      add(select, option, before);
    },

    remove(index) {
      var select = __nodeLists.stateOf(this).select;
      __needArguments(arguments, 1);
      remove(select, index);
    },
  });
})();
