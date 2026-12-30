// MARK: - document.createEvent

// DOM §4.5 "createEvent": only these old names count, and only where Saka has the class.
(function () {
  var classes = {
    __proto__: null, customevent: CustomEvent, event: Event, events: Event, hashchangeevent: HashChangeEvent, htmlevents: Event, keyboardevent: KeyboardEvent, messageevent: MessageEvent,
    mouseevent: MouseEvent, mouseevents: MouseEvent, storageevent: StorageEvent, svgevents: Event, uievent: UIEvent, uievents: UIEvent,
  };

  Document.prototype.createEvent = function createEvent(name) {
    __needDocument(this);
    __needArguments(arguments, 1);
    var constructor = classes[`${name}`.toLowerCase()];
    if (!constructor) throw __domException("NotSupportedError", "There is no such kind of event.");
    var event = new constructor("");
    __eventState(event).isInitialized = false;
    return event;
  };
})();
