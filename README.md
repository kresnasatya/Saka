# Saka

Saka is a web browser build with Swift. This web browser use in-house rendering engine (build from scratch) and JavaScriptCore. The rendering engine foundation start from [Browser Engineering book](https://browser.engineering).

This project comes from curiosity to make a browser engine with Swift programming language. Mostly, we use browsers that engine build with C/C++ programming language in real-world use case. In 2012 (according to Wikipedia), there's new browser engine called Servo is built in Rust programming language.

There are three reasons why I want to make the toy browser engine with Swift programming language:

1. Curiousity and learning how hard it is make the browser engine.

2. Getting familiar with Swift programming language and it's paradigm. Then, use it to build browser engine.

3. SwiftUI for showing the result in desktop app. So, I don't need to waste my time to seeking the GUI desktop engine.

## What It Covers

Saka follows the Browser Engineering chapters. I have made the project called [Brownie](https://github.com/kresnasatya/brownie). It's a browser engine with Python (the code provided by Browser Engineering book - I just follow and make some fixes). Thanks to the Artificial Intelligence - LLM, the process of porting the Python code into Swift much easier.

The process divided into 4 parts:

- [x] ch01-10 - It covers Chapter 1 (Downloading Web Pages) to Chapter 10 (Keeping Data Private)

- [x] ch11-14 - It covers Chapter 11 (Adding Visual Effects) to Chapter 14 (Making Content Accessible)

- [x] ch15 - It covers Chapter 15 (Supporting Embedded Content)

- [x] ch16 - It covers Chapter 16 (Reusing Previous Computation)

## Domain Architecture

- **Browser**: The window and its tabs: `Browser` schedules frames and rasterizing, `BrowserTab` handles navigation and history.
- **Frame**: One document on screen, the page itself or an iframe: loading, the style, layout, and paint passes, input, and the state each pass keeps.
- **Geometry**: Points, rectangles, edges, paths, and scale. Used everywhere, depends on nothing.
- **Images**: Which images to load and when, and the broken image picture.
- **Parsing**: Turns text into trees. Holds the DOM tree and its `NodeID`.
- **Style**: `ComputedStyle` parsing and cascade, media features, inline style, text direction, whitespace, forced colors.
- **Style/Selectors**: It holds the matching machinery (tag/class/id/descendant/has/RuleIndex).
- **Layouts**: Geometry/layout: block, inline, line, text, input, button layout + arena storage (`LayoutTree`, `LayoutRef`) + `LayoutMetrics`.
- **Display**: `DisplayOp` construction, typed colors, effect scopes, PaintTree, scrollbar, focus ring.
- **Raster**: Turning display list into pixels: compositing layers, tiles/tile store, raster scheduler + worker pool, budgets, invalidation.
- **Presentation**: The public hand-off of a finished frame to the UI.
- **Animation**: `AnimatedValue` interpolation, keyframe/numeric/color/transform animations, style transitions, frame timing.
- **Accessibility**: A11y tree, highlight bounds, and the speech queue.
- **Networking**: Fetching pages and files, and the browser rules around it: cookies, HSTS, redirects, and the response cache. The platform only sends the request.
- **Text**: `BrowserFont`, the font cache, and measured text widths.
- **Scripting**: Page scripts: `JSRuntime` and `CanvasBridge` connect JavaScript to the DOM and the canvas.
- **PlatformInterface**: What a platform must supply to run the engine: drawing (`Renderer`, `BitmapSurface`), images, fonts, scripts, speech, and HTTP requests, plus the types passed through those protocols. `PlatformServices` holds the one the app installed.
- **Scheduling**: Work execution.
- **Diagnostic**: Instrumentation: `MeasureTime` (trace spans), `Profiler`
- **Resources**: Bundle assets and the code that finds them

The folders above are in `Sources/Engine`, which has no code for a specific system: it imports only `Foundation`, and `EngineIndependenceTests` fails on anything else. The rest of `Sources`:

- **Platform**: Fills in `PlatformInterface`, one folder per system. `macOS` uses Core Graphics, Core Text, ImageIO, JavaScriptCore, AVFoundation, and `URLSession`. The engine cannot use this target; the compiler rejects it.
- **Saka**: The macOS app. It calls `NativePlatform.install()` before anything else, as `SakaHeadless` does.
- **SakaHeadless**: Runs the engine without a window.

Rough flow: **Networking** -> **Parsing** -> **Style** -> **Layouts** -> **Display** -> **Raster** -> **Presentation**, with **Browser** and **Frame** orchestrating, **Animation/Accessibility/Scripting** feeding in, and **Geometry/Images/Text/PlatformInterface/Scheduling/Diagnostic** supporting.

## How to Run?

To run this project, build with command `swift build` then use command `swift run Saka` to launch Saka browser.

### SakaHeadless

`SakaHeadless` runs the same engine without a window. It loads a page, plays it on a fixed 60 frames-per-second clock, then writes a trace and (optionally) a screenshot. Use it to check how a page looks, or to compare runs, because every run of the same command gives the same result.

```bash
swift run SakaHeadless <url> [options]
```

The `<url>` can be a web page or a local file. For files in `www`, use an absolute `file://` URL:

```bash
swift run SakaHeadless "file://$PWD/www/ch11/index.html" --screenshot /tmp/ch11.png
```

Without `--frame-limit` or `--run-for`, it runs every timed (`--*-at`) event first, then stops once everything has loaded, including iframes and images, and the page has not changed for 30 frames (half a second). It waits at most 30 seconds for slow loads. If the page never settles, it stops after 10 seconds of page time, or just after the last timed event if that comes later. Without `--screenshot` or `--screenshot-at`, it only writes the trace (default `./browser-headless.trace`).

Common options:

| Option | What it does |
|---|---|
| `--screenshot <path>` | Save a PNG when the run ends |
| `--screenshot-at <t> <path>` | Save a PNG after `t` seconds of page time |
| `--trace <path>` | Write the trace here instead of `./browser-headless.trace` |
| `--frame-limit <n>` | Stop after `n` frames (60 frames = 1 second) |
| `--run-for <seconds>` | Stop after this many seconds of page time |
| `--width <px>` / `--height <px>` | Window size (default 800 × 600) |
| `--scale <n>` | Screen pixel density (default 2) |
| `--zoom <n>` | Page zoom (default 1) |
| `--scroll-at <t>:<x>:<y>:<dy>` | Scroll at `t` seconds; negative `dy` scrolls down; repeatable |
| `--click-at <t>:<x>:<y>` | Click at `t` seconds; repeatable |
| `--type-at <t>:<text>` | Type `text` starting at `t` seconds, one key per frame; repeatable |
| `--resize-at <t>:<w>:<h>` | Resize the window at `t` seconds; repeatable |
| `--force-full-layout` | Rebuild the whole layout on every pass, to compare with the normal (incremental) layout |
| `--no-profile` | Keep the trace but leave out profiler counters |

Example: scroll a page twice and take a screenshot after each scroll.

```bash
swift run SakaHeadless "file://$PWD/www/bench/large.html" \
  --scroll-at 0.5:400:300:-600 --screenshot-at 1.0 /tmp/scroll-1.png \
  --scroll-at 1.5:400:300:-600 --screenshot-at 2.0 /tmp/scroll-2.png
```

For timing numbers, build in release mode first (`swift build -c release`) and run `.build/release/SakaHeadless` directly. See [profiling.md](profiling.md) for how to read the trace.
