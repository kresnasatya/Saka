# `:not()` works, and CSS can size images

On ladybird.org the sponsor cards showed white logos on a white page, stacked on top of each other. The
site hides the dark-theme set with `:root:not([data-theme=dark])` and sizes each logo with
`width: calc(var(--logo-height) * var(--logo-width))`. Saka supported neither.

## Design decisions

| Decision | Chosen | Alternative |
|---|---|---|
| `:not()` with an argument Saka cannot read | Drop the rule. Unknown pseudo-classes never match, so negating one would match every element | Treat it as "no match", as `:is()` does |
| `width` and `height` attributes on `<img>` | The weakest CSS declarations, as HTML §15.4.3 says, so `height: auto` wins without a special case | Track "unset" and `auto` apart in the computed style |
| `Length` | Pixels plus a percentage, so `calc(100% - 20px)` is one value | An enum of one or the other |
| Percentage `width` on blocks | Still ignored, as before | Applying it would move content on many pages: its own change |

## Change

- `Style/Selectors/NotSelector.swift`: selector lists, specificity, and `:hover` on an ancestor.
- `Parsing/CSSParser.swift`: a class, id, or attribute may follow a pseudo-class (`a:hover.big`). It was
  read as a descendant before. `:hover`, `:focus`, and `:focus-visible` also work with nothing in front.
- `Style/CalcExpression.swift`: `calc()` in `width`, `height`, and `max-width`, on every element.
- `Style/PresentationalHints.swift` and `Layouts/ImageSizing.swift`: the size of an `<img>`.

An `<img>` with both attributes and only `max-width` in CSS now keeps its `height` attribute, as in other
browsers. Pages use `height: auto` to keep the shape.

## Older bugs fixed on the way

- `Layouts/AspectRatio.swift`: a width taken from a height was divided by the ratio, not multiplied.
- `Browser/Browser.swift`: a window that needs more than 300 tiles never became idle after its first
  follow-up pass, so `SakaHeadless` waited 10 seconds on every frame.
- `SVGImageLoadTests` replaced every page load, so it could break network tests running beside it.

## Not supported yet

- `calc()` in margins, padding, and font sizes; `min()`, `max()`, and `clamp()`.
- The logos sit at the top left of their cards because `display: flex` is not supported.

## Tests

- `Style/NotSelectorTests.swift`, `Style/CalcExpressionTests.swift`, `Layouts/ImageSizingTests.swift`,
  `Browser/TileContinuationTests.swift`.
