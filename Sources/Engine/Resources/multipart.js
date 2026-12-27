// MARK: - multipart/form-data

var __multipart = (function () {
  function escaped(text) {
    return text.replace(/\n/g, "%0A").replace(/\r/g, "%0D").replace(/"/g, "%22");
  }

  function unescaped(text) {
    return text.replace(/%0A/g, "\n").replace(/%0D/g, "\r").replace(/%22/g, '"');
  }

  function decoded(bytes) {
    return new __TextDecoder("utf-8", { ignoreBOM: true }).decode(bytes);
  }

  function find(bytes, wanted, from) {
    for (var i = bytes.indexOf(wanted[0], from); i !== -1; i = bytes.indexOf(wanted[0], i + 1)) {
      var length = 1;
      while (length < wanted.length && bytes[i + length] === wanted[length]) length++;
      if (length === wanted.length) return i;
    }
    return -1;
  }

  function fail() {
    throw new TypeError("The body is not a form");
  }

  function parameter(text, name) {
    var found = new RegExp(";[\\t ]*" + name + "=(?:\"([^\"]*)\"|([^;\\s\"]+))", "i").exec(text);
    return found ? found[1] === undefined ? found[2] : found[1] : undefined;
  }

  function entry(head, body) {
    var headers = new Map(head.split("\r\n").map(function (line) {
      var colon = line.indexOf(":");
      return [line.slice(0, colon).trim().toLowerCase(), line.slice(colon + 1).trim()];
    }));
    var disposition = headers.get("content-disposition") || "", name = parameter(disposition, "name"), filename = parameter(disposition, "filename");
    if (!/^form-data[\t ]*;/i.test(disposition) || name === undefined) fail();
    if (filename === undefined) return [unescaped(name), decoded(body)];
    return [unescaped(name), __files.make(body.slice(), __blobs.normalizedType(headers.get("content-type") || "text/plain"), unescaped(filename), Date.now())];
  }

  return {
    // HTML §4.10.22.8 and RFC 7578 §4
    encode: function (entries) {
      var boundary = "----SakaFormBoundary" + _randomBytes(16).map(function (byte) { return byte.toString(16).padStart(2, "0"); }).join("");
      var parts = [];
      entries.forEach(function (pair) {
        var head = "--" + boundary + "\r\nContent-Disposition: form-data; name=\"" + escaped(__forms.withLineBreaks(pair[0])) + "\"";
        if (__files.has(pair[1])) {
          head += "; filename=\"" + escaped(__files.check(pair[1]).name) + "\"\r\nContent-Type: " + (__blobs.check(pair[1]).type || "application/octet-stream");
          parts.push(head + "\r\n\r\n", pair[1], "\r\n");
        } else {
          parts.push(head + "\r\n\r\n" + __forms.withLineBreaks(pair[1]) + "\r\n");
        }
      });
      parts.push("--" + boundary + "--\r\n");
      return { type: "multipart/form-data; boundary=" + boundary, bytes: __blobs.join(parts, false) };
    },

    // Fetch §5.3 "formData()" and RFC 7578 §4
    decode: function (bytes, type) {
      var boundary = parameter(type, "boundary");
      if (!boundary) fail();
      var mark = __utf8Bytes("\r\n--" + boundary), blank = __utf8Bytes("\r\n\r\n"), entries = [];
      var position = find(bytes, mark.subarray(2), 0) === 0 ? mark.length - 2 : fail();
      while (!(bytes[position] === 45 && bytes[position + 1] === 45)) {
        if (bytes[position] !== 13 || bytes[position + 1] !== 10) fail();
        var start = find(bytes, blank, position), end = start === -1 ? -1 : find(bytes, mark, start + 4);
        if (end === -1) fail();
        entries.push(entry(decoded(bytes.subarray(position + 2, Math.max(start, position + 2))), bytes.subarray(start + 4, end)));
        position = end + mark.length;
      }
      return entries;
    },
  };
})();
