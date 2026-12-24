# The rule after `@import` is no longer lost

A stylesheet starting with `@charset "utf-8";` or `@import …;` lost its first rule. When `CSSParser` meets
something it cannot read, it skips to the next `{` or `}`. These lines have no block, so the skip reached
into the next rule and removed it.

## Change

- `Parsing/CSSParser.swift`: an at-rule Saka does not use is skipped on its own, to its `;` or past its
  block (CSS Syntax 3 §5.5.2). Strings, `url(…)`, and comments are stepped over, because a Google Fonts
  address has semicolons in it: `family=Inter:wght@400;700`.
- Inside `@media`, the skip also stops at the closing `}`. It ran past it before, so the rules after the
  `@media` block were treated as part of it.
- A broken `@keyframes` no longer leaks its remaining steps out as normal rules.

## Not supported yet

- The stylesheet named by `@import` is still not loaded.
- The rules inside `@layer { … }` and `@supports { … }` are still skipped.

## Tests

`Parsing/AtRuleRecoveryTests.swift`: also unfinished at-rules at the end of a file.
