// MARK: - Timers

var __timers = { __proto__: null };
var __timerHandleCounter = 0;

function __timerCallback(handler) {
  if (typeof handler === "function") return handler;
  var code = `${handler}`;
  return __allowsStringCompilation() ? function () { __runTimerCode(code); } : null;
}

function __addTimer(handler, args) {
  var callback = __timerCallback(handler);
  if (!callback) return 0;
  var handle = ++__timerHandleCounter;
  __timers[handle] = { callback: callback, args: args };
  return handle;
}

function __callTimer(timer) {
  if (timer) timer.callback.apply(__globalThis, timer.args);
}

__exposeFunctions(setTimeout, clearTimeout, setInterval, clearInterval);

function setTimeout(handler, time_delta, ...args) {
  var handle = __addTimer(handler, args);
  if (handle) __setTimeout(handle, Math.max(0, time_delta | 0));
  return handle;
}

function __queueTask(callback) {
  __setTimeout(__addTimer(callback, []), 0);
}

function clearTimeout(handle) {
  clearInterval(handle);
}

function __runSetTimeout(handle) {
  var timer = __timers[handle];
  delete __timers[handle];
  __callTimer(timer);
}

function setInterval(handler, time_delta, ...args) {
  var handle = __addTimer(handler, args);
  if (handle) __setInterval(handle, Math.max(4, time_delta | 0));
  return handle;
}

function clearInterval(handle) {
  delete __timers[handle];
  __clearInterval(handle);
}

function __runSetInterval(handle) {
  __callTimer(__timers[handle]);
}
