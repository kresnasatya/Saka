# Scripts can use `dataset`

MDN's theme script stopped at `document.documentElement.dataset`, which Saka did not have. Many sites
store their theme or state in `data-*` attributes this way.

## Change

- `element.dataset`: `data-user-id` is `dataset.userId`. Reading, writing, `delete`, `in` and `Object.keys`
  work, and a change restyles the page, so `[data-theme=dark]` rules apply at once.
- `element.removeAttribute`, which `delete` needs.
- `Resources/runtime.js`: `localStorage` and `dataset` share `__namedProperties`, the code that makes items
  look like properties.

## Limits

- `Object.keys(element.dataset)` is in alphabetical order. The spec asks for the order in the markup, which
  Saka does not keep.
- Removing `href` or `rel` from a stylesheet link does not take its styles away.

## Tests

`Scripting/DatasetTests.swift`.
