# Sites can remember things with `localStorage`

Pages that read a saved theme or setting crashed with `Can't find variable: localStorage`.

## Change

- `localStorage` with `getItem`, `setItem`, `removeItem`, `clear`, `key` and `length`. Items also work as
  properties, such as `localStorage.theme`.
- Each origin (scheme, host and port) has its own items. All local files share one set. Pages without an
  origin, such as `about:blank` and `data:`, get a `SecurityError`.
- Other open pages of the same origin get a `storage` event, in any tab or window.
- The app saves to `Application Support/Saka/LocalStorage`, one JSON file per origin, half a second after
  a change and again when it quits. `SakaHeadless` and the tests keep items in memory only.
- A site can store 5 MB. More throws `QuotaExceededError` and leaves the old value.

The code is in `Scripting/`: `StorageArea` holds one origin's items, `LocalStorage` keeps and saves them,
`StorageBridge` connects them to JavaScript, and `StorageListeners` sends the events.

## Limits

- A crash can lose the last half second of changes.
- A character outside ASCII counts as 3 to 6 bytes toward the 5 MB.
- There is no way to clear a site's data in the app yet.
- A frame from another site inside a page uses the same storage as when that site is opened directly.
- No `sessionStorage`, and no `window.onstorage`; use `addEventListener`.

## Tests

`Scripting/LocalStorageScriptTests.swift` covers what a page sees, and `Scripting/LocalStorageTests.swift`
covers restarts, damaged files, and the size limit.
