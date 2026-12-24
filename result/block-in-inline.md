# Blocks inside inline elements are laid out as blocks

GitHub's header showed every hidden menu as one run of text. The header sits inside `<react-partial>`,
which is inline because the browser does not know it, and Saka turned blocks inside an inline element into
plain text: no lines of their own, no background, no `opacity`.

## Change

- An inline element that contains a block is broken around it, as CSS 2.1 §9.2.1.1 describes. Text before
  and after the block stays on the lines it belongs to.
- `Layouts/LayoutInputs.swift`: `boxChildren` gives a block's children with every broken element replaced by
  its own children. Block layout and the width of floats both use it.
- The padding and border of a broken element go only on its real start and end.
- `Layouts/LayoutInvalidation.swift`: a node that a script adds to an inline element always rebuilds the
  block around it, instead of being treated as a new last child of that block.
- `Display/PaintSceneBuilder.swift`: a run of text next to a block no longer takes the background of its
  first element across the whole row.

## Limits

- An absolutely positioned block does not break the inline element, which is right, but when it is the only
  block inside, its text still joins the line.
- `inline-block` and `display: contents` elements are not broken; their blocks are still joined into the line.
- `opacity`, `transform` and `position` on the broken element itself have no effect.
- When a block comes first or last inside the element, the empty border that belongs before or after it is
  not drawn.
- GitHub's headline is now hidden. Its markup says `opacity:0` and a script is meant to show it.

## Tests

`Layouts/BlockInInlineTests.swift`.
