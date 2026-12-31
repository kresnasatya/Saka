# Data-Oriented Design

## What is Data-Oriented Design?

Data-oriented design (DOD) designs a program around the questions **"what data goes in, what data comes out, and how is that data laid out in memory?"** It does not start from "which objects exist and how do they call each other?". A program is a series of **transformations over data**. The idea was popularised by Mike Acton ("Data-Oriented Design and C++", CppCon 2014) and Richard Fabian's book *Data-Oriented Design*.

The reason is hardware. A CPU is much faster than RAM. A read from the L1 cache takes about 1 ns, while a cache miss that goes to RAM can take about 100 ns. The CPU fetches memory one **cache line** at a time (64 bytes; 128 bytes on Apple Silicon). So speed is usually decided by the **memory access pattern**, not by the instruction count.

Core principles:

| Principle | Classic OOP approach | DOD approach |
|---|---|---|
| Identity | Pointer/reference to a heap object | **Handle/index**: an integer into an array |
| Storage | Objects scattered on the heap, pointing at each other | **Arena**: one contiguous array per kind of data |
| Layout | AoS (*Array of Structs*): all fields of one object together | **SoA (*Struct of Arrays*)**: one array per frequently read (*hot*) field |
| Rare data | An optional field on every object, mostly `nil` | **Side table**: only nodes that have the data are listed |
| Dispatch | Virtual method / protocol per object | `switch` over an enum, processed in batches |
| Change tracking | `isDirty` flags and callbacks spread around | Bitmasks, revision numbers, effect queues |

AoS vs SoA:

```swift
// AoS: reading isElement also pulls tag, attributes and children into the cache
struct Node { var isElement: Bool; var tag: String; var attributes: [String: String]; var children: [NodeID] }
var nodes: [Node]

// SoA: a loop "find every element" touches only a dense array of Bool
var isElement: [Bool]
var tags: [String]
```

The DOD motto is *"where there's one, there's many"*. Design for processing thousands of items at once, not one object at a time.

## Why it matters for a rendering engine

A rendering engine is a **pipeline of data transformations** (see [00-rendering-engine.md](00-rendering-engine.md)). Saka follows the same flow:

```mermaid
flowchart LR
  A[bytes] --> B[DOM tree] --> C[computed style] --> D[layout tree] --> E[display list] --> F[tiles / pixels]
```

Every stage reads a large table (thousands of nodes) and produces a new one. This repeats every frame (60 fps means a budget of about 16 ms), often for only a small part of the nodes that changed.

That is why real engines move toward DOD. Servo/Stylo computes style in parallel, WebRender uses a flat display list, and Blink LayoutNG uses immutable fragments. They all face the same problem: a tree of pointers going both ways (parent↔child) is unfriendly to the cache, hard to send across threads, and prone to dangling references.

## DOD in Saka

Saka uses an **arena + handle** model. It is pragmatic DOD: not full SoA yet, but the foundation is there. This section covers how data is **stored**. How a pass should **walk** that data is in [Walking a tree](#walking-a-tree), and what does not follow DOD yet is in [Where Saka does not follow DOD yet](#where-saka-does-not-follow-dod-yet).

### 1. Integer handles, not references

- `Sources/Engine/Parsing/NodeID.swift`: `NodeID` holds only `raw: UInt32`. It is 4 bytes, needs no ARC retain/release, and is `Sendable`.
- `Sources/Engine/Layouts/LayoutID.swift`: `LayoutID` is the same idea for layout boxes, also in 4 bytes. `index` gives the `Int` that arrays want.
- `Sources/Engine/Parsing/NodeKey.swift`: `NodeKey` is a `DocumentID` and a `NodeID` together. Every document numbers its nodes from 0, so node 6 of a page and node 6 of its iframe are different nodes with the same `NodeID`. **Inside one document a `NodeID` is enough. Whatever is kept above a frame, or can hold nodes of more than one document, needs a `NodeKey`**, or the frame beside the number as in `PointerTarget`. Animated effects and what was read aloud were matched by `NodeID` alone once, and a page and its iframe got mixed up (commits `3c39e1d5` and `79da26d0`). A `FrameID` does not replace the `DocumentID`: a frame gets a new document with each navigation.
- `Sources/Engine/Parsing/DOMRef.swift`: `DOMRef` = `id` + `dom`. It is a *view*, not the owner of data. Every property (`style`, `parent`, `isHovered`) forwards to `DOMTree` by id. `DOMRef` and `ElementRef` only read. A change names the DOM, such as `dom.setCheckedness(true, of: id)`, so you can see at the call who changes the page.
- `Sources/Engine/Parsing/DOMBase.swift`: `parent: NodeID?` and `children: [NodeID]`. The tree is linked by index, so there are no reference cycles and no `weak var parent`.

### 2. Arena: one array per tree

- `Sources/Engine/Parsing/DOMNodeStore.swift`: `nodes: [DOMNode?]`, owned by `DOMTree`. Reading a node is a bounds check plus an array index.
- `Sources/Engine/Layouts/LayoutNodeStore.swift`: `nodes: [LayoutNode]`, owned by `LayoutTree`. The id is the position in the array. `LayoutPayloads` beside it holds one array each for blocks, lines and texts, and `LayoutKind` in the node says which array and which place.
- Each arena has one owner. `DOMTree.layout` holds a `PageLayout` (`Sources/Engine/Layouts/PageLayout.swift`), which is the `LayoutTree` and the edits made while a background pass runs. `LayoutTree` does not know its DOM, so the two do not keep each other alive. Code that needs both, such as hit testing, takes a `LaidOutDocument`.
- `LayoutTree` is a struct, and `DOMTree` is a class on purpose. Its one owner is `FrameDocumentState.dom`, and scripts, styling and painting all have to see the same DOM. As a struct, one forgotten copy would lose a change, or make one write take 175 µs in place of 30 ns on a page of 7,500 nodes.
- `Frame` is a class on purpose too. Its one owner is `BrowserTab.framesByID`. `frame.click()` runs a script, and the script changes the same frame before `click` returns. Swift does not allow two changes of one struct at the same time, and stops the process.
- A frame lives longer than its page. **What belongs to one page goes into `FrameDocumentState`**, and a new page replaces that value: `replaced(by:)` names the few things that stay. Clearing fields one by one forgot some of them, so the next page got the focus, failed images and animations of the old one. What is running on the page (`FrameInteractionState`, `FrameAnimationState`) is replaced with it in `Frame.replaceDOM`. The viewport and the zoom belong to the frame and stay.
- `CanvasRenderingContext2D` is the last class with page data that changes. It owns a drawing surface that must never be copied, and it has one owner as well.
- Change the layout through `dom.layout?.tree`, in its place. `let tree = dom.layout?.tree` is a copy for reading. In a loop over many boxes pass the `LayoutTree` by itself: reading it out of another struct for each box made painting 4 to 9% slower.
- Removal uses a **tombstone**, not a free: `LayoutNode.removed` (`Sources/Engine/Layouts/LayoutNode.swift`), and `detached` / `needsSweep` in `LayoutTree` mark nodes to sweep later. An old ID never points at freed memory: `contains(_:)` answers `false` for it, and reading it through `LayoutTree` stops with a clear error.
- The DOM does the same: `DOMNodeStore.free` sets the slot to `nil`. After a layout, `DOMTree.release(keeping:)` frees the removed elements that nothing uses any more.
- A place is used again. `SlotList` hands out the places of removed boxes, and counts how often each was used. A reference that outlives a layout pass is a `LayoutHandle`, which has that count and stops working when the place gets a new box. A freed DOM place rests until a later release at which nothing is loading, so work that still has the old number is finished by then.

### 3. SoA columns for frequently read data

`Sources/Engine/Parsing/DOMNodeStore.swift`:

```swift
private struct DOMNodeLookup {
    var styles: StyleStore
    var isElement: [Bool]
    var changedAt: [UInt64]
}
```

All three are SoA columns: the values sit in the array itself. `StyleStore` (`Sources/Engine/Style/StyleStore.swift`) holds a `[StyleFields]`, 88 bytes per node. It also counts every style change of the page in `epoch`, so a pass can ask "did any style change?" with one comparison. The styles were objects once, and comparing the style revision of every node then followed one pointer per node. As values, preparing layout after a small change takes about a quarter less time (commit `12f54248`).

A value needs one way in. `dom[style: id]` changes the style in its place in the array, and `node.style` only reads it. `let style = node.style` is a copy: it does not follow the node, and a change to it does not reach the page. In a hot loop take the DOM once, `let dom = node.dom`: writing `node.dom[style: node.id]` on every line made the style pass 1 to 2% slower.

`isElement(_:)` reads only the `Bool` array and never touches the `DOMNode` enum payload. Compare `isText(_:)`, which still goes through `node(id)?.text` and has to load the whole node. Those two functions show AoS vs SoA side by side in this codebase.

### 4. Side tables for rare data

`Sources/Engine/Parsing/DOMSideTables.swift`: `images`, `embeds`, `canvases`, and `scrollOffsets` are stored as `[NodeID: …]`. Only `<img>`, `<iframe>`, or `<canvas>` nodes appear, so `DOMNode` does not carry optional fields that are almost always empty. `LayoutTree.textRuns` follows the same idea. Other folders change these tables through the methods in `Sources/Engine/Parsing/DOMTree+SideTables.swift`, so a rule such as "a new image raises `images.revision`" is kept in one place.

`Sources/Engine/Parsing/NodeIndex.swift` lists nodes by what they are: every `<iframe>` (see [Case 2](#case-2-iframe-bookkeeping-on-every-appendchild)), every animated node, and the elements that have an ID. `Frame.syncIframes`, an animation frame and `getElementById` read those lists instead of walking the document.

The running animations live there too, in `Sources/Engine/Animation/AnimationTable.swift`: a node is animated when it has an entry. `StyleAnimation` is a struct, so each frame of an animation is a write, and `DOMTree.advanceAnimation` makes it in the table. Inside the node the same write would raise `revision` and make styling and layout look at the node again on every frame.

### 5. State as bits, not scattered flags

`Sources/Engine/Layouts/LayoutFieldStore.swift`: `usedBits` and `dirtyBits` are `UInt16`. The dirty and used state for every `LayoutField` of a node fits in 4 bytes. Checking, marking, or clearing is a single `|=` or `&= ~mask`. Geometry fields are also split from inline text fields (`GeometryFields` vs `InlineTextFields`), a *hot/cold split* at the struct level.

### 6. The dependency graph is data

`Sources/Engine/Layouts/DependencyIndex.swift`: incremental layout does not use observers or callbacks between objects. "Field A depends on field B" is stored as a `FieldKey → FieldKeySet` table. A `FieldKey` packs the box or node and its field into one `UInt32`, and a `FieldKeySet` is a sorted array of them. The table is copy-on-write through `isKnownUniquelyReferenced`. Invalidation becomes a table query, not a chain of method calls.

### 7. Revisions and effect queues

- `changedAt` and `revision` in `DOMTree` are per-node revision numbers. Compare two numbers to know what must be recomputed.
- `LayoutTree.note` / `takeEffects`: effects are collected into a buffer and processed together. `removeAll(keepingCapacity: true)` reuses the same allocation every frame.

### 8. A flat display list as values

`Sources/Engine/Display/DisplayOp.swift`: `DisplayOp` is a `Sendable` `enum`, a flat array of commands rather than a tree of paint objects. It can be sent to raster threads without locks, and `execute` is one `switch` with no per-object dynamic dispatch.

### 9. Equal values are stored once

`Sources/Engine/Style/StyleTable.swift`: most elements look the same, so each different `ComputedStyle` is stored once as a `SharedStyle`, and every element with that look points to it. A Wikipedia article with 7,680 elements and pieces of text has only 226 different styles (commit `a5574b9`). `StyleCache` goes one step further back: elements with the same matched rules and the same parent style do not work their style out again.

## Walking a tree

Storage is half of DOD. The other half is the pass that reads it. The rule for Saka:

> **The progress of a tree walk is data too. Keep it in an array, not on the call stack, when the page controls the depth.**

A recursive pass keeps one function frame alive for every open ancestor. A frame holds every local value and temporary of the function, not only what the parent still needs. The call stack also has a fixed size: about 8 MB on the main thread, but about 512 KB on the Swift concurrency threads that run background layout. A page that nests deeply enough overflows it, and the process dies.

```swift
// Recursive: every open ancestor keeps a whole frame on the call stack
func visit(_ id: LayoutID) {
    for child in childrenIDs(of: id) { visit(child) }
}

// Work list: every open ancestor is one small entry in an array on the heap
var pending: [LayoutID] = [root]
while let id: LayoutID = pending.popLast() {
    pending.append(contentsOf: childrenIDs(of: id).reversed())
}
```

The second form is already used by `DOMTree.descendants(of:tag:)`, `DOMTree.release(keeping:)`, the layout `treeToList` in `LayoutTreeTraversal.swift`, `LayoutTree.intrinsicWidths`, both walks of painting (`PaintSceneBuilder` and `PaintPass`), `applyStyle`, `StyleSnapshot.preorder`, `TextDirectionResolver`, and the DOM lists in `DOMTreeTraversal.swift`.

### When a parent has work after its children

A block needs its children's heights before it knows its own. Then an entry says which half of the work is next:

```text
enter 1  → prepare 1, push finish 1, push enter 2
enter 2  → prepare 2, push finish 2
finish 2 → height of 2
finish 1 → height of 1
```

`prepare` returns before any child starts, so its frame is gone while the children run.

`LayoutTree.intrinsicWidths` is a small working example. Its array holds the open boxes (`OpenWidthBox`), each with its contents and the widths measured so far. A box is finished when every content has a width, and its result is added to the box below it in the array.

### Why layout cannot be one loop over the array

"Where there's one, there's many" has a limit here. In block layout the `y` of a box depends on the **finished height** of the box before it, and child boxes are created during the pass. The order must stay depth-first. A work list keeps that order; a plain loop over `nodes` does not.

## Where Saka does not follow DOD yet

| Where | Now | Cost |
|---|---|---|
| `BlockData` | 440 bytes, with cached styles and sizes next to what layout reads for each block | a pass over blocks loads far more than it needs |
| `PaintNode` | 888 bytes, sized by the largest content | building the scene copies a lot per box |
| `InlineItem` | embeds, inline boxes and floats still hold a whole `LayoutInputs` | an old version of the inputs can stay alive |
| `children` in `DOMBase` and `LayoutLinks` | one array per node | see [Should `DOMTree` use firstChild/nextSibling?](#should-domtree-use-firstchildnextsibling) |

These cost memory and speed, not crashes. Moving to SoA does not fix a stack overflow, see [Case 3](#case-3-recursive-layout-overflows-the-stack).

## Swift: what helps and what gets in the way

**Helps:**

- `struct` and `enum` are value types, so `[LayoutNode]` is stored inline in one buffer.
- `Sendable` and `@MainActor` force clear ownership boundaries. That fits "data flows between stages".
- Copy-on-write makes snapshots cheap, for example a layout tree for the raster thread.

**Gets in the way:**

- **An array inside a struct is not flat.** `children: [NodeID]`, `attributes: [String: String]`, a `String` tag, `Set<Int>` in `DOMFlags`, and the shared object of a `BrowserFont` are each a pointer to a separate heap buffer. `[LayoutNode]` is contiguous, but its contents still jump to the heap. Every node with children also needs one allocation for them.
- **ARC.** Every copy of a struct that holds an `Array`, a `String`, or a class runs retain/release. That is a hidden cost that POD types in C or Rust do not have.
- **Enum stride.** An enum with payloads is as large as its largest case (see [Stride](#stride)).
- **O(n) sibling access.** `DOMTree.sibling(of:offset:)` runs `firstIndex(of:)` over the parent's children. Classic DOD keeps `firstChild` / `nextSibling` / `previousSibling` as index columns, which makes sibling access O(1) and traversal linear.
- **Dictionary side tables** save space for rare data, but every lookup hashes and the storage is not contiguous.

## Terms

### Contiguous

**Contiguous means side by side in memory, with no gaps.** Element 0, 1, 2 sit at increasing addresses, like seats in one cinema row.

When data is contiguous, one fetch from RAM brings many following elements into the cache, and the CPU can predict (*prefetch*) the next block. When data is scattered, every element can mean a new trip to RAM, about 100× slower than the cache.

**A. Contiguous: `[NodeID]` (POD, stride 4)**

```text
address:  0x1000   0x1004   0x1008   0x100C   0x1010   0x1014   0x1018   0x101C
        ┌────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┐
value:  │   3    │   7    │   9    │   12   │   15   │   21   │   22   │   30   │
        └────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┘
          [0]      [1]      [2]      [3]      [4]      [5]      [6]      [7]
        ◄──────────────────── 1 cache line (read by the CPU at once) ──────────►
```

Reading `[0]` brings the whole cache line into the cache, so `[1]` to `[7]` are already there. The next address is always `start + i × stride`.

**B. Not contiguous: a tree of `class` objects (classic OOP)**

```text
                 heap (random addresses)
  ┌──────────────────┐
  │ 0x1000  Node A   │──children──┐
  └──────────────────┘            │
                                  ▼
                       ┌──────────────────┐
                       │ 0x8F40  Node B   │──next──┐
                       └──────────────────┘        │
                                                   ▼
  ┌──────────────────┐                  ┌──────────────────┐
  │ 0x2A10  Node D   │◄──────next───────│ 0x5C00  Node C   │
  └──────────────────┘                  └──────────────────┘

  reading A → B → C → D = 4 distant addresses = up to 4 trips to RAM
```

**C. Mixed: `[LayoutNode]` in Saka**

```text
nodes: [LayoutNode]   ◄── this buffer is contiguous ──►
address: 0x1000                0x1078                0x10F0      (stride 120)
        ┌─────────────────────┬─────────────────────┬─────────────────────┐
        │ node0               │ node1               │ node2               │
        │  kind, dom, state   │  kind, dom, state   │  kind, dom, state   │
        │  children: ptr ─┐   │  children: ptr ─┐   │  children: ptr ─┐   │
        └─────────────────┼───┴─────────────────┼───┴─────────────────┼───┘
                          │                     │                     │
          jump to heap    ▼                     ▼                     ▼
                  ┌──────────────┐     ┌──────────────┐     ┌──────────────┐
                  │ 0x7F20       │     │ 0x3310       │     │ 0xC4A0       │
                  │ [4, 5]       │     │ [6]          │     │ [7, 8, 9]    │
                  └──────────────┘     └──────────────┘     └──────────────┘
                   separate buffers, random addresses, one allocation each
```

The next `kind` or `dom` is always at a known address because the buffer is contiguous. One `LayoutNode` now fits in one cache line of 128 bytes; it was 632 bytes, about 5 lines, while it held the data of its kind. Once traversal enters `children`, every node also sends the CPU to a new heap address.

**D. DOD version: child and sibling links as index columns**

```text
node index:     0     1     2     3     4     5     6
              ┌─────┬─────┬─────┬─────┬─────┬─────┬─────┐
parent:       │  -  │  0  │  0  │  1  │  1  │  2  │  2  │   ◄── contiguous
              ├─────┼─────┼─────┼─────┼─────┼─────┼─────┤
firstChild:   │  1  │  3  │  5  │  -  │  -  │  -  │  -  │   ◄── contiguous
              ├─────┼─────┼─────┼─────┼─────┼─────┼─────┤
nextSibling:  │  -  │  2  │  -  │  4  │  -  │  6  │  -  │   ◄── contiguous
              └─────┴─────┴─────┴─────┴─────┴─────┴─────┘

next sibling of node 3 = nextSibling[3] = 4   → O(1), no jump to the heap
children of node 1     = firstChild[1] = 3, then nextSibling[3] = 4, then nextSibling[4] = -
```

### POD (Plain Old Data)

**A POD type holds only raw bytes:** numbers, `Bool`, or structs whose contents are also POD.

- Copying it is just copying bytes (`memcpy`).
- It holds no heap pointers to manage.
- It needs no special code when created, copied, or destroyed.

The term comes from C/C++. In Rust the closest idea is a `Copy` type. Swift calls it a *trivial type*.

| Type | POD? | Why |
|---|---|---|
| `NodeID` (`UInt32`) | ✅ | just 4 bytes of number |
| `Point` (`Double`, `Double`) | ✅ | just 16 bytes of numbers |
| `[NodeID]` | ❌ | holds a pointer to a reference-counted heap buffer |
| `String` | ❌ | a long string lives on the heap |
| enum with a `String` / `Dictionary` payload | ❌ | carries heap pointers |

**Link to ARC:** non-POD types in Swift carry a reference count. Copying a struct that holds `[NodeID]` or `String` runs *retain* (count +1), and dropping the copy runs *release* (count −1). Each one is small but atomic, and it happens on every copy. POD types skip all of that: copy the bytes, done. A C struct or a Rust `Copy` type made of numbers has no reference counting. Swift is the same for POD types such as `NodeID`. The ARC cost appears only because `DOMBase` and `LayoutNode` carry arrays, strings, and dictionaries.

### Stride

There are two different sizes:

- **size**: the number of bytes the data actually uses.
- **stride**: the distance from the start of one element to the start of the next **inside an array**. It is the size rounded up to the *alignment*.

**Alignment** is a CPU rule: an 8-byte type must start at a multiple of 8, a 4-byte type at a multiple of 4. The gap that is left over is called *padding*, which is wasted bytes.

Measured with `MemoryLayout` and `_isPOD` (Swift, arm64):

| Type | size | stride | Note |
|---|---|---|---|
| `NodeID` | 4 | 4 | exact, no padding |
| `NodeID?` | 5 | 8 | +1 byte for present/`nil`, rounded up to 8, so 3 bytes wasted |
| `struct { UInt8; UInt64 }` | 16 | 16 | 1 byte of data + 7 bytes of padding so the `UInt64` starts at a multiple of 8 |
| `[NodeID]` | 8 | 8 | just a pointer; the contents are on the heap |
| `String` | 16 | 16 | |
| enum (`element(String, [String:String])` / `text(String)` / `comment`) | 25 | 32 | |
| the same enum as optional (`Kind?`) | 25 | 32 | does not grow |
| `LayoutID` | 4 | 4 | a `UInt32` |
| `LayoutID?` | 5 | 8 | as `NodeID?` |
| `LayoutKind` | 9 | 16 | a tag and a place in the array of its kind |
| `LayoutNode` | 118 | 120 | was 632 with the largest kind inside |
| `BlockData` | 440 | 440 | in an array of its own |
| `BrowserFont` | 8 | 8 | one reference to a shared object, was 56 |
| `FieldKey` | 4 | 4 | was 16 as an enum with two ids and two enums |
| `InlineTextItem` | 98 | 104 | was 248 |
| `PaintNode` | 888 | 888 | was 1,952 with a whole `ComputedStyle` inside |
| `StyleFields` | 88 | 88 | was an object of its own per node |

`Tests/Engine/*/…RecordSizeTests.swift` holds upper bounds for these, so a record cannot grow unnoticed.

An array of 10,000 nodes takes **stride × 10,000** bytes, not size × 10,000.

Why an enum's stride is large: the enum reserves room for its **largest case**, plus a tag for the active case. In the table, `.comment` carries no data but still uses 32 bytes per element, because it has to fit `.element`. `DOMNode.kind` behaves the same. A larger stride means fewer nodes per cache line, so a loop over `nodes` misses the cache more often.

`Optional` does not always add a byte. For an enum that holds a `String` or an array, `Kind?` stays at 25 bytes: Swift stores `nil` in an unused tag value or in unused pointer bits (*spare bits*). An extra tag byte appears only for types whose bits are all in use, such as `NodeID?` (4 → 5 bytes, stride 8). The main cost of `[DOMNode?]` is that the largest enum case sets the stride, not the `Optional`.

### How the three fit together

- **Contiguous** decides whether the next data is already in the cache.
- **Stride** decides how many elements fit in one cache line.
- **POD** decides whether each element can be copied cheaply and holds its own data, without heap pointers.

The fastest data to process is a **contiguous array of POD values with a small stride**.

### Nested is fine, fat is not

A struct inside a struct costs nothing. Swift stores it inline, so `node.state.fields.geometry.origin.x` is one fixed offset, the same as a flat field. Do not flatten types for speed.

What costs is a large value inside a record that exists thousands of times. Every copy moves all its bytes and counts every reference in it. Judge a bulk record by its **stride** and its **number of references**, not by how deep it is nested. Never store a whole `LayoutInputs`, `ComputedStyle` or font per node or per word: store an ID or one reference.

### Which integer type

| Use | Type |
|---|---|
| IDs stored in bulk | `UInt32` inside a named struct |
| Revisions and generations | `UInt64`; a per-slot generation that is only compared may be `UInt32` |
| Local counts and indexes | `Int` |
| Sets of flags | `OptionSet`, or `StylePropertySet` for the 79 style properties |
| Geometry | `CGFloat` |

## Should `DOMTree` use firstChild/nextSibling?

Measured on a model of `DOMTree` storage shaped like `www/bench/large.html` (`swiftc -O`):

| Nodes | `body` children | Build (now) | Build (DOD) | Sibling walk (now) | Sibling walk (DOD) |
|---|---|---|---|---|---|
| 6,001 | 2,000 | 1.3 ms | 0.6 ms | 0.73 ms | 0.003 ms |
| 30,001 | 10,000 | 8.5 ms | 2.9 ms | 16.6 ms | 0.023 ms |
| 120,001 | 40,000 | 182 ms | 11.8 ms | 259 ms | 0.054 ms |

Benefits of index columns:

| Operation | Now | DOD (index columns) |
|---|---|---|
| `nextSibling` / `previousSibling` | O(number of siblings) | O(1) |
| `insert(_:before:in:)` | `firstIndex` + array shift: O(n) | update 4 indexes: O(1) |
| `remove`, `detach` | `firstIndex` / `removeAll(where:)`: O(n) | O(1) |
| Adding a child | one heap allocation per parent + copy-on-write | a write into existing columns |
| Whole-tree traversal | jump to each parent's `children` buffer | read a few contiguous columns |
| Mental model | an array of children | the same as Blink, WebKit, and Gecko (parent/child/sibling links) |

Costs: reaching the i-th child (`childNodes[i]` in JS) becomes O(i), counting children becomes O(n) unless the count is stored, and callers that need `[NodeID]` must build it themselves.

**Memory.** Only the tree links shrink, not the whole DOM:

| Nodes | Links now (inline + heap) | Heap allocations | Links DOD (5 `UInt32` columns) | Allocations | Change |
|---|---|---|---|---|---|
| 6,001 | 96,016 + 108,288 = 204,304 B | 2,001 | 122,880 B | 5 | −40% |
| 30,001 | 1,025,552 B | 10,001 | 655,360 B | 5 | −36% |
| 120,001 | 4,102,160 B | 40,001 | 2,621,440 B | 5 | −36% |

- **Now:** each node stores 16 bytes inline (`parent: NodeID?` 8 bytes + the `children` array pointer 8 bytes). Each node with children also owns **its own heap buffer**: a 32-byte Swift array header, 4n bytes of contents, rounded up to 16 bytes by `malloc`, plus spare capacity from doubling growth.
- **DOD:** exactly 20 bytes per node (5 × 4 bytes) with no headers. Per node, DOD is **larger** (20 B vs 16 B). The saving comes from removing thousands of small buffers with their headers and spare capacity.
- **Allocations** drop from 2,001 to 5: fewer `malloc`/`free` calls, fewer ARC retain/release, less heap fragmentation. The memory is "absorbed better": the bytes in use are real data, packed and contiguous.
- **The whole DOM shrinks only a little.** Most DOM memory is text `String`s, `attributes` dictionaries, and `StyleFields`. The gain is mostly speed and allocation count.

To keep within the four-stored-property limit, use Gecko's `previousOrLastSibling` trick: for the first child, the column points to the parent's last child, so `lastChild` needs no column of its own. The columns become `parent`, `firstChild`, `nextSibling`, `previousOrLastSibling`.

## The four-stored-property rule and DOD

The rule in `AGENTS.md` limits each struct or class to four stored properties. The idea came from CSS `margin`/`padding` (`top`, `right`, `bottom`, `left`), but that 4 comes from geometry: a box has four sides. CSS itself groups by meaning (the `font` shorthand has 7 parts; `border` has 12 longhands across four sides).

What actually helps readers is **grouping by meaning and naming the group**. Working memory holds about 4 *chunks* (Cowan, 2001), and a named group counts as one chunk. So the benefit comes from naming, not from the number 4.

Where a hard 4 hurts:

- Records defined by a spec. RFC 6265 §5.3 defines a cookie with many fields, and `Cookie` stores the rest in `params: [String: String]`, losing types.
- DOD column sets. Columns number as many as the algorithm needs.

The rule was changed to "4 by default", with exceptions for spec records and parallel columns indexed by the same ID, and with "struct or class" so a `class` cannot be used to get around it. Existing types that break the limit are cleaned up only while their file is already being changed for other work.

## Lessons from profiling Saka

### Case 1: copy-on-write in `DOMTree.mutate`

`mutate` copied a node out of `nodes`, edited the copy, and wrote it back. While the copy existed, the `children` buffer had two owners, so `children.append` copied every existing child first. Adding the n-th child cost O(n). Editing the node in place fixed it (commit `0f2f0b11ce`):

| Page | Metric | Before | After |
|---|---|---|---|
| `www/bench/large.html` (~2,000 children) | `load.parse` | 20.01 ms | 18.19 ms (−9%) |
| 40,000 children under `<body>` | `load.parse` | 476.29 ms | 306.52 ms (−36%) |

Lesson: in Swift, **value semantics plus a temporary copy can turn O(1) into O(n)**. Edit values where they live.

### Case 2: iframe bookkeeping on every `appendChild`

Every DOM change from JS called `Frame.syncIframes`, which flattened the whole document with `treeToList` to find `<iframe>` elements. A script with n appends cost O(n²). A side table of iframe nodes (now `NodeIndex.iframes`) fixed it (commit `502c344294`):

| Page | Metric | Before | After |
|---|---|---|---|
| 20,000 × `appendChild` | `BrowserTab.load.exec` | 27,660.85 ms | 253.80 ms (−99%) |

Lesson: **rare data belongs in a side table**, so code that needs it never walks the whole tree.

### Case 3: recursive layout overflows the stack

Status: **fixed for every walk found so far**. `intrinsicWidths` keeps its progress in an array now, and so does `layoutBlock` for blocks, grids and floats. Collecting the label of a button and the inline content of a block are work lists too. So are the smaller walks for floats, the caret, selecting text and hit testing. Opening GitHub killed the process while a background thread was in `layoutBlock`, 24 blocks deep. The layout data was fine: for 30 nested `<div>`s it is 35 nodes, about 20 KB. The call stack was not (debug build, arm64):

| For 30 nested `<div>`s, before the fix | Memory |
|---|---|
| `nodes` array (35 × 592 bytes, heap) | 20,720 B |
| Call stack (32 blocks × 21,072 bytes) | 674,304 B |
| Stack of the background thread | about 524,288 B |

`layoutBlock` did everything in one function, so the temporaries of its first half stayed alive while the children ran. It is now split into `prepareBlock`, the children, and `finishBlock`; the grid and float passes are split the same way. One level went from 21,072 to about 2,300 bytes. After that, `intrinsicWidths` was rewritten without recursion.

Deepest nesting that still worked on a 512 KB stack after those two steps, debug build:

| Nested content | Before | After |
|---|---|---|
| Float after text | 10 | 79 |
| `display: grid` | 15 | 118 |
| Plain `<div>` | 21 | 210 |
| `intrinsicWidths` alone | 55 | no limit found, 3,000 works |

Painting had the same problem on the main thread: about 75 KB per level in a debug build, so about 105 levels used up 8 MB. `PaintPass` now has an `enter` and a `leave` step and keeps its open nodes in an array (`OpenPaintNode`). `leave` closes clips and effects and stores the line cache. `PaintSceneBuilder` works the same way (`OpenSceneNode`). `DeepNestingPaintTests` covers both. Keep the entries small: the first version carried a whole `DisplayOp` in each entry and copied every node twice, which made the paint pass up to 1.7 times slower.

Styling was next, at about 18 KB per level in a debug build and about 445 levels. `applyStyle` now has the same two steps (`OpenStyleNode`): `leave` restores the tree whose rules apply and the ancestor keys used to match selectors. `DeepNestingStyleTests` and `DeepNestingTraversalTests` cover it and the smaller walks that styling uses.

Last came `layoutBlock` itself. `enterBlock` does the work before the children, `leaveBlock` the work after them, and the open blocks are in an array (`OpenBlock`). On the 512 KB thread, 2,500 nested `<div>`s now lay out, where a release build stopped at 160.

A grid needs the heights of its items row by row, so it has work between its children too. It names the next item (`nextGridItem`) and the same loop lays that item out. Its progress is in a second array (`OpenGrid`), so plain blocks carry nothing extra. 300 nested grids now lay out on the 512 KB thread.

A float in text interrupts the line being filled: the words after it need its finished size. So placing lines can pause. `nextInlineFloat` places items until it meets a float and returns that float to the loop. The half-filled line waits in a third array (`OpenLines`). 300 nested floats now lay out on the same thread, where they ended the process before.

`DeepNestingLayoutTests` covers all four rows of the table. A smaller frame moves the limit; keeping the progress in an array removes it.

Lesson: **flat storage does not help when the walk over it is recursive.** One level of the call stack took as much memory as all the nodes of the page. When a function must recurse, do the work before and after the recursive call in functions of their own.

### Case 4: large values in small records

Layout boxes took 632 bytes because an enum held the data of the largest kind. Asking a box "are you a line?" copied that enum. Dependency edges were kept in 166,000 hash sets on a Wikipedia article, a quarter of the memory of the page. And 7,000 elements had their style merged and parsed although they had a few hundred looks. Release build, two resizes, 2026-12-31:

| Page | Style | Layout | Peak memory |
|---|---|---|---|
| `www/bench/large.html` | 56.4 → 24.4 ms | 194.0 → 110.5 ms | 116.6 → 94.2 MB |
| Wikipedia, "Web browser" | 143.7 → 118.8 ms | 322.9 → 211.7 ms | 154.5 → 121.2 MB |

Lesson: **measure what the many records hold before looking at the few.** The three largest gains came from the size of a box, the shape of an edge list, and a result that was worked out again.

### Case 5: places that are never used again

Removed boxes and nodes left holes, and new ones were added at the end. A page that replaced 60 rows per frame grew to 2.4 GB after 2,400 frames, because every loop and every copy covered all the boxes there had ever been. With places used again it stays at 58 MB.

Lesson: **an arena needs a free list**, and a free list needs an answer to "who still has the old number?".

## References

- Mike Acton, "Data-Oriented Design and C++", CppCon 2014.
- Richard Fabian, *Data-Oriented Design*.
- Nelson Cowan, "The magical number 4 in short-term memory", *Behavioral and Brain Sciences*, 2001.
