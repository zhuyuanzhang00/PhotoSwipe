# PhotoSwipe

This repository is a **native SwiftUI/UIKit iOS app**. The product name is PhotoSwipe. It is **not** the JavaScript PhotoSwipe gallery library, and it has no web frontend.

- Xcode project: `PhotoSwipe.xcodeproj`
- Scheme / target: `PhotoSwipe`
- Bundle ID: `JZ.PhotoSwipe`
- Deployment target: iOS 26.5
- UI stack: SwiftUI app shell with a `UIScrollView` photo zoom wrapper

## Build

Requires macOS with Xcode. From the repo root:

```bash
xcodebuild -project PhotoSwipe.xcodeproj -scheme PhotoSwipe -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/photoswipe-dd \
  build
```

List destinations first if that simulator name is missing:

```bash
xcodebuild -project PhotoSwipe.xcodeproj -scheme PhotoSwipe -showdestinations
```

The shared scheme lives at `PhotoSwipe.xcodeproj/xcshareddata/xcschemes/PhotoSwipe.xcscheme`. Headless `xcodebuild` needs that file; do not rely on `xcuserdata`.

## Verification rule

**Never verify UI on a web harness, HTML mock, or stand-in webpage.** Pinch-to-zoom, swipe, and Photos permissions only exist in the real iOS app.

If you cannot run the iOS Simulator (no macOS, no Xcode, Linux VM, missing simruntime):

1. Say that plainly. Do not claim the feature works.
2. Do not invent a browser demo.
3. Hand Jonathan the on-device checklist in `.cursor/skills/verify-photoswipe/SKILL.md`.

When you *can* run a simulator, follow `.cursor/skills/verify-photoswipe/SKILL.md`. Drive the real app, seed the simulator Photos library, and capture `simctl` screenshots or video.
