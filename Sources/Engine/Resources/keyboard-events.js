// MARK: - KeyboardEvent

// UI Events §3.5.1 and §7.2
__exposeClass(class KeyboardEvent extends UIEvent {
  constructor(type, init = null) {
    super(...arguments);
    init = init || {};
    __eventState(this).keyboard = {
      key: init.key === undefined ? "" : `${init.key}`, code: init.code === undefined ? "" : `${init.code}`, location: init.location >>> 0,
      ctrlKey: !!init.ctrlKey, shiftKey: !!init.shiftKey, altKey: !!init.altKey, metaKey: !!init.metaKey,
      repeat: !!init.repeat, isComposing: !!init.isComposing, charCode: init.charCode >>> 0, keyCode: init.keyCode >>> 0,
    };
  }

  // UI Events §6.1.2
  initKeyboardEvent(type, bubbles = false, cancelable = false, view = null, key = "", location = 0, ctrlKey = false, altKey = false, shiftKey = false, metaKey = false) {
    __needArguments(arguments, 1);
    view = __checkedView(view);
    key = `${key}`;
    if (!__initializeEvent(this, type, bubbles, cancelable)) return;
    var state = __eventState(this);
    state.view = view;
    Object.assign(state.keyboard, { key: key, location: location >>> 0, ctrlKey: !!ctrlKey, altKey: !!altKey, shiftKey: !!shiftKey, metaKey: !!metaKey });
  }

  getModifierState(key) {
    __needArguments(arguments, 1);
    return __hasModifier(this, key);
  }
});

(function () {
  ["key", "code", "location", "ctrlKey", "shiftKey", "altKey", "metaKey", "repeat", "isComposing", "charCode", "keyCode"].forEach(function (name) {
    Object.defineProperty(KeyboardEvent.prototype, name, { configurable: true, enumerable: true, get: function () { return __eventState(this).keyboard[name]; } });
  });
  Object.defineProperty(KeyboardEvent.prototype, Symbol.toStringTag, { configurable: true, value: "KeyboardEvent" });
  ["STANDARD", "LEFT", "RIGHT", "NUMPAD"].forEach(function (name, value) {
    [KeyboardEvent, KeyboardEvent.prototype].forEach(function (object) { Object.defineProperty(object, "DOM_KEY_LOCATION_" + name, { enumerable: true, value: value }); });
  });
})();

// MARK: - Keyboard input

function __sendKey(handle, message) {
  return __fire(__nodes.get(handle), new KeyboardEvent(message.type, {
    bubbles: true, cancelable: true, composed: true, view: __globalThis, key: message.key, code: message.code, location: message.location, repeat: message.repeat,
    shiftKey: message.modifiers & 1, ctrlKey: message.modifiers & 2, altKey: message.modifiers & 4, metaKey: message.modifiers & 8, modifierCapsLock: message.modifiers & 16,
    charCode: message.charCode, keyCode: message.keyCode,
  }));
}
