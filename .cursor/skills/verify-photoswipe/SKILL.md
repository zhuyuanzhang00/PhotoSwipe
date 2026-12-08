---
name: verify-photoswipe
description: Drive and prove PhotoSwipe, the native SwiftUI iOS photo-curation app (not the JavaScript PhotoSwipe library). Use when verifying pinch-to-zoom, swipe keep/delete, On This Day, Photos permission, or any on-device UI. Requires macOS, Xcode, and the iOS Simulator.
---

# Verify PhotoSwipe

PhotoSwipe is a native iOS app (`PhotoSwipe.xcodeproj`, scheme `PhotoSwipe`, bundle id `JZ.PhotoSwipe`). Users review On This Day photos from the system Photos library and swipe to keep or delete them.

**This is not the JavaScript PhotoSwipe library.** There is no web UI. Never open a browser harness, HTML mock, or mobile-viewport stand-in to “prove” gestures. If you cannot run the iOS Simulator, stop, say so, and hand Jonathan the [On-device checklist](#on-device-checklist-no-mac) instead of claiming the feature works.

Read [`features/README.md`](features/README.md) before driving. Prove one mapped feature end to end; the map lists the rest.

## Launch

Verification runs on a **dedicated iOS Simulator**. Do not drive Jonathan’s physical iPhone from this skill (that is the human checklist). Prefer a simulator this run created or booted.

```bash
export RUN_ID="${RUN_ID:-$RANDOM}"
export RUN_DIR="${PHOTOSWIPE_VERIFY_DIR:-/tmp/photoswipe-verify-$RUN_ID}"
mkdir -p "$RUN_DIR/evidence"
.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh prepare
.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh build-run
.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh doctor
```

Ready means all of the following, not merely that `simctl launch` returned a pid:

- `photoswipe-sim.sh doctor` exits 0 (run it after `build-run`; before that it correctly reports “no instance”)
- The booted simulator shows the PhotoSwipe process (`JZ.PhotoSwipe`)
- The screen is the browsing deck (`current-photo-card` exists), **not** `permission-denied`, `loading-photos`, or `end-of-queue`

If the deck is empty, the seed photos’ creation month/day do not match the selected calendar day. Re-seed for **today** or pick the matching day. Do not treat End of Queue as a zoom proof.

Teardown is under [Cleanup](#cleanup). Evidence stays in `$RUN_DIR/evidence`.

## Doctor

Read-only. Run this first whenever anything looks off.

```bash
.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh doctor
```

Doctor answers:

| Check | Expect |
| --- | --- |
| Host OS | Darwin (macOS). Linux/Cloud VMs fail here — use the on-device checklist |
| `xcodebuild -version` | Xcode present |
| Shared scheme | `PhotoSwipe.xcodeproj/xcshareddata/xcschemes/PhotoSwipe.xcscheme` exists |
| Simulator | A booted UDID in `$RUN_DIR/udid` (or `PHOTOSWIPE_SIM_UDID`) |
| Bundle | `JZ.PhotoSwipe` is installed on that UDID |
| Photos TCC | `photos` and `photos-add` granted for `JZ.PhotoSwipe` |
| Deck | After launch, screenshot/UI shows `current-photo-card`, not permission/empty states |

If doctor fails, fix the failed check. Do not skip ahead and do not switch to a web mock.

## Drive

Two complementary harnesses, both against the **real app**:

1. **`photoswipe-sim.sh` + `simctl`** — boot, seed, install, screenshot, record. `simctl` cannot inject a pinch.
2. **`PhotoSwipeUITests`** — first-party pinch via `XCUIElement.pinch(withScale:velocity:)`. This is the programmatic zoom drive. It requires the same seeded library and TCC grants.

Stable handles (do not use coordinates):

| Handle | What it is |
| --- | --- |
| `swipe-deck` | Browsing deck |
| `current-photo-card` | Front card (zoom + swipe live here) |
| `zoomable-photo` | `UIScrollView` zoom wrapper (also try `scrollViews`) |
| `zoomable-photo-image` | Inner `UIImageView` |
| `preview-photo` | Dimmed next card; `allowsHitTesting(false)` |
| `permission-denied` | Photos access blocked |
| `loading-photos` | Permission or feed load |
| `end-of-queue` | No photos for the selected month/day, or review finished |
| `review-deletion` | Confirm-delete screen |
| `"N of M photos"` | Progress label |
| `"Undo last swipe"` / `"Share photo"` / `"Mark photo for deletion"` | Card chrome buttons |
| `"Pick a day, currently <Month D>"` | Calendar header |

Zoom behavior to prove (see [`features/pinch-to-zoom.md`](features/pinch-to-zoom.md)):

- Pinch out on the current card; scale clamps at **4x**; zoom stays centered on the pinch
- One-finger pan works only while zoomed (`zoomScale > 1.01`); at **1x** pan is off so the card can swipe
- Pinch below fit rubber-bands, then snaps back to 1x on release
- While zoomed, keep/delete drag is off (`.gesture(..., including: .subviews)`); KEEP/DELETE stamps must not latch
- At 1x, swipe right keeps, swipe left marks delete
- `preview-photo` is not zoomable
- Overlay buttons stay tappable while zoomed

Programmatic pinch (preferred when XCTest can run):

```bash
.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh test
```

That runs `PhotoSwipeUITests/PinchToZoomUITests/testPinchZoomBlocksSwipe`. Capture the test screenshots from the xcresult plus `simctl` video of a manual Simulator.app pinch if you need the 4x / snap-back visuals.

Manual Simulator.app drive (when tests cannot inject a convincing pinch, or to cover pan/snap-back):

1. Start recording.
2. Pinch out on the photo (trackpad pinch on iPad sim, or click-hold Option in Simulator to show two fingers).
3. Drag one finger — image pans; card does not fly to keep/delete.
4. Pinch in past fit — bounce, then settle at 1x.
5. Swipe right, then undo, then swipe left — keep/delete work again.
6. Stop recording.

Never drive a shared Simulator session you did not boot for this run if another agent is using it. One verification run per UDID.

## Evidence

Put proof in `$RUN_DIR/evidence/` (default `/tmp/photoswipe-verify-$RUN_ID/evidence`). Cleanup must not delete this directory.

Proof standards:

- Exercise the real user path: launched `JZ.PhotoSwipe`, real Photos library, real pinch/pan/swipe. No HTML, no canvas, no “same rules in JS”.
- Capture the **action and the result**, not only the final frame: 1x → zoomed → pan → snap-back → swipe at 1x.
- Side effects: keep/delete changes the `"N of M photos"` label or moves to Review / End of Queue. Zoomed swipe must **not** change that label.
- `xcrun simctl io "$UDID" screenshot "$RUN_DIR/evidence/<name>.png"`
- `xcrun simctl io "$UDID" recordVideo --codec=h264 "$RUN_DIR/evidence/<name>.mp4"` (SIGINT the recorder pid you started)
- XCUITest attachments from the xcresult are valid extras, not a replacement for a zoomed-state screenshot if the test did not attach one
- Record the feature id (`pinch-to-zoom`) and entry point (`On This Day deck`) with the artifacts

Copy screenshots you need on a PR into `/opt/cursor/artifacts/` when this environment supports that path. Leave the `$RUN_DIR/evidence` copies in place.

## Cleanup

```bash
.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh teardown
```

Teardown only undoes what this run started:

- SIGINT the `simctl io recordVideo` pid recorded in `$RUN_DIR/record.pid` if still running
- Uninstall `JZ.PhotoSwipe` from **this** UDID
- Shutdown **this** UDID only if `$RUN_DIR/created-simulator` exists (the script created it)
- Delete `$RUN_DIR` **except** you must first copy `$RUN_DIR/evidence` elsewhere if you still need it; prefer leaving `$RUN_DIR/evidence` and removing only the DerivedData folder

Never `killall Simulator`, never `simctl shutdown all`, never delete Jonathan’s devices.

## Helpers

Script: `.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh` (executable).

| Command | What it does |
| --- | --- |
| `doctor` | Read-only readiness checks |
| `prepare` | Pick/boot a simulator, write `$RUN_DIR/udid`, seed two dated PNGs, grant Photos TCC |
| `build-run` | `xcodebuild` Debug, install, launch `JZ.PhotoSwipe` |
| `test` | `xcodebuild test` for `PinchToZoomUITests` |
| `screenshot <name>` | Save `$RUN_DIR/evidence/<name>.png` |
| `record-start [name]` | Start `simctl io recordVideo` and write `$RUN_DIR/record.pid` |
| `record-stop` | SIGINT that recorder pid; keep the mp4 |
| `teardown` | Uninstall; shutdown only a simulator this run created |

All commands honor `RUN_DIR` and `PHOTOSWIPE_SIM_UDID`.

Equivalent raw commands if you cannot run the script:

```bash
xcodebuild -project PhotoSwipe.xcodeproj -scheme PhotoSwipe -configuration Debug \
  -destination "id=$UDID" -derivedDataPath "$RUN_DIR/DerivedData" build

APP=$(find "$RUN_DIR/DerivedData" -name PhotoSwipe.app | head -1)
xcrun simctl install "$UDID" "$APP"
xcrun simctl privacy "$UDID" grant photos JZ.PhotoSwipe
xcrun simctl privacy "$UDID" grant photos-add JZ.PhotoSwipe
xcrun simctl addmedia "$UDID" "$RUN_DIR/seed/today-a.png" "$RUN_DIR/seed/today-b.png"
xcrun simctl launch "$UDID" JZ.PhotoSwipe
```

If code signing fails on Simulator only:

```bash
xcodebuild ... CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=-
```

## On-device checklist (no Mac)

Hand this to Jonathan when the agent has no macOS/Simulator. About two minutes on his iPhone. Do **not** mark pinch-to-zoom verified from this list unless Jonathan reports the results.

1. Open **PhotoSwipe**. Allow Photos if asked. If you see Photo Access Required, enable access in Settings and return.
2. Land on a day that has at least two photos (header **On This Day**, progress `1 of N photos`, a dimmed card behind the current one). Pick another day from the calendar button if the queue is empty.
3. **Pinch out** on the current photo — it enlarges around your fingers, up to about 4×, and stops there.
4. **Drag with one finger** while zoomed — the photo pans. The card must **not** fly off. Red DELETE / green KEEP stamps must not stick.
5. **Pinch in past fit** — it bounces, then settles back to the original fit size.
6. At 1×, **swipe right** (keep) then **undo**; then **swipe left** (delete) and **Cancel** on Review if you do not want to trash anything.
7. Confirm the dimmed **preview card behind** cannot be pinched; only the front card zooms.
8. While zoomed, tap **share** and **undo** (if available) to confirm chrome still hits.

If any step fails, report the step number and what you saw. Swipe left marks photos for Recently Deleted; cancel on Review to leave the library unchanged.

## Do not

- Do not verify in Safari, Chrome, Playwright, an HTML canvas, or a JS PhotoSwipe demo
- Do not claim success because `xcodebuild build` compiled
- Do not skip Photos permission or an empty On This Day queue
- Do not kill simulators by process name or shut down every device

## Maintenance

When the deck, zoom limits, accessibility identifiers, or Photos date rule change, update the matching file under `features/` in the same PR. Use `/maintain-verification-skill` if that skill is available.
