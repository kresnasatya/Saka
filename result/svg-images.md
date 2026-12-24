# SVG images draw instead of showing the broken image

The sponsor logos on ladybird.org showed `Broken_Image.png`. The cause was not CSP: the site sends no
`content-security-policy` header, and an image blocked by CSP never gets the broken image. The logos are
SVG files, and the only decoder was ImageIO, which cannot read SVG.

## Design decisions

| Decision | Chosen | Alternative |
|---|---|---|
| Renderer | Written in the engine | `NSImage`: smaller, but macOS only |
| Drawing | `SVGImage` keeps its paths and replays them during raster: sharp at any zoom | One bitmap at decode: cheaper per tile, but blurry when enlarged |
| Reading the file | `XMLTagScanner`, no tree | `HTMLParser` runs on the main actor, lowercases names, and adds `<html>` and `<body>` |
| Choosing the decoder | Content type; the `.svg` name only when there is none (`file://`) | Guessing from the bytes |

## Change

- `Parsing/XMLTagScanner.swift`: start and end tags in order. Malformed XML is an error, so the page
  shows the broken image.
- `Images/ImageFile.swift`: picks the SVG or the bitmap decoder. `Frame.decodeImage` calls it.
- `Images/SVG/`: `viewBox`, `width` and `height`, every path command, and `fill` (attribute or `style`),
  inherited through `<g>`.
- `BrowserImage.draw(on:in:rendering:)`: an image draws itself. Bitmaps still go to `Renderer.drawImage`.
- `Layouts/ObjectFit.swift`: an older bug, found while checking the result. The right and bottom edges
  were measured from the wrong side of the box, so every `<img>` was drawn too large and cut off.

## Not supported yet

Compared with macOS's own SVG drawing of the 42 sponsor files:

- `<style>` rules inside the file: those shapes are black (Antithesis, Gravwell, K15t, Sourcegraph).
- Gradients: those shapes are missing (FUTO, JetBrains, Lovable, Proton VPN, SerpApi).
- `transform`: those shapes are in the wrong place (K15t).
- `<rect>`, `<circle>`, `<polygon>`: missing (Gravwell, Sourcegraph).
- `fill-rule`, `stroke`, `opacity`, `preserveAspectRatio`, and `<use>` are ignored.

Inline `<svg>` in a page is not drawn.

## Tests

- `Images/SVGPathParserTests.swift`, `Images/SVGImageTests.swift`, `Images/ImageFileTests.swift`,
  `Parsing/XMLTagScannerTests.swift`: include damaged files, damaged path data, huge numbers, and
  100,000 nested groups.
- `Frame/SVGImageLoadTests.swift`: a page loads an SVG file, and a damaged one shows the broken image.
- `Layouts/ObjectFitTests.swift`: all five `object-fit` values.
