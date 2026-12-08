# Swipe keep or delete

Swipe keep or delete lets a user fling the current photo right to keep it or left to mark it for deletion, undo the last swipe, or use the trash / share / undo buttons on the card.

## Sub-features

- `swipe-keep` flings the card right and advances the queue without marking delete.
- `swipe-delete` flings the card left and records the photo for Review.
- `swipe-undo` restores the previous photo from the undo button, center tap, or End of Queue undo.
- `swipe-chrome-delete` the trash button marks the current photo for deletion.
- `swipe-blocked-when-zoomed` keep/delete drag does not run while pinch-zoom is active.

## How to get to it (user POV)

- On the On This Day deck at 1x, swipe the current card right or left.
- Tap trash, undo, or share on the card.
- Tap near the center of the deck (short press) to undo while at 1x.

## Driving it with the simulator harness

Preconditions:

- Browsing deck is showing `current-photo-card` at 1x (`isZoomed` off).
- At least one On This Day photo is seeded.
- Do not start this journey while the photo is pinched in.

- **Keep.** Swipe the current card to the right past the keep threshold. In Simulator.app drag the card right; in XCTest `photo.swipeRight()`. Green KEEP is visible during the drag; after the fling, `"N of M photos"` increments or End of Queue appears if it was the last photo. The photo is not on Review.
- **Undo keep.** Tap `Undo last swipe`. The previous photo returns and progress decrements.
- **Delete swipe.** Swipe left on the current card. Red DELETE is visible during the drag; the photo leaves the deck. If the queue is now empty, `review-deletion` appears.
- **Trash button.** Tap `Mark photo for deletion`. The card flings as a delete without a drag.
- **Blocked while zoomed.** Pinch `zoomable-photo`, then swipe. Progress does not change. See [pinch-to-zoom](./pinch-to-zoom.md).
- **Proof.** `screenshot keep-fling` during KEEP visibility and `screenshot after-keep` after the queue advances. Undo back so later features still have a deck.

## Gotchas

- Threshold is a predicted translation of 120 pt. A short drag springs back; that is not a failure.
- Zoomed state zeros `dragOffset` and disables the card gesture. Prove keep/delete at 1x, not while pinched.
- Left swipe on the last remaining photo opens Review if anything was marked delete, otherwise End of Queue.
- Center-tap undo only counts a short press whose start is inside a circle of radius 50% of the smaller deck dimension.
- Confirm-deletion actually moves assets to Recently Deleted. Prefer undo / Cancel unless you are on the confirm-deletion feature with seeded copies.
