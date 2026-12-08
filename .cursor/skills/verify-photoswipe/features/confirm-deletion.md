# Confirm deletion

Confirm deletion lets a user review photos marked delete, move them to Recently Deleted, cancel and restore the queue, or undo the last mark.

## Sub-features

- `confirm-open` finishing a queue that has delete marks opens Review.
- `confirm-cancel` Cancel restores the original day’s queue and clears marks.
- `confirm-undo` Undo on Review puts the last deleted-mark photo back on the deck.
- `confirm-trash` Move to Trash calls the Photos library and then End of Queue.

## How to get to it (user POV)

- Swipe left (or tap trash) on every remaining photo until at least one was marked delete and the queue is empty.
- The Review screen appears automatically. There is no separate menu entry.

## Driving it with the simulator harness

Preconditions:

- Use **seeded simulator photos**, never Jonathan’s camera roll.
- At least one On This Day photo. Mark it delete and empty the rest of the queue (keep-swipe is fine for the others).

- **Open Review.** After the last card leaves with at least one delete mark, `review-deletion` exists and the headline is `N photo(s) marked for deletion`. Screenshot `review-open`.
- **Cancel.** Tap Cancel. The browsing deck returns with the original queue; no Photos assets were removed.
- **Undo.** Re-mark delete, empty the queue, tap Undo on Review. The deck returns with that photo current.
- **Move to Trash (seeded only).** On Review, tap Move to Trash. `end-of-queue` appears with finished copy; a toast reports photos deleted. Screenshot `review-trashed`. Confirm in the Simulator Photos app that the asset is in Recently Deleted, not gone forever.
- **Proof.** Review screenshot plus either a Cancel return-to-deck screenshot or a Recently Deleted screenshot for a seeded asset. Never trash unsaved personal photos.

## Gotchas

- Move to Trash is a real `PHAssetChangeRequest.deleteAssets`. 30-day Recently Deleted still applies on device.
- If every photo was kept, the app skips Review and goes to End of Queue. That is not a confirm-deletion proof.
- `isDeleting` disables Cancel and Undo while the Photos change is in flight.
- Failure copy: “Couldn't move these photos to Recently Deleted…” — usually TCC. Re-grant `photos` and `photos-add`.
