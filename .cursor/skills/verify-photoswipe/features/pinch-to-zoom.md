# Pinch to zoom

Pinch to zoom lets a user enlarge the current On This Day photo in place, pan it while zoomed, snap back to fit, and only swipe keep/delete once the photo is at 1x again.

## Sub-features

- `zoom-in` pinches the current photo up to a 4x maximum, centered on the pinch.
- `zoom-pan` one-finger-drags the photo only while it is zoomed.
- `zoom-no-pan-at-fit` does not pan at 1x so the card can swipe.
- `zoom-snap-back` rubber-bands below fit and settles at 1x on release.
- `zoom-blocks-swipe` ignores keep/delete drag while zoomed.
- `zoom-restores-swipe` keep/delete works again after returning to 1x.
- `zoom-preview-inert` the dimmed next card cannot be zoomed.
- `zoom-chrome` undo, share, and trash stay tappable while zoomed.

## How to get to it (user POV)

- Open PhotoSwipe with Photos access, land on the On This Day deck, and pinch the current photo.
- There is no other zoom entry point. The next-card preview is not interactive.

## Driving it with the simulator harness

Preconditions:

- Doctor is green and `JZ.PhotoSwipe` is on the browsing deck.
- At least two seeded photos match today’s month/day so `preview-photo` exists behind `current-photo-card`.
- Progress label matches `\d+ of \d+ photos`.
- You did not start from a web page.

- **Fit baseline.** Confirm the current card is at 1x. Run `.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh screenshot 01-fit-1x`. The PNG shows the full photo fitted in `current-photo-card` with `"N of M photos"` visible.
- **Pinch in (programmatic).** Zoom the current photo. Run `.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh test` or, in a UI test you start yourself, `photo.pinch(withScale: 4.0, velocity: 2.0)` on `zoomable-photo`. The photo is enlarged; it does not exceed 4x.
- **Pinch in (Simulator.app).** If XCTest is unavailable, start video then Option-pinch in Simulator.app. Run `xcrun simctl io "$UDID" recordVideo --codec=h264 "$RUN_DIR/evidence/pinch-to-zoom.mp4"` before the gesture. The recording shows two-finger zoom on the native card, not a browser.
- **Pan while zoomed.** Drag one finger across the photo. The image slides inside the card. `"N of M photos"` is unchanged. KEEP/DELETE stamps do not stay on.
- **No pan at 1x.** After snap-back, a small one-finger drag either does nothing or starts a card swipe (the photo does not slide inside the frame).
- **Snap back below fit.** Pinch in past the fitted size and release. The photo bounces then settles at the original fit. Run `screenshot 03-back-to-fit`.
- **Swipe blocked while zoomed.** Zoom again, then swipe left/right. Run the same swipe the UI test uses (`photo.swipeLeft()`). Progress text is still the pre-zoom value; `current-photo-card` still exists; `review-deletion` and `end-of-queue` do not appear.
- **Swipe restored at 1x.** Pinch back to fit, then swipe left. Progress advances, or Review / End of Queue appears. Run `screenshot 04-after-swipe-at-1x`.
- **Preview inert.** With two photos in queue, pinch near the visible edge of the dimmed `preview-photo`. Only the front card zooms; `preview-photo` has `allowsHitTesting(false)`.
- **Chrome while zoomed.** Zoom, then tap `Share photo`. The share sheet appears. Dismiss it. The photo remains zoomed and the card has not swiped.
- **Proof.** Keep the 1x, zoomed, snap-back, and post-swipe screenshots (and the mp4 if you recorded). They must show the native deck chrome (On This Day header, progress capsule), not a generic lightbox.

## Gotchas

- `simctl` cannot pinch. A screenshot of a compiled app at 1x is not a zoom proof.
- On This Day matches **month and day** of `PHAsset.creationDate` across years. Seeded files that are “just imported” still need today’s month/day or the deck is `end-of-queue`.
- Overlay gradient and timestamps use `allowsHitTesting(false)`; pinch on the photo, not on undo/share/trash at the bottom.
- Zoom starts as soon as the pinch begins (`scrollViewWillBeginZooming`). A tiny pinch still blocks swipe until scale is back at or below 1.01.
- Center-tap undo is a short drag on the card at 1x. It will not fire while zoomed because card drag is set to `.subviews` only.
- iPhone Simulator is portrait-only for this app. Use an iPhone destination, not a landscape-only trick.
- A Linux/Cloud agent without Simulator must not replace this journey with HTML. Report blocked and give Jonathan the on-device checklist.
