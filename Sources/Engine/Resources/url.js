// MARK: - URL

function URL(url, base) {
  var parts = _parseURL(String(url), base === undefined ? "" : String(base));
  if (parts.href === undefined) throw new TypeError("Invalid URL: " + url);
  for (var name in parts) this[name] = parts[name];
}

URL.prototype.toString = function () {
  return this.href;
};

URL.prototype.toJSON = URL.prototype.toString;
