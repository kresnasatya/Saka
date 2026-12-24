# Scripts that load other scripts work

laravel.com answers Saka with Cloudflare's "Just a moment..." page. Its inline script crashed on
`document.getElementsByTagName`, and several more gaps behind that would have stopped it anyway. They are
all ordinary web features, so they were fixed as such; nothing in Saka knows about Cloudflare.

The challenge still does not pass. Its main script now loads and runs, then stops at `atob`, which Saka
does not have. Cloudflare lists custom browser engines as having limited support, so passing is not
guaranteed even with more features.

## Change

- `getElementsByTagName` on the document and on elements. `createElement` stores the tag in lowercase.
- `src`, `nonce` and `onerror` on elements. `appendChild` returns the child.
- External scripts fire `load` after they ran, or `error` when they could not be fetched or were blocked.
- A script starts once, when it is connected and has a `src`. The list of scripts that already ran is now
  cleared for each page; before, a script added on one page did not run again on the next.
- `Networking/ContentSecurityPolicy.swift` and its neighbours replace the old check, which only read
  headers that began with `default-src` and treated every word after it as an address.
- `location.protocol`, `host`, `hostname`, `port`, `pathname`, `search`, `origin`, and `history.state` and
  `history.replaceState`.
- A link that starts with `?` keeps the page's path.
- A stylesheet link keeps the address it was first loaded from, so `replaceState` cannot break a relative one.

## Not supported yet

- `getElementsByTagName` returns an array, like `children`. The spec returns a live collection, so a loop
  that removes elements until the list is empty never ends.
- The Content Security Policy does not cover inline scripts and styles, `eval`, hashes, `<meta>` policies,
  or the address a redirect ends at.
- The `nonce` attribute stays readable; browsers hide it.
- `history.pushState` and `popstate`.
- A second script element with an address that already ran on the page does not run and fires no event.

## Tests

`Scripting/GetElementsByTagNameTests`, `ScriptElementTests`, `LocationTests`, `HistoryReplaceStateTests`;
`Networking/ContentSecurityPolicyTests`; `Frame/ContentSecurityPolicyLoadTests` and `ChallengePageTests`,
which runs a shortened copy of the challenge page. `Support/ScriptedSite.swift` serves pages with headers.
