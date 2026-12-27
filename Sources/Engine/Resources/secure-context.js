// MARK: - Secure contexts

// HTML §8.1.3.5 "secure contexts"
Object.defineProperty(__globalThis, "isSecureContext", { configurable: true, enumerable: true, get: function () { return _isSecureContext(); } });
