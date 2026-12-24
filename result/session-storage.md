# Sites can keep data for one tab with `sessionStorage`

Pages that used `sessionStorage` crashed, because Saka only had `localStorage`.

## Change

- `sessionStorage` works like `localStorage`, with its own 5 MB for each site.
- Each tab has its own items. They survive a reload and a visit to another site, are gone when the tab
  closes, and are never written to disk.
- `storage` events for it reach only frames of the same site in the same tab.
- The two share their code: `StorageKind` says which one a call is for, and `StorageStore` is what
  `LocalStorage` and `SessionStorage` have in common. `BrowserTab` owns its `SessionStorage`.

## Tests

`Scripting/SessionStorageTests.swift`.
