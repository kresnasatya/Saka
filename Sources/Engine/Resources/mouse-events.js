// MARK: - UIEvent

// UI Events §3.2.1
__exposeClass(class UIEvent extends Event {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    var state = __eventState(this);
    state.view = __checkedView(init.view);
    state.detail = init.detail | 0;
    state.which = init.which;
    state.locks = __lockNames.filter(function (name) { return init["modifier" + name]; });
  }

  // UI Events §7.1: a key gives its number, and a mouse button its position plus one.
  get which() {
    var state = __eventState(this);
    if (state.which !== undefined) return state.which >>> 0;
    if (state.keyboard) return state.keyboard.charCode || state.keyboard.keyCode;
    return state.mouse ? state.mouse.button + 1 : 0;
  }

  // UI Events §6.1.1
  initUIEvent(type, bubbles = false, cancelable = false, view = null, detail = 0) {
    __needArguments(arguments, 1);
    view = __checkedView(view);
    if (__initializeEvent(this, type, bubbles, cancelable)) Object.assign(__eventState(this), { view: view, detail: detail | 0 });
  }
});

// UI Events §3.5.3
var __lockNames = ["AltGraph", "CapsLock", "Fn", "FnLock", "Hyper", "NumLock", "ScrollLock", "Super", "Symbol", "SymbolLock"];

function __hasModifier(event, key) {
  key = `${key}`;
  if (__eventState(event).locks.indexOf(key) !== -1) return true;
  return !!({ __proto__: null, Alt: event.altKey, Control: event.ctrlKey, Meta: event.metaKey, Shift: event.shiftKey })[key];
}

function __checkedView(view) {
  if (view !== undefined && view !== null && view !== __globalThis) throw new TypeError("The view must be a window");
  return view || null;
}

// MARK: - MouseEvent

// Pointer Events 4 §11.1 and CSSOM View §10
__exposeClass(class MouseEvent extends UIEvent {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    var state = __eventState(this);
    state.mouse = {
      clientX: __finite(init.clientX), clientY: __finite(init.clientY), screenX: __finite(init.screenX), screenY: __finite(init.screenY),
      movementX: __finite(init.movementX), movementY: __finite(init.movementY), button: init.button << 16 >> 16, buttons: init.buttons & 0xffff,
      ctrlKey: !!init.ctrlKey, shiftKey: !!init.shiftKey, altKey: !!init.altKey, metaKey: !!init.metaKey,
    };
    state.related = init.relatedTarget || null;
  }

  // DOM §2.9: a listener outside a shadow tree sees its host.
  get relatedTarget() {
    var state = __eventState(this), seenFrom = state.currentTarget || state.target;
    return state.related && __isTreeNode(state.related) && __isTreeNode(seenFrom) ? __retarget(state.related, seenFrom) : state.related;
  }

  get x() { return this.clientX; }
  get y() { return this.clientY; }
  get pageX() { return __wholeIn(this, this.clientX + scrollX); }
  get pageY() { return __wholeIn(this, this.clientY + scrollY); }
  get offsetX() { return __wholeIn(this, __offsetInTarget(this, "X", "left", "clientLeft")); }
  get offsetY() { return __wholeIn(this, __offsetInTarget(this, "Y", "top", "clientTop")); }
  get layerX() { return __wholeIn(this, __offsetInLayer(this, "X", "left")); }
  get layerY() { return __wholeIn(this, __offsetInLayer(this, "Y", "top")); }

  // Pointer Events 4 §16.1
  initMouseEvent(type, bubbles = false, cancelable = false, ...rest) {
    __needArguments(arguments, 1);
    var [view, detail, screenX, screenY, clientX, clientY, ctrlKey, altKey, shiftKey, metaKey, button, relatedTarget] = rest;
    view = __checkedView(view);
    if (!__initializeEvent(this, type, bubbles, cancelable)) return;
    Object.assign(__eventState(this), {
      view: view, detail: detail | 0, related: relatedTarget || null,
      mouse: {
        clientX: clientX | 0, clientY: clientY | 0, screenX: screenX | 0, screenY: screenY | 0, movementX: 0, movementY: 0, button: button << 16 >> 16, buttons: 0,
        ctrlKey: !!ctrlKey, shiftKey: !!shiftKey, altKey: !!altKey, metaKey: !!metaKey,
      },
    });
  }

  // UI Events §3.5.3
  getModifierState(key) {
    __needArguments(arguments, 1);
    return __hasModifier(this, key);
  }
});

// MARK: - PointerEvent

// Pointer Events 4 §3.1
__exposeClass(class PointerEvent extends MouseEvent {
  constructor(type, init) {
    super(...arguments);
    init = init || {};
    var state = __eventState(this);
    state.pointer = {
      pointerId: init.pointerId | 0, width: init.width === undefined ? 1 : __finite(init.width), height: init.height === undefined ? 1 : __finite(init.height),
      pressure: __finite(init.pressure), tangentialPressure: __finite(init.tangentialPressure), tiltX: init.tiltX | 0, tiltY: init.tiltY | 0, twist: init.twist | 0,
      altitudeAngle: init.altitudeAngle === undefined ? Math.PI / 2 : __finite(init.altitudeAngle), azimuthAngle: __finite(init.azimuthAngle),
      pointerType: init.pointerType === undefined ? "" : String(init.pointerType), isPrimary: !!init.isPrimary,
    };
    state.coalesced = Array.from(init.coalescedEvents || []);
    state.predicted = Array.from(init.predictedEvents || []);
  }

  getCoalescedEvents() { return __eventState(this).coalesced.slice(); }
  getPredictedEvents() { return __eventState(this).predicted.slice(); }
});

(function () {
  function expose(constructor, names, read) {
    names.split(" ").forEach(function (name) {
      Object.defineProperty(constructor.prototype, name, { configurable: true, enumerable: true, get: function () { return read(__eventState(this), name); } });
    });
    Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: constructor.name });
  }
  expose(UIEvent, "view detail", function (state, name) { return state[name]; });
  expose(MouseEvent, "clientX clientY screenX screenY movementX movementY button buttons ctrlKey shiftKey altKey metaKey", function (state, name) { return state.mouse[name]; });
  expose(PointerEvent, "pointerId width height pressure tangentialPressure tiltX tiltY twist altitudeAngle azimuthAngle pointerType isPrimary", function (state, name) { return state.pointer[name]; });
})();

function __finite(value) {
  value = value === undefined ? 0 : Number(value);
  if (!isFinite(value)) throw new TypeError("The value must be a finite number");
  return value;
}

function __offsetInTarget(event, axis, edge, border) {
  var target = __eventState(event).target;
  if (!(target instanceof Element)) return event["page" + axis];
  return event["client" + axis] - target.getBoundingClientRect()[edge] - target[border];
}

function __offsetInLayer(event, axis, edge) {
  for (var node = __eventState(event).target; node; node = __parentForEvent(node, true)) {
    if (node instanceof Element && !/^(static)?$/.test(_computedStyle(__handleOf(node), "position"))) return event["client" + axis] - node.getBoundingClientRect()[edge];
  }
  return event["page" + axis];
}

// Pointer Events 4 §3.3.12.2: a click has whole coordinates. Saka gives them to all mouse events.
function __wholeIn(event, value) {
  return __eventState(event).isWhole ? Math.floor(value) : value;
}

// DOM §4.8 "retarget"
function __retarget(node, other) {
  for (;;) {
    var root = node.getRootNode();
    if (!__isShadowRoot(root) || __isAround(root, other)) return node;
    node = __nodes.get(_shadowHost(__handleOf(root)));
  }
}

function __isAround(root, node) {
  for (; node; node = __parentForEvent(node, true)) if (node === root) return true;
  return false;
}

// MARK: - Mouse input

var __mouse = (function () {
  var last = null;

  function make(type, message, more) {
    var isPointer = /^pointer/.test(type), isClick = type === "click", isBorder = /(enter|leave)$/.test(type);
    var place = isPointer ? Number : Math.floor;
    var init = Object.assign({
      bubbles: !isBorder, cancelable: !isBorder, composed: !isBorder, view: __globalThis, detail: message.detail,
      clientX: place(message.clientX), clientY: place(message.clientY), screenX: place(message.screenX), screenY: place(message.screenY), button: message.button, buttons: message.buttons,
      shiftKey: message.modifiers & 1, ctrlKey: message.modifiers & 2, altKey: message.modifiers & 4, metaKey: message.modifiers & 8,
    }, more);
    // Pointer Events 4 §3.3.12: a click has only the id and the type of its pointer.
    if (isPointer) Object.assign(init, { pointerId: 1, pointerType: "mouse", isPrimary: true, pressure: message.buttons ? 0.5 : 0 });
    var event = new (isPointer || isClick ? PointerEvent : MouseEvent)(type, init);
    __eventState(event).isWhole = !isPointer;
    return event;
  }

  // UI Events §5.2.3
  function movement(message) {
    var place = message.type === "mousemove" ? Math.floor : Number;
    var moved = last ? { movementX: place(message.screenX) - place(last.x), movementY: place(message.screenY) - place(last.y) } : {};
    if (message.type === "mousemove") last = { x: message.screenX, y: message.screenY };
    return moved;
  }

  function around(node) {
    var found = [];
    for (; node; node = __parentForEvent(node, true)) if (node instanceof Element) found.push(node);
    return found;
  }

  return {
    send: function (handle, message, isTrusted) {
      var more = /move$/.test(message.type) ? movement(message) : {};
      if (message.type === "click") more = isTrusted && message.detail ? { pointerId: 1, pointerType: "mouse" } : { pointerId: -1 };
      var event = make(message.type, message, more);
      return isTrusted ? __fire(__nodes.get(handle), event) : __dispatch(__nodes.get(handle), event);
    },

    // Pointer Events 4 §11.3 "Mouse Event Order"
    cross: function (from, to, message) {
      var left = __nodeOrNull(from), entered = __nodeOrNull(to);
      var leftAll = around(left), enteredAll = around(entered);
      function send(node, type, related) {
        __fire(node, make(type, message, { relatedTarget: related, button: /^pointer/.test(type) ? -1 : 0 }));
      }
      ["pointer", "mouse"].forEach(function (kind) {
        if (!left) return;
        send(left, kind + "out", entered);
        leftAll.forEach(function (node) { if (enteredAll.indexOf(node) === -1) send(node, kind + "leave", entered); });
      });
      ["pointer", "mouse"].forEach(function (kind) {
        if (!entered) return;
        send(entered, kind + "over", left);
        enteredAll.slice().reverse().forEach(function (node) { if (leftAll.indexOf(node) === -1) send(node, kind + "enter", left); });
      });
    },
  };
})();

// HTML §4.10.5.5 "Common event behaviors"
function __dispatchTyping(handle) {
  __fire(__nodes.get(handle), new Event("input", { bubbles: true, composed: true }));
}

function __dispatchChange(handle) {
  __dispatchTyping(handle);
  __fire(__nodes.get(handle), new Event("change", { bubbles: true }));
}

(function () {
  var types = [];
  ["pointer", "mouse"].forEach(function (kind) {
    ["down", "up", "move", "over", "out", "enter", "leave"].forEach(function (what) { types.push(kind + what); });
  });
  types = types.concat("dblclick", "change", "input", "invalid");
  [Document.prototype, __globalThis].concat(__pageElements.map(function (constructor) { return constructor.prototype; })).forEach(function (object) {
    __defineHandlers(object, types.filter(function (type) { return !("on" + type in object); }));
  });
})();

// MARK: - click()

// HTML §6.5
(function () {
  var clicking = new WeakSet();
  HTMLElement.prototype.click = function click() {
    if (clicking.has(this)) return;
    clicking.add(this);
    try { _clickElement(__handleOf(this)); } finally { clicking.delete(this); }
  };
})();

// HTML §4.10.5.4 "checked"
__defineOn([HTMLInputElement], "checked", {
  get: function () { return _isChecked(__handleOf(this)); },
  set: function (value) { _setChecked(__handleOf(this), !!value); },
});

// MARK: - Box sizes

// CSSOM View §6 and §7
[[HTMLElement, "offsetWidth", 0], [HTMLElement, "offsetHeight", 1], [Element, "clientWidth", 2], [Element, "clientHeight", 3], [Element, "clientLeft", 4], [Element, "clientTop", 5]].forEach(function (item) {
  __defineOn([item[0]], item[1], { get: function () { return _boxSizes(__handleOf(this))[item[2]]; } });
});

// CSSOM View §4
Object.defineProperty(__globalThis, "devicePixelRatio", { configurable: true, enumerable: true, get: function () { return _devicePixelRatio(); } });
