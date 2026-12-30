// MARK: - innerText

// HTML §3.2.7
__defineOn([HTMLElement], "innerText", {
  get: function () {
    if (this.getRootNode({ composed: true }) !== __document || getComputedStyle(this).display === "none") return this.textContent;
    // CSS Containment 2 §4.5
    if (_skipsContents(__handleOf(this), true)) return "";
    var pieces = [];
    __childNodesOf(this).forEach(function (child) { __renderedText(child, this, pieces); }, this);
    return __joinRendered(pieces);
  },
  set: function (value) {
    var nodes = [];
    (value === null ? "" : String(value)).split(/\r\n|\n|\r/).forEach(function (line, index) {
      if (index > 0) nodes.push(document.createElement("br"));
      if (line) nodes.push(document.createTextNode(line));
    });
    this.replaceChildren(...nodes);
  },
});

// HTML §3.2.7 "rendered text collection steps": a number stands for that many required line breaks.
function __renderedText(node, parent, pieces) {
  if (node instanceof Text) {
    var style = getComputedStyle(parent);
    if (style.visibility === "visible") pieces.push({ text: node.textContent, keepsSpace: /^pre/.test(style.whiteSpace) });
    return;
  }
  if (!(node instanceof Element)) return;
  if (node instanceof HTMLBRElement) return void pieces.push({ text: "\n", keepsSpace: true });
  var display = getComputedStyle(node).display;
  if (display === "none") return;
  var breaks = node instanceof HTMLParagraphElement ? 2 : /^(block|flex|grid|table|list-item|flow-root)$/.test(display) ? 1 : 0;
  if (breaks) pieces.push(breaks);
  if (!_skipsContents(__handleOf(node), false)) __childNodesOf(node).forEach(function (child) { __renderedText(child, node, pieces); });
  if (breaks) pieces.push(breaks);
}

// CSS Text 3 §4.1.1: spaces at the edge of a line go, and others become one.
function __joinRendered(pieces) {
  var text = "", breaks = 0, isSpacePending = false;
  pieces.forEach(function (piece) {
    if (typeof piece === "number") {
      breaks = Math.max(breaks, piece);
      isSpacePending = false;
      return;
    }
    var shown = piece.keepsSpace ? piece.text : piece.text.replace(/[ \t\n\r]+/g, " ");
    if (!piece.keepsSpace) {
      var isLineStart = breaks > 0 || text === "" || text[text.length - 1] === "\n";
      if (shown[0] === " ") {
        shown = shown.slice(1);
        isSpacePending = true;
      }
      if (isLineStart) isSpacePending = false;
    } else if (piece.text[0] === "\n") {
      isSpacePending = false;
    }
    if (!shown) return;
    if (breaks && text) text += "\n".repeat(breaks);
    breaks = 0;
    if (isSpacePending) text += " ";
    isSpacePending = !piece.keepsSpace && shown[shown.length - 1] === " ";
    text += isSpacePending ? shown.slice(0, -1) : shown;
  });
  return text;
}
