# Pages can use base64 and log warnings

Scripts that called `atob`, `btoa`, `console.warn` or `console.error` crashed, because Saka had none of
them. MDN stopped inside its own error handling, and Cloudflare's challenge script stopped at `atob`.

## Change

All in `Resources/runtime.js`:

- `atob` and `btoa`. `atob` accepts whitespace and missing padding, as the standard asks. Bad input throws
  `InvalidCharacterError`.
- `console.warn` and `console.error`, printed with `[warn]` and `[error]` in front.
- `console.log` prints every argument; it used to print only the first. A value that cannot be turned into
  text no longer stops the page.

## Not supported yet

- `%s` and the other format codes in console messages, and `console.info`, `debug`, `table` and the rest.
- `localStorage`, the next thing MDN asks for.

## Tests

`Scripting/Base64Tests.swift` and `Scripting/ConsoleTests.swift`.
