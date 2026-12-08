# Photo library permission

Photo library permission is the gate to the rest of the app. PhotoSwipe requests read/write Photos access on launch, shows the deck when authorized or limited, and shows Photo Access Required when denied.

## Sub-features

- `permission-prompt` the system Photos prompt appears when status is not determined.
- `permission-granted` authorized or limited access loads On This Day.
- `permission-denied` denied/restricted shows Photo Access Required and Open Settings.

## How to get to it (user POV)

- Cold-launch PhotoSwipe on a simulator or device that has not decided Photos access.
- Revoke access in Settings and reopen the app.
- Tap Open Settings from the denied screen.

## Driving it with the simulator harness

Preconditions:

- A booted UDID for this run. Fresh simulators start as not determined.
- Do not grant TCC until the prompt case is observed, if you are proving the prompt.

- **Prompt.** Install and launch without a prior grant. Run `xcrun simctl launch "$UDID" JZ.PhotoSwipe`. The system Photos permission alert appears. Screenshot `permission-prompt`.
- **Grant via simctl.** Run `xcrun simctl privacy "$UDID" grant photos JZ.PhotoSwipe` and `xcrun simctl privacy "$UDID" grant photos-add JZ.PhotoSwipe`, then terminate and relaunch. `permission-denied` is gone. After seed + matching dates, `current-photo-card` appears.
- **Deny.** Run `xcrun simctl privacy "$UDID" revoke photos JZ.PhotoSwipe`, terminate, relaunch. `permission-denied` exists. Copy includes “Photo Access Required”. Screenshot `permission-denied`.
- **Re-grant.** Grant again, relaunch, confirm the deck. Restore grants before other features.
- **Proof.** Keep the denied screenshot and a granted-deck screenshot. Doctor must see grants before pinch-to-zoom.

## Gotchas

- The app calls `PHPhotoLibrary.requestAuthorization(for: .readWrite)`. Limited access still counts as authorized.
- Granting TCC after the denied UI is on screen does not always refresh until a relaunch.
- `simctl privacy reset photos JZ.PhotoSwipe` returns to not determined; the next launch shows the prompt again.
- Without Photos access, zoom and swipe cannot be verified. Do not skip this by mocking PHAsset.
