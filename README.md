# A1R2Banner

[![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-iOS%2026%20%C2%B7%20tvOS%2026%20%C2%B7%20macOS%2026-0A84FF)](#)
[![SPM](https://img.shields.io/badge/Swift%20Package%20Manager-compatible-brightgreen)](https://swift.org/package-manager)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow)](LICENSE)

A content-agnostic SwiftUI banner SDK for the Liquid Glass era. The SDK owns the
**engine** (a queue with de-duplication, per-position stacking, and timed
auto-removal) and the **layout**; your app owns the **content** and **styling**.
It ships a batteries-included **Liquid Glass** banner (`GlassBanner`) you can drop
in with a single line.

**Platforms:** iOS 26 · tvOS 26 · macOS 26 · Swift tools 6.2 (Xcode 26+).

[Run the demo in Xcode](#starter-example) to try the banners before integrating.

---

## Install

### Xcode

**File ▸ Add Package Dependencies…**, then paste:

```
https://github.com/a1r2/A1R2Banner.git
```

Choose **Up to Next Minor Version**, starting at **0.1.10**.

### Package.swift

```swift
dependencies: [
    .package(url: "https://github.com/a1r2/A1R2Banner.git", .upToNextMinor(from: "0.1.10")),
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [
            .product(name: "A1R2Banner", package: "A1R2Banner"),
        ]),
]
```

The recommended integration is the versioned **0.1.10** release, allowing compatible
0.1.x updates. The SDK remains pre-1.0; review migration notes before moving to a
new minor version. For an exact pin, use `.package(url: ..., exact: "0.1.10")`.
Consumers intentionally tracking development can use `branch: "main"`, or
`revision: "<commit-sha>"` for a particular development snapshot.

### 0.1.10 — steady error piles and centered Liquid Glass

- Full-width bottom-trailing error rows slide in without spring overshoot clipping
  the inner edge. Two-thirds sizing and measured pile spacing are unchanged.
- The built-in GlassBanner defaults to the true top midpoint of its host.
  Explicit corner placement and custom banners' legacy center slots are unchanged.
- Playback Lab includes a dedicated Liquid Glass scene alongside the error,
  channel, and favorites scenarios.

### 0.1.9 — readable fallback text

- BannerPileText adds an opt-in, caller-localized `fallbackText` initializer.
  Blank/invisible input or text that cannot fit two lines at half the base font
  size uses that fallback instead of drawing an empty or effectively invisible row.
- Fitting decisions and measurements remain inside the SDK using local geometry.
  Hosts supply the semantic fallback in their supported languages. Existing
  initializers, two-thirds pile bounds, row heights and animation behavior remain.

### 0.1.8 — wider bottom-trailing piles

- Bottom-trailing stacked banners can use two-thirds of the local host width,
  with matching measurement, drawing and hit bounds in both layout directions.
  All other positions and bottom-trailing singletons retain half-width bounds.
- BannerPileText folds explicit line breaks into spaces, preserving later error
  details inside the fitted two-line message. Uniform row heights remain.

### 0.1.7 — compact two-line text piles

- New opt-in `BannerPileText` owns two-line text fitting, full proposed width,
  padding and uniform row heights. It reduces the font only after using the
  available width, keeping complete messages in compact piles.
- Apps supply text, base font size, colors and background. They no longer need
  their own line-limit, font-shrinking, text-height or width-fitting implementation.
- Configure `stacks: true, maximumWidth: .greatestFiniteMagnitude` to let the
  renderer offer its entire quadrant. Existing midpoint bounds, measured reflow,
  artwork scaling and other content views are unchanged.

```swift
func makeContent() -> some View {
    BannerPileText(message, fontSize: 26)
        .foregroundStyle(.white)
        .background(.blue, in: RoundedRectangle(cornerRadius: 25))
}
```

`BannerPileText` reserves two lines at the base size plus 20-point content
padding by default. Extremely long messages may require very small text to
honor that limit. It is an additive content option, not a global change to
custom views or `GlassBanner`.

### 0.1.6 — shared viewport proportions

- `BannerViewport` gives descendant banners a shared local sizing reference,
  so app control rows can reserve placement space without shrinking artwork.
- Optional reference-canvas scaling keeps default custom artwork consistent with
  proportional banners; explicit native scales remain supported.
- A root `.bannerOverlay(manager, referenceShortEdge:includesSafeArea:)` overload
  supplies the same policy to queued banners without changing app content layout.
- Pile offsets use the effective viewport scale, preserving measured spacing.
  Safe-area inclusion affects sizing only; placement and quadrant clips remain local.

### 0.1.5 — proportional reference artwork

- Opt into `BannerProperties.relativeSize` to size artwork as percentages of the
  shorter local host dimension, preserving its aspect ratio during rotation and
  resizing. The SDK uniformly scales the whole reference canvas, including text
  and padding; no screen/device lookup or app-side transform is needed.
- Quadrant bounds and the bottom-right pile exception remain authoritative.
- Existing intrinsic sizing and scale defaults are unchanged unless opted in.

### 0.1.4 — width and height quadrants

- Every position is measured, drawn and interactive inside its assigned quarter
  of the host, including native animation and oversized content.
- The only exception is `.bottomTrailing` with `stacks: true`: its pile may grow
  upward through the height midpoint, while retaining its half-width boundary.
- `.topCenter` and `.bottomCenter` are now centered within the **semantic leading
  half**, as selected for this contract. They no longer straddle the host midpoint.
- Original artwork proportions and explicit scale overrides are unchanged.
- Hit regions observe resolved geometry directly, keeping moving content and
  empty stack gaps interactive/pass-through correctly without an extra rectangle
  preference update cycle.

### 0.1.3 — strict midpoint boundary

Top corners now have a permanent half-host drawing and interaction clip, in
addition to their existing half-width measurement proposal. This also constrains
inward native transitions and spring overshoot at the midpoint. Scale defaults
and explicit scale overrides are unchanged from 0.1.2.

The SDK contract applies to content rendered through `BannerView` or
`.bannerOverlay(manager)`. Rendering a custom view directly, using only its
`BannerProperties` styling, bypasses SDK measurement and clipping.

### 0.1.2 — top-corner sizing, original proportions and native motion

- Top-leading and top-trailing each stay within their half of the local host,
  with decorative margins and independent vertical anchors.
- Default custom-art proportions are restored: `renderScale: nil` uses 0.4 on
  iPhone (including the tested Duo runtime), 0.5 on iPad and 1 elsewhere.
  Explicit positive scales prevail; `GlassBanner` retains its explicit scale of 1.
- Native slide transitions and measured-height pile offsets preserve caller
  animation curves and retain exit allocation until transition retirement.
- SDK tests passed on macOS, iPhone, iPad and Duo; Duo coverage includes resizing
  the same mounted host, direct/queued corners and both layout directions.
  Physical-device playback and physical fold/unfold testing remain unverified.

### 0.1.0 — first versioned release

- Container-adaptive, device-independent sizing with bounded custom content.
- `maximumWidth` provides intentional content-width control (default 560 pt).
- Built-in title, subtitle and symbols default to white; `textColor` provides an
  explicit override. Custom SwiftUI content retains caller-owned styling.
- Measured stacking, clipping and interaction boundaries adapt to the host region.
- Adaptive layout verified in iPhone, iPad and tvOS simulators, plus macOS hosting.

Version 0.1.2 restores original default artwork proportions: `renderScale: nil`
uses 0.4 on iPhone, 0.5 on iPad and 1 elsewhere. Explicit scales remain authoritative;
`GlassBanner` explicitly uses 1. See [scaling guidance](#migrating-from-device-scaling).

The host owns safe-area placement and supplies the usable region. Supported
platforms remain iOS 26, tvOS 26 and macOS 26. Arbitrary and future/foldable host
geometry needs no device-specific sizing; full visionOS/glasses support is not
claimed.

---

## Quick start

### 1 — Drop in `GlassBanner` (zero boilerplate)

```swift
import A1R2Banner

struct ContentView: View {
    @StateObject private var banners = BannerManager<GlassBanner>()

    var body: some View {
        MyRootView()
            .bannerOverlay(banners)            // attach once, on a root/container view
    }

    func showSaved() {
        banners.enqueue(GlassBanner(
            title: "Saved to Favorites",
            subtitle: "Find it under the Favorites tab",
            systemImage: "star.fill",
            tint: .yellow))
    }
}
```

`GlassBanner` renders a real Liquid Glass capsule that morphs open from the top
(Dynamic-Island style on iPhone) and refracts what's behind it. It anchors at
its host's true top midpoint by default. This is a singleton; a newer one
replaces the current. Pass an explicit corner position to place it elsewhere.

### 2 — Bring your own banner type

Conform any `Hashable` value to `BannerPresentable`. You return the styling
(`bannerProperties`) and the content (`makeContent()`); the SDK never draws your
text, so the look is entirely yours.

```swift
enum Toast: Hashable { case info(String) }

extension Toast: BannerPresentable {
    var bannerProperties: BannerProperties {
        BannerProperties(
            frame: .zero,                         // legacy content hint; actual size is measured
            duration: 3,
            position: .bottomTrailing,
            cornerRadius: 18,
            fillColor: .blue,
            showFrom: .trailing,
            stacks: true)          // opt into bottom piling
    }

    func makeContent() -> some View {              // return a concrete view — no AnyView
        Label(text, systemImage: "info.circle.fill")
            .padding().foregroundStyle(bannerProperties.textColor)
    }
    private var text: String { if case .info(let m) = self { m } else { "" } }
}

let toasts = BannerManager<Toast>(log: { print($0) })
toasts.enqueue(.info("Hello"))                  // duration comes from the banner
toasts.enqueue(.info("Override"), duration: 5)  // …or override per-enqueue
```

A complete, runnable example (iOS + tvOS) lives in **[`Starter/`](Starter/)** — see
below.

---

## Stacking: singletons by default, opt-in bottom piling

| Situation | Behavior |
|---|---|
| Default (`stacks: false`) | **Singleton** — a new banner replaces whatever is at its position, inside its assigned quadrant. |
| **Top** anchors (`.topLeading` / `.topTrailing` / `.topCenter`) | **Never pile**, even with `stacks: true` — a top pile would climb into the status bar / Island. Always singleton. |
| **Bottom** anchors + `stacks: true` | Pile upward using measured heights plus `BannerManager(stackGap:)`. Only `.bottomTrailing` can grow beyond the height midpoint; other piles remain clipped to their quadrant. Bottom-trailing piles use two-thirds of the host width; other piles retain half-host width. |

Banners at different positions are independent. Positions sharing a quadrant can overlap; they never reserve rows for one another.

---

## Host-constrained layout

### Proportional artwork (0.1.5)

#### Shared viewport reference (0.1.6)

When controls reserve some of the player region, wrap that whole region in
`BannerViewport` so its descendants share one sizing reference. A reserved Close
row then changes placement space without shrinking the percentage-sized artwork:

```swift
BannerViewport(referenceShortEdge: 1080, includesSafeArea: true) {
    VStack {
        playerControls
        Color.clear
            .overlay { BannerView(banner: channelTitle) }
            .bannerOverlay(manager)
    }
}
```

The optional `referenceShortEdge` also scales default custom artwork uniformly
from its design coordinate system, instead of using a device idiom. Explicit
`renderScale` values (including native glass content) stay authoritative for
intrinsic artwork. Pile offsets use the same effective scale and remain spaced
in host points. `includesSafeArea` includes local system insets in the sizing
reference only; it does not move controls, ignore safe areas, or expand placement
quadrants. This is an expanding viewport container, intended for a finite root
player/window region rather than intrinsic inline content.

Opt into a percentage of the **shorter local host dimension**, so rotating the
same rectangle does not change the banner's size. Folding, window resizing and
different display sizes recompute its dimensions automatically. The SDK fits the
whole reference canvas uniformly, preserving text, padding and aspect ratio:

```swift
var properties = BannerProperties(
    frame: CGSize(width: 380, height: 160), // reference artwork, not screen points
    duration: 5, position: .topTrailing)
properties.relativeSize = CGSize(width: 0.35, height: 0.15)
```

The percentages form a bounding box: up to 35% width and 15% height of the
shorter dimension. The reference aspect ratio and quadrant limits can reduce
either dimension further. Custom content should fill its proposed reference
canvas (for example, `.frame(maxWidth: .infinity, maxHeight: .infinity)` before
its background). The SDK owns the final transform. In this mode, `frame` supplies
design coordinates only; `maximumWidth` and the legacy device `renderScale` do
not cap or rescale the resulting percentage size. Without `relativeSize`, current
intrinsic sizing and explicit/default scale behavior are unchanged.

This API uses the host geometry, not `UIScreen`, device names, orientation checks
or assumptions about future display hardware. It does not establish support or
test coverage for platforms outside the package's declared platforms.

### Intrinsic content and bounds

**The host defines the available region. The banner adapts to that region.**
Attach `.bannerOverlay(manager)` to the container where banners may exist. The
SDK uses its local SwiftUI proposal, intrinsic content sizes and semantic
leading/trailing alignment. Width limits use the local host, without global screen
bounds or orientation checks. Default custom-art scaling preserves the original iOS idiom policy.

- `BannerPosition` chooses one of six anchors **inside the host region**.
- `BannerProperties.maximumWidth` is a preferred upper bound, default **560 pt**.
  Short intrinsic content stays short; the parent can always offer less. Custom
  banner types can override this independently of platform.
  The cap is a notification readability/design preference, not a device preset:
  it limits line length on very wide hosts while preserving intrinsic short content.
- Except for bottom-trailing piles, positions stay inside their half-width and half-height quadrant, including
  drawing, animation and interaction. Top positions use the upper half and bottom
  positions the lower half. Leading/trailing choose the horizontal side; center
  positions are centered within the leading half for custom banners. The built-in
  GlassBanner instead centers its half-width region on the host midpoint by default.
  Decorative margins are preserved.
- Only the bottom-trailing pile (`stacks: true`) can use the full height while
  using two-thirds of the host width. A bottom-trailing singleton stays in the lower quadrant.
  When a pile slides in from the trailing edge, spring motion cannot carry a row
  inward past its resting position and clip it against that width limit.
  Other piles clip at their quadrant boundary instead of crossing the midpoint.
- Text wraps/truncates within the scaled content proposal. Bottom stacks use
  measured heights, including changes due to wrapping or Dynamic Type.
- A local decorative inset is at most 20 pt per edge and decreases in very small
  regions. It does not replace the host's safe margins or reserved control areas.
- Bounded surfaces clip content that refuses the proposal (for example an explicit
  `.frame(width: 900)` or a narrow HStack's minimum width), and bound hit testing.
  The SDK cannot reflow an intentionally fixed custom view. Prefer flexible frames
  and avoid horizontal `.fixedSize()` for text. If height is insufficient, content
  is truncated/clipped; the SDK does not shrink Dynamic Type to make everything fit.
- Safe-area policy belongs to the host on **every** platform, including tvOS.
  The SDK never calls `.ignoresSafeArea()` or reserves space for app controls.

### Migrating from device scaling

`renderScale: nil` preserves the original 0.4 scale on iPhone, 0.5 on iPad
and 1 elsewhere. The native-size default introduced in 0.1.x made legacy custom
artwork 2.5 times larger on iPhone and twice as large on iPad; version 0.1.2
restores those original proportions. `GlassBanner` keeps its explicit
scale of 1. Custom content designed in native points can also choose 1 explicitly.

Both the measurement proposal and the reported footprint account for the effective
scale, so measured stacking uses the visible size. Explicit positive finite scales
are honored; invalid explicit scales fall back to 1. Invalid/nonfinite
width limits fall back to 560; negative limits become zero. `frame` remains a
custom-content hint, and the manager retains internal legacy offset estimates,
but rendered stacks do not use those estimates. A direct `BannerView`'s
`stackOffset` is a signed vertical presentation translation, multiplied by the
effective scale; it does not change the measured stack allocation.

### Foreground ownership

`GlassBanner` defaults title, subtitle and symbol to **white**, using one shared
`textColor`. Override it with `GlassBanner(title: "Saved", textColor: .yellow)`.
The tint still colors the glass; the symbol now matches the text. A dark backing
under the translucent glass helps keep white readable over light host content.
Callers choosing other foregrounds/tints remain responsible for their contrast.

`BannerProperties.textColor` already existed as a custom-content styling hint;
its default changes from `.primary` to `.white`. Custom `makeContent()` still
owns its styling and inherits the host environment normally. The renderer does
not force white onto arbitrary content. Honor the hint with
`.foregroundStyle(bannerProperties.textColor)`, or set a deliberate child style.
Existing explicit overrides continue to work. Original initializer signatures
are retained through forwarding overloads, including typed function references.
The new foreground and sizing overrides are additive, with intentional visual/default
behavior changes.

### Host integration example

```swift
playerOverlayRegion                 // the app derives this region
    .bannerOverlay(banners)         // SDK receives only its local rectangle
```

For iptvFaves, update the package revision after publication, provide a bounded
player-overlay container avoiding Close/Debug controls, and replace fixed-width
custom banner frames with flexible content. Remove per-device scale calculation;
use `maximumWidth` only for an intentional design preference. No iptvFaves code
is changed by updating the package alone. Custom content must be rendered through
`BannerView` or `.bannerOverlay` to receive these limits; applying only styling
from `BannerProperties` to a raw custom view bypasses the SDK presenter.

The same contract covers split views, resized windows and a foldable host's
usable rectangle without hinge or device checks. It is portable to spatial
containers, but **the full package does not currently support visionOS**:
`Package.swift` declares iOS/tvOS/macOS 26, and its Liquid Glass APIs are explicitly
unavailable in the installed visionOS 27 SDK. No deployment targets were changed.

---

## API reference

| Symbol | Role |
|---|---|
| `BannerManager<Banner>` | `@MainActor ObservableObject` engine. `enqueue(_:duration:)`, `dismiss(id:)`, `clear()`, `@Published items`, `@Published lastRemovedID`. `init(stackGap:log:)`. |
| `BannerPresentable` | The seam your type conforms to: `Hashable` (dedup) + `bannerProperties` + `makeContent()`. |
| `BannerProperties` | Styling + `position`, `duration`, `stacks`, `renderScale`, `maximumWidth`, `frame` (legacy content hint), `font`/`fontSize`, `accessibilityLabel`, … |
| `BannerPosition` | Six semantic anchors inside the host region. |
| `BannerView(banner:duration:stackOffset:)` | Direct rendering without a manager. Optional duration override. The deprecated iOS placement initializer remains available. |
| `BannerItem<Banner>` | Read-only public `id`, `when`, `banner`, `duration`; created by the manager. |
| `BannerPlacement` | Legacy `.adaptive` / `.fixed` compatibility enum; has no effect. |
| `View.bannerOverlay(_:)` | Attach a manager's overlay once on a root view. |
| `GlassBanner` / `GlassBannerContent` | The drop-in Liquid Glass banner value + its reusable content view (use the content from your own type via `makeContent()` to get the look without adopting `GlassBanner`). |

Accessibility: set `BannerProperties.accessibilityLabel` (or use `GlassBanner`,
which derives it) to have the banner announced to VoiceOver on appear; the SDK
honors Reduce Motion.

---

## Starter example

**Playback Lab** is an iOS/tvOS SwiftUI demo inspired by how iptvFaves uses
the library. Its channels and diagnostics are fictional; the demo never
connects to real streams or requires an account.

![Playback Lab on Apple TV showing three separate playback errors stacked inside the recreated channel browser, with scene controls outside it](docs/images/playback-lab-tvos.jpg)

Clone the default branch and open the checked-in
[`Starter/A1R2BannerStarter.xcodeproj`](Starter/A1R2BannerStarter.xcodeproj):

```bash
git clone https://github.com/a1r2/A1R2Banner.git
cd A1R2Banner
open Starter/A1R2BannerStarter.xcodeproj
```

In Xcode 26 or later, select the shared **A1R2BannerStarter** scheme, choose an
**iPhone/iPad** or **Apple TV** simulator running iOS/tvOS 26 or later, then
press **⌘R**. Install the matching simulator runtime in Xcode if your destination
is missing. No XcodeGen, Python, or signing setup is needed to run the demo in
a simulator. The app uses the Swift package from the same checkout.

If you add or rename Starter or hosted test sources, regenerate the tracked
project from the repo root with `python3 Validation/generate-project.py Starter`.

### Try the six scenes

| Scene | What to watch for |
| --- | --- |
| **Switch channel** | Shows one channel-name card in the top-right of the player. |
| **Try unavailable channel** | Each attempt marks one fictional channel unavailable and posts its error inside the screen's bottom-right corner. Tap it three times to see distinct errors pile upward, then watch older rows expire and the survivors reflow. |
| **Try an unreadable error** | A deliberately oversized diagnostic becomes “An error occurred. Please try again.” The host provides the fallback and the SDK decides when to use it. |
| **Show channel details** | The top-left player card shows a fictional channel's group, title and source. |
| **Show favorites hint** | The player shows a yellow, non-stacking editing hint at bottom-left. |
| **Show Liquid Glass** | The built-in glass capsule opens at the top center of the recreated player. |

All four corners are inside the recreated screen. The SDK measures that screen,
not the simulator display, the scene controls, or the status footer. The channel
card fits a 35% × 15% box and the details card a 45% × 17% box, both relative to
the screen's shorter side and preserving their artwork aspect ratios. The pile
uses the same local geometry with the 1080-point artwork reference, default
spacing, two-thirds bottom-right allocation, and uniform two-line rows.
The same queue stays attached when the player returns to the browser, so failed
channels stay marked unavailable even after their error banners expire.

**Reset** clears the queue and restores the channel list. See `ContentView.swift` for the hosts and
`DemoBanner.swift` for the cases, formatting and styles.

For reproducible captures, pass `--playback-scene signal-loss --stack-preview`
as three arguments in the Xcode scheme. The `switch-channel`, `unreadable`,
`details` and `favorites` scenes are also available. The lower-level
`--layout-review` fixture remains available for checking constrained widths and
the built-in `GlassBanner`; add `--light` to show that fixture on a light host.
Add `--touch-markers` when recording to make scene button taps visible.

---

## Architecture and platform audit

The rendering chain is `View.bannerOverlay` → `BannerOverlayView` → one
`BannerRegionLayout` per anchor → `BannerPresentation` → `BannerContentLayout` →
`BannerPresentable.makeContent()`. A direct `BannerView` uses the same region and
presentation path. `GlassBanner` returns the reusable `GlassBannerContent`;
custom banner values can return any concrete SwiftUI view or `AnyView`.

`BannerManager` owns de-duplication, singleton replacement, bottom-only piling,
the nine-item cap and task-based removal with a 0.4-second exit grace. The view
owns its show/dismiss cycle and honors a per-enqueue duration override. Layout
reads the manager's gap and measures content; queue offset estimates are retained
internally but no longer determine rendered placement.

Sizing uses SwiftUI `Layout`, with no global-screen or orientation lookup.
Default artwork scale retains the historical iPhone/iPad distinction. Background
geometry reads report bounded content dimensions and moving hit bounds. Measured heights feed native pile offsets; they never feed content
proposals, padding, or host dimensions. The iOS idiom check selects only the
default artwork scale;
width allocation always follows the supplied host. Other platform conditionals preserve
the deprecated iOS placement initializer and iOS haptic feedback in glass content. The package
manifest remains iOS 26 / tvOS 26 / macOS 26, Swift tools 6.2, Swift 5 language mode.
Starter declares iOS/tvOS 26. No new platform support is claimed by omission of a
platform declaration.

Glass content uses semantic text fonts (including the symbol), leading-aligned
multiline text, local padding and its capsule glass/background/sheen. The old
unrestricted horizontal `fixedSize` and fixed 18-point / 30-point symbol metrics
are gone. Content scale follows the custom-art default or an explicit override;
icon/reveal scale transitions remain visual animations. Slide/opacity transitions,
Reduce Motion branches, iOS haptics and accessibility announcements are retained.
A provided accessibility label continues to replace descendant accessibility
labels; leave it nil when custom controls should expose their own semantics.

The layout adds no focus policy, gesture recognizer, touch-only control or pointer
assumption. Custom controls keep normal SwiftUI interaction. Glass retains its
interactive visual effect. The host owns tvOS safe/overscan margins; unlike the
old renderer, the SDK does not escape that region. Full physical remote, pointer,
VoiceOver and Reduce Motion preference testing still require interactive testing.

Every banner receives half the host width (two-thirds for a bottom-trailing pile)
and half its height minus decorative
margins, further bounded by `maximumWidth`. Bottom-trailing piles alone receive
full host height. Height changes never create shared rows across anchors.
The same bounds clip drawing and interaction; raw views rendered outside
`BannerView`/`.bannerOverlay` do not receive these SDK constraints.

## Tests

The native-transition investigation and dated validation are documented in
[presentation lifecycle evidence](docs/PRESENTATION-LIFECYCLE.md).

Version 0.1.1 restores slide visibility, padded travel, signed
direct offsets, cross-anchor draw order, and exit-space retention while preserving
0.1.0 measured-height stacking. See the
[presentation contract and reproducible comparison](docs/PRESENTATION-COMPATIBILITY.md).

```bash
swift test
```

Tests cover queue behavior, finite sizing policy, foreground defaults/overrides,
real SwiftUI hosting, explicit scale measurement, narrow/short regions, wrapping,
RTL anchors, continuous resizing, measured stacking, background rasterization and
(macOS) clicks outside clipped content. Raster tests attach PNGs to XCTest results;
macOS also writes them to its temporary `A1R2BannerLayoutTests` directory.

To run the hosted tests in an iOS simulator from the repo root:

```bash
xcodebuild -project Starter/A1R2BannerStarter.xcodeproj \
  -scheme A1R2BannerStarter -destination 'platform=iOS Simulator,id=<UDID>' \
  -derivedDataPath /private/tmp/A1R2Validation/ios -parallel-testing-enabled NO test
```

Find simulator IDs with `xcrun simctl list devices available`. Use a
`platform=tvOS Simulator` destination and a separate DerivedData path for Apple TV.

---

## License

MIT — see [LICENSE](LICENSE).

---

## Status

Extracted from the iptvFaves app and developed standalone. **0.1.0** is the first
versioned SDK release. Use the version-based dependency above for released code;
the pre-1.0 public surface is still evolving.
