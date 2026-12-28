// MARK: - Base64

var __BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

// HTML §8.3 btoa: each character stands for one byte, so none may be above U+00FF.
function btoa(data) {
  if (arguments.length === 0) throw new TypeError("btoa needs an argument");
  data = String(data);
  if (/[^\u0000-\u00ff]/.test(data)) {
    throw __domException("InvalidCharacterError", "The string has a character that does not fit in one byte.");
  }
  var output = "";
  for (var i = 0; i < data.length; i += 3) {
    var left = data.length - i;
    var bits = (data.charCodeAt(i) << 16) | (data.charCodeAt(i + 1) << 8) | data.charCodeAt(i + 2);
    output += __BASE64[bits >> 18] + __BASE64[(bits >> 12) & 63];
    output += left > 1 ? __BASE64[(bits >> 6) & 63] : "=";
    output += left > 2 ? __BASE64[bits & 63] : "=";
  }
  return output;
}

__exposeFunctions(atob, btoa);

// HTML §8.3 atob, with the forgiving-base64 decode of Infra §7: whitespace and missing
// padding are accepted, and bits left over at the end are dropped.
function atob(data) {
  if (arguments.length === 0) throw new TypeError("atob needs an argument");
  data = String(data).replace(/[\t\n\f\r ]+/g, "");
  if (data.length % 4 === 0) data = data.replace(/={1,2}$/, "");
  if (data.length % 4 === 1 || /[^A-Za-z0-9+\/]/.test(data)) {
    throw __domException("InvalidCharacterError", "The string is not valid base64.");
  }
  var output = "";
  var buffer = 0;
  var bitCount = 0;
  for (var i = 0; i < data.length; i++) {
    buffer = ((buffer << 6) | __BASE64.indexOf(data[i])) & 0xfff;
    bitCount += 6;
    if (bitCount >= 8) {
      bitCount -= 8;
      output += String.fromCharCode((buffer >> bitCount) & 255);
    }
  }
  return output;
}
