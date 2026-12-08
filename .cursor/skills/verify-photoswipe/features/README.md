# PhotoSwipe verification map

This directory is the maintained source for verifying user-facing behavior of the native iOS app PhotoSwipe. Read this index before driving, then use the matching feature file as the recipe.

## Baseline preconditions

- Host is macOS with Xcode. If it is not, stop and use the on-device checklist in `SKILL.md`. Never substitute a web page.
- Launch the real `JZ.PhotoSwipe` binary on an iOS Simulator this run booted.
- Set `RUN_DIR=/tmp/photoswipe-verify-$RUN_ID` so DerivedData, seed images, and pids stay isolated.
- Seed at least two PNGs whose creation dates match **today’s month and day**, then grant `photos` and `photos-add` for `JZ.PhotoSwipe`.
- Run `.cursor/skills/verify-photoswipe/scripts/photoswipe-sim.sh doctor` and require a booted UDID, installed app, and browsing deck (`current-photo-card`).
- Never drive a simulator you did not prepare for this run.

## Driving conventions

- Start every recipe from the browsing deck unless its preconditions say otherwise.
- Prefer accessibility identifiers and labels over coordinates.
- Treat every command as literal.
- `simctl` covers boot, seed, screenshot, and record. Pinch is `PhotoSwipeUITests` (`pinch(withScale:velocity:)`) or a human/Option-finger gesture in Simulator.app while `simctl io recordVideo` captures it.
- Restore the deck after a mutating swipe (undo, or cancel Review) unless the recipe is proving deletion. Keep `$RUN_DIR/evidence`.

## Proof and skip reporting

- Capture the user action and the resulting state, not only the final screen.
- UI proof includes screenshots (and video for gestures) with the PhotoSwipe deck visible.
- Mutation proof includes the `"N of M photos"` label, Review, or End of Queue — a second observable besides the animation.
- Record the feature ID and entry point with every artifact.
- Report an unreachable path with the attempted command and the unmet precondition (no Mac, denied Photos, empty On This Day).
- Do not report a skipped entry point as verified through a different path, and do not report a web mock as the iOS app.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing the user-visible behavior. It then uses exactly four H2 sections in this order.

1. `Sub-features` lists short IDs with one line for each behavior.
2. `How to get to it (user POV)` lists every user entry point.
3. `Driving it with the simulator harness` starts with `Preconditions:` and uses labeled bullets that pair each user action with an exact command and observable result.
4. `Gotchas` lists traps that can waste or invalidate a verification run.

Keep implementation details out of the map except where a handle, scale limit, or Photos date rule is required to observe the result.

## Features

- [Pinch to zoom](./pinch-to-zoom.md) covers 1x–4x pinch, pan-while-zoomed, snap-back, blocked swipe, and the inert preview card.
- [Swipe keep or delete](./swipe-keep-delete.md) covers card fling, undo, and chrome buttons at 1x.
- [Photo library permission](./photo-library-permission.md) covers the first-launch prompt, denied state, and granted deck.
- [Pick a day](./pick-day.md) covers On This Day calendar selection across years.
- [Confirm deletion](./confirm-deletion.md) covers the Review screen and Recently Deleted.
