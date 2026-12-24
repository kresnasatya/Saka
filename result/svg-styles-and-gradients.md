# SVG images use their own styles, gradients, and clips

Several logos on ladybird.org were black or missing pieces. SVG files keep colors in `<style>` rules and
gradients, which Saka skipped. All 42 sponsor files now match macOS's own SVG drawing, compared by eye.
The one difference is in Saka's favor: macOS leaves out the name in the light SerpApi logo.

## Design decisions

| Decision | Chosen | Alternative |
|---|---|---|
| Reading the file | A flat list of elements in document order: a gradient or clip may come after its use | Drawing while scanning, as before, which cannot look ahead |
| `<style>` | The engine's own `CSSParser` and selectors, over a `StyleSnapshot` made from the SVG | A second, smaller CSS parser |
| Transforms | Applied to the path points, which is exact for lines and curves | Renderer state for each shape |
| Gradients under a transform | The shape is moved into the gradient's space, so a circle can become an ellipse | Moving the gradient's points, wrong once it stretches |
| Fill rule | Part of `BrowserPath`, so filling and clipping both follow it | An extra argument on every drawing call |

`transform`, `clip-path`, opacity, and `fill-rule` were not in the request but were needed: Lovable draws
gradients across the whole logo and cuts them to a heart, Antithesis rotates its square, and FUTO cuts the
hole in its O with `evenodd`.

## Change

- `Images/SVG/`: `SVGDocument`, `SVGStylesheet`, `SVGState`, `SVGPaint` (was `SVGFill`), `SVGReference`,
  `SVGGradient`, `SVGOutline`, `SVGTransformList`.
- `Geometry/BrowserPath.swift`: exact bounds, transforming, and `fillRule`.
- `Renderer.clip(to: BrowserPath)`.
- `HasSelector` numbers its instances under a lock, because images are read off the main thread.

## Not supported yet

- Strokes, `<circle>`, `<ellipse>`, `<line>`, `<polyline>`, `<use>`, `<text>`, patterns, masks, and filters.
- `spreadMethod`: the last color always continues. `clipPathUnits="objectBoundingBox"`: the clip is ignored.
- `opacity` on a group is multiplied into its shapes, so overlapping shapes show through each other.
- In `<style>`: `@media` rules other than `screen`, and `:has()`.

## Tests

`Images/SVGStylesheetTests.swift`, `Images/SVGShapeTests.swift`, `Images/SVGGradientTests.swift`: include
broken values, reference loops, transforms that overflow, and 50,000 nested clips.
