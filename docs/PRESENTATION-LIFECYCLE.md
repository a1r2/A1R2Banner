# Native presentation lifecycle investigation

**Current contract: 0.1.4 quadrants.** All positions are bounded by both host
midpoints. Center positions use the leading half; only bottom-trailing piles
may use full height, retaining half width. See the final 0.1.4 section below.
Earlier sections retain revision-specific historical evidence and are not the
current geometry contract.

Version 0.1.2 update (2026-11-30): top-leading and top-trailing now each use
an independent half-host width with decorative margins. Nil artwork scale again
uses the original iPhone 0.4 / iPad 0.5 defaults (1 elsewhere); explicit scales
and native-size GlassBanner are preserved. The evidence below describes the
previous candidate, before this width/proportion correction. New validation is
recorded separately; previous source hashes do not cover this update.

The investigation below preserves its original conclusions and verification limits.
Version 0.1.2 is being tagged at the owner's request for app integration testing;
physical-device disappearance remains unconfirmed. The historical reference is
`d6807c26b335537fb2306f0d8114bbafcfad3aae`; published 0.1.1 is
`b6f5d27126a76dc48f6cba3196020f145927710b`.

## What the original source actually does

| Original type/function | Responsibility and observable effect |
| --- | --- |
| `BannerManager.enqueue` | Applies singleton replacement or bottom-only piling, appends a UUID row with an enqueue timestamp, recalculates offsets, starts the model timer. |
| `BannerOverlayView.body` | A ZStack of full-host BannerViews sorted oldest first. Newer enqueues draw over older ones across anchors. |
| `BannerView.body` | Conditional content in a full-host aligned ZStack. Scale is anchored at the requested position; 20-point padding and signed scaled y-offset precede the transition. |
| `BannerView.transition` | `.move(edge: props.showFrom)` for both insertion and removal. No asymmetric transition or hard-coded rightward unpile transition exists. Reduce Motion substitutes opacity. |
| `BannerView.showBanner` | `withAnimation(props.showAnimation)` inserts conditional content on appearance. There is no separate `.animation` modifier or replacement curve. |
| `BannerView.dismissBanner` | A task sleeps for the effective duration, then `withAnimation(theSameAnimation)` removes conditional content. SwiftUI owns the outgoing transition drawing. |
| `BannerManager.displayAndRemove` | Independently sleeps for enqueue duration plus 0.4 seconds. This is a fixed grace period, not an animation-completion callback. |
| `BannerManager.removeAndRecalculate` | Removes the model and recalculates survivors' signed offsets inside `withAnimation(removedBanner.showAnimation)`. Their native `.offset` values animate to the new pile positions. |
| `BannerManager.recalculateOffsets` | Bottom piles accumulate independently by position; oldest is lowest. The historical implementation uses frame-height hints or a 60-point fallback plus gap. |
| `BannerManager.dismiss(id:)` | Early model removal through the same recalculation function. This does not request the inner timed slide first. Runtime early-removal controls fade in the reference too. |
| `BannerManager.evict` / `clear` | Silent replacement/cap eviction and immediate clear. Neither starts the timed native slide-out. |

For the error configuration, `showFrom: .trailing` makes the timed departure
rightward in left-to-right layout. With three 40-point rows and gap 7, resting
content y positions in the 360x300 test host are 240, 193, 146. Removing newest
leaves both survivors stationary. Removing middle moves newest 146 -> 193;
removing oldest moves the others 193 -> 240 and 146 -> 193. The model starts
reorganization at its grace deadline, using the removed row's caller curve.
Visible overlap with the departing row depends on that curve, not on a newly
introduced completion policy. Original spring samples show the departing middle
row moving x=260 -> approximately 320 at 200 ms, while survivors stay put until
the model deadline; a later sample shows newest at y=186 en route to 193.

## What is confirmed in 0.1.1

The portable lifecycle suite confirms that survivor reorganization can jump
instead of animate. The historical native offset was replaced by measured Layout
placements. The custom `BannerMotion` also erased descendant animation
transactions. Restoring only native transitions around that Layout was
insufficient on iPad/tvOS: survivors still jumped. Feeding actual measured heights
into native offsets restores the historical animation mechanism.

**The reported physical-iPad disappearance is not yet reproduced by the isolated
timed-exit fixtures.** The ordinary timed top-leading and error exits slide in
reference and 0.1.1 in those fixtures. The early-dismiss controls fade in both.
A 1.2-second exit past the fixed model grace also continues moving in both; this
rules out treating grace expiry alone as an established new disappearance cause.
No exact physical-device root cause or completed fix for that report is claimed.

Current app integration has additional paths outside the SDK presenter:
`PlayerChrome` directly places `M3uItemDetailsView` in a Debug-only VStack, then
sets `detailsExpired` without an animation or transition. That content never
passes through BannerView. The details row also reserves height above the title
host. Separately, error handling enqueues an error and requests player dismissal;
the app has banner hosts on both player chrome and home. Correlating the reported
capture with those host/removal events is still necessary. The SDK cannot animate
an informational view that the host renders and removes directly.

The current app configurations are:

| Content | Position | Stacks | Entry/exit edge and caller curve | Duration | Scale/offset |
| --- | --- | --- | --- | --- | --- |
| Details | topLeading | false | leading, easeInOut 0.5 s | 8 s | nil / 0; currently rendered raw by PlayerChrome |
| Channel title | topTrailing | false | trailing, easeInOut 0.3 s | 4 s | nil / direct offset 0 |
| Error | bottomTrailing | false | trailing, spring response 0.5, damping 0.6 | 7.6 s | nil / singleton queue offset 0 |

The pile harness explicitly opts into `stacks: true`; current app error
configuration is a singleton. No app configuration is changed.

## Candidate seam

The candidate restores the conditional native `.move`, original padded travel,
caller `withAnimation` insertion/removal, and native signed `.offset` pile motion.
It removes hand-built progress, opacity-retirement state and GeometryEffect
translation. Manager policy, IDs, timers, replacement, clear and enqueue order
are unchanged.

`BannerContentLayout` still measures bounded adaptive content. A small
`BannerTransitionLayout` keeps the last **placed** content footprint during a
conditional exit, so measuring an empty branch cannot collapse allocation or
change its resting anchor. The caller animation's native `.removed` completion
releases the empty allocation; an idle, completed presenter reports zero.
Its cache is Layout-local; it publishes no geometry. Completion state never
depends on measured geometry and does not change the caller curve or duration.

Local `onGeometryChange` observes content size only. Each measured size feeds the
queue presenter's native pile offset. It never feeds proposals, padding or host
size. Offsets do not affect the observed local dimensions. Equal sizes do not
write state again. Outgoing sizes remain reserved until the model row is removed;
then stale IDs are pruned. A runtime test counts Layout measurements through
zero-width resizing and checks that unchanged geometry stops invalidating layout.

Actual measured heights, including explicit scale, plus the configured gap drive
spacing. No estimated/frame-height stacking, device checks or public API are
introduced. Each row is measured against the finite host independently. Overfull
piles are clipped at the host rather than compressing later rows to the former
Layout's remaining-height proposal; this measurement/presentation interaction is
explicitly recorded for review. Per-anchor bottom piles exclude singletons and top positions. Native
offsets receive host-point measurements converted through explicit scale exactly
once. Each presenter clips at the host, and its moving native anchors define hit
regions independently of content measurement.

## Production diff classification against published 0.1.1

| Change | Classification | Evidence and purpose |
| --- | --- | --- |
| Conditional padded native transition and caller `withAnimation`; remove manual `BannerMotion`/`BannerTranslation` and descendant animation suppression | A: required presentation compatibility | Historical source and rendered insertion/exit controls; caller curves and Reduce Motion remain authoritative. |
| Full-host presenters in global enqueue order; measured content heights feed native signed pile offsets | A: required presentation compatibility | Middle/oldest removal controls require intermediate survivor positions; singleton exclusion, ordering and measured spacing remain tested. |
| Resolve native moving content anchors for host-intersected hit regions | A: required presentation compatibility | Interaction must follow restored native movement without applying the removed manual transform twice. |
| Preserve last placed allocation through native removal, then release the empty layout at `.removed` completion | C: required exit-allocation fix | Actual hosted allocation test: 80x40 during exit, 0x0 after retirement; the preserved previous candidate fails the retirement assertion. |

No separate category-B fix is claimed against 0.1.1: independent vertical anchors
were already observed in all SDK revisions. The restored per-presenter structure
preserves that behavior. `BannerRegionLayout` sizing/placement calculations,
`BannerSizing` and `BannerContentLayout` retain the published adaptive contract.
Category D's experimental positional width cap and its false invariants are
removed. Manager policy/timers, public properties and public API are unchanged.
The duration comment now correctly distinguishes enqueue and appearance clocks;
that documentation correction does not change scheduling.

## Frame evidence and reproduction

```sh
output_dir="$(mktemp -d)"
python3 Validation/compare-lifecycle.py "$output_dir"
```

The tool archives the three fixed revisions, copies identical public-API fixture
bytes into each, snapshots candidate source, records hashes, and runs all eight
lifecycle methods. Expected historical failures must match by method; a nonzero
process exit alone is not proof. Generated PNG/JSON frames, logs, source snapshots,
`results.json` and a four-column `comparison.html` remain outside Git.
The tool holds a temporary display/system idle assertion while it runs; the OS
releases it when the process exits. Suspension interrupts the renderer clock and
invalidates wall-time animation-phase comparisons.

Each sample records raster x/y/width/height, peak-color opacity estimate, native
hierarchy presence, native allocation, host intersection, model membership,
appearance/disappearance events, and requested/actual time. Pixel opacity is an
estimate for the synthetic opaque color probes, not a general SwiftUI opacity
introspection API. Native hierarchy membership does not imply visible drawing. Color-to-ID decoding
is authoritative for the solid-color lifecycle probes; the error-size fixture's
emoji can also produce isolated pixels in other channels, so its native allocation
binds the content size. Event strings use probe keys and can include delayed
teardown notifications; they are diagnostic, not pass/fail evidence. The negative
rest sample is a baseline marker, not a measured pre-exit timestamp. Positive
samples record actual elapsed time at the capture request.

Short caller curves are slowed fourfold identically in every revision to avoid
missing a complete spring between compositor updates. Model grace is unchanged;
this is a controlled rendering probe, not a claim that time dilation also scales
model time. The long-exit control uses its undilated 1.2-second curve. Samples
include 0/50/100/200/400/500/650 ms and later completion phases. SwiftUI's animation
clock is not mocked: actual frame times may differ and are recorded. Normal-speed
runs are retained as characterization evidence; overloaded simultaneous simulator
startup produced missed phases and must not be misreported as product failures.

Assertions require travel, escape beyond the resting clip, eventual retirement,
retained exit allocation while the model exists, and an intermediate survivor
position rather than only final placement. Early-dismiss tests are explicitly
controls for the old fade behavior, not proof of a rightward slide.

## Error size and cross-anchor questions

The error size fixture uses the original 26-point font, English localized slow
error text `Slow loading. 😴`, four-line truncation, 20-point padding, white text,
and orange slow-error background. It also measures explicit scale 0.5.
The reference's nil scale automatically selected 0.5 on iPad (0.4 on iPhone);
0.1.x intentionally selects native 1.0. The same unconstrained content therefore
has twice the linear visual scale on iPad, including its own padding/background.
Host constraints can additionally change wrapping. No typography is shrunk.

The same original 26-point error content was previously measured on an iPad
360x300 host: reference nil scale 0.5 produced 111.75x35.75 points; native nil
scale 1 with the ordinary full-width adaptive proposal produced 223.5x71.5.
An experimental positional width cap made it wrap to 133x133.5. That cap has been
removed: it incorrectly reproduced a scale consequence as layout policy.
These are controlled identical-content observations, not the historical app's
fixed-size artwork or arbitrary runtime error messages.

Preserving native, device-independent nil sizing and simultaneously restoring
old automatic device scaling are incompatible requirements. An intentional
explicit `renderScale: 0.5` in an app configuration can recover iPad art scale;
this investigation makes no app change and adds no SDK compatibility rule.

The separate finite-host anchor fixtures measured zero cross-anchor displacement
on all three published/reference revisions, for top/bottom pairs and triples,
with different heights and taller perturbations. The app-shaped VStack fixture
moves the title by the details height plus its 12-point spacing in every revision
(86 points for the synthetic macOS details content). This is not proof that every
physical-device positioning report has been explained. The reference permits
leading content wider than half the host: there is no quarter-region constraint.

On the historical iPad, flexible fill-width content under nil scale looked
half-width because the presenter applied 0.5. Explicit scale 1 used the full
inset host width. The candidate therefore imposes no positional width partition.
For a 360-point host, 20-point insets leave a 320-point proposal for every anchor,
subject to `maximumWidth` and intrinsic/bounded content. Wide independent banners
can overlap; they do not reserve shared vertical rows.

`AdaptivePresentationTests.swift` checks the full 320-point visible width at all
six anchors with native nil and explicit scale 1. Its separate unequal-height
pair checks unchanged top anchors using intrinsic content, without requiring
horizontal separation or assigning either banner a fraction of the host.

The eventual app integration must choose explicit artwork scales intentionally,
per configuration. Current debug details are raw app UI, not SDK banner content.
Neither their structural vertical reservation nor their removal task is changed
by this SDK candidate. The SDK does not persist outside a destroyed host.

## Allocation retirement and host-lifecycle limitations

The exit-allocation regression observes an actual hosted `BannerPresentation`:
a 1.4-second display with a caller-provided 1-second linear transition still
allocates 80x40 at 1.55 seconds, then allocates 0x0 after native retirement.
The previous candidate remains 80x40 and fails the latter assertion. No geometry
is published to control this release; the native `.removed` completion owns it.
Resize and measured-pile settling tests additionally check that unchanged
geometry does not keep invalidating measurement.

`HostLifecycleTests.swift` records model membership, native attachment, content
and host appearance/disappearance, and rendered frames for expiration, singleton
replacement, direct value changes, host/navigation removal, overlay removal,
parent identity replacement and animated parent removal. These are observational
controls, not assertions that destroying a host must trigger its inner slide.
The baseline assertion only ensures that each scenario began with visible content.

Historical singleton eviction and unanimated parent destruction already bypassed
the internal timed slide. An animated parent can fade its entire subtree instead.
Separate hosted diagnostics reproduced a pre-existing enqueue-versus-mount clock
hazard: a late-mounted presenter can lose its model before its own exit starts.
A full-screen-cover round trip did not cancel the timer in those controls. None
of these observations proves the cause of ordinary expiration disappearance on
the physical iPad. No manager clock or host persistence change is included.

## Known intentional differences from the reference

- Native nil scale replaces device-based 0.4/0.5 scaling.
- `maximumWidth`, finite host proposals and custom-content bounding can change
  wrapping, footprint and the visible portion of content.
- Actual measured pile heights replace frame hints/default estimates.
- The host owns safe-area policy, including tvOS; the old tvOS escape is absent.
- Built-in foreground ownership retains the intentional 0.1.0 white foreground.
- Drawing and interaction are bounded by the supplied host.
- Subpixel raster bounds can differ by less than half a point under explicit
  fractional scale because the adaptive footprint is measured before placement.

SwiftUI emits some `BannerHitRects` multiple-updates-per-frame diagnostics during
motion. These interaction-only preferences do not feed measurement; the counted
layout tests settle after geometry stops changing. No claim of warning-free
SwiftUI logs is made.

Physical-device disappearance remains unresolved; this document is not an
assertion of complete behavioral equivalence or readiness for publication.

## Final simplified-candidate verification

The final post-simplification verification is recorded separately from all earlier
width experiments. It includes macOS, iPhone, iPad and Duo hosted tests, tvOS,
iOS/tvOS Starter Debug and device-SDK Release builds, native lifecycle frames,
anchor independence, actual measured stacking, adaptive sizing, and diff checks.
Only completed runs of the final source snapshot count as final evidence.
Physical-device disappearance remains unresolved; simulator success is not a
publication recommendation or a claim of real-app integration success.

Final controlled runs of the simplified source snapshot:

| Platform | Tests | Failures | Skips |
| --- | --- | --- | --- |
| macos | 83 | 0 | 1 |
| iphone | 77 | 0 | 1 |
| ipad | 77 | 0 | 1 |
| duo | 77 | 0 | 1 |
| tvos | 76 | 0 | 0 |

The skip is composited Liquid Glass hierarchy capture; the foreground data
contract is covered separately. iOS/tvOS Starter Debug and device-SDK Release
builds passed. Diff whitespace checks passed. No production/test source changed
between these runs.

Initial Duo/tvOS attempts recorded 3 and 12 assertion failures respectively in
one timed-transition method each. System power logs confirmed display sleep and
repeated system suspension during those attempts. Their full source-identical
awake reruns passed; the original results and attachments remain recorded rather
than being overwritten. Animation-phase comparisons across suspension are not
valid timing evidence. These findings do not establish the cause of physical-iPad
ordinary-expiration disappearance. The candidate is for local integration testing,
not publication approval.


## Top-corner width and original artwork proportions (2026-11-30)

The working candidate now allocates top-leading and top-trailing independently
within their respective host halves. Each content proposal is host width / 2
minus two decorative insets; maximumWidth can reduce it further. This applies
when alone, paired, directly mounted or queued, and mirrors for RTL. Other anchors
retain the full inset proposal. Heights never reserve rows across anchors.

The original d6807c2 renderer used nil-scale defaults of 0.4 on iPhone, 0.5 on
iPad, and 1 elsewhere. The native-size replacement enlarged legacy art by 2.5x
and 2x respectively. Those defaults are restored; explicit positive finite scales
remain authoritative and GlassBanner retains explicit 1. Measured pile offsets
use the same effective scale as the presenter, avoiding double scaling.

The app-specific downward displacement had a separate concrete cause:
PlayerChrome rendered raw M3uItemDetailsView as a VStack row before the title's
host. The SDK cannot remove that app-owned row reservation. An app-side change was
briefly tried and then fully reverted because the authorized scope is SDK only.
The corrected-host fixture below is a diagnostic example, not an applied app change.

Validation for this update:
- Full macOS suite: 85 tests, zero failures, one existing glass-capture skip.
- Additional corrected-PlayerChrome hosted fixture: one test, zero failures, at
  widths 240, 360, 800 and 1920. Both content frames stay in their own halves;
  adding details changes neither the title's y position nor its host rectangle.
- iPad and iPhone selected suites: nine tests each, zero failures (default/explicit scale, raster
  widths, direct and queued top pairs, RTL/LTR, multiple host widths).
- Temporary app-side experiment: Debug iOS/tvOS simulator builds passed against
  remote 0.1.1. The experiment and app documentation changes were reverted;
  these builds are not evidence of the final SDK policy or an app integration.
- Whitespace checks passed in both working trees.

Logs are retained in /private/tmp/a1r2-width-fix-tests-resumed.log,
/private/tmp/a1r2-width-corrected-chrome.log, /private/tmp/a1r2-width-ipad.log,
/private/tmp/a1r2-width-iphone.log,
/private/tmp/a1r2-width-app-ios.log and /private/tmp/a1r2-width-app-tvos.log.
No commit, publication, package-resolution change or physical-device run is implied.


Duo follow-up (2026-11-30): nine selected tests passed on the iPhone Duo
simulator, including mounted-host resizing through 240/800/360/1920/120/800/240
points, original/default and explicit scales, direct/queued corner pairs and
RTL/LTR. The nil-scale raster is 48 points high for 120-point artwork, confirming
0.4 in this runtime. The separate new macOS mounted-resizing test also passed.

The first Duo attempt recorded 11 assertions from a 42-point translation of the
virtual capture canvas by the native window safe area, including clipped raster
widths. The test hosting controller now sets safeAreaRegions to empty because
these fixtures supply their own usable finite host. The original geometric
assertions (including the 1920-point case) are retained and pass. No SDK safe-area
exception or Duo-specific production branch was added. Apple's API contract:
https://developer.apple.com/documentation/swiftui/uihostingcontroller/safearearegions

Both the original and corrected logs are retained as
/private/tmp/a1r2-width-duo.log and
/private/tmp/a1r2-width-duo-corrected-canvas.log. macOS resizing evidence is in
/private/tmp/a1r2-width-resizing-macos.log. This covers simulated host resizing,
not a physical fold/unfold interaction. The unused temporary Duo simulator was
removed; the existing simulator was preserved. All experimental changes to the
iptvFaves source and project context were reversed, preserving pre-existing
working-tree changes. Final work is confined to the SDK repository.


## 0.1.3: strict midpoint drawing boundary

0.1.2 limits the measured resting footprint of each top corner, but its outer
clip is the full host. A native transition from the opposite edge can therefore
travel across the midpoint. A public-API fixture with a long unbroken synthetic
URL reproduces this: the 0.1.2 production sources record 32 failed midpoint
assertions in the inward-transition test, while the resting long-URL test passes.
This establishes an SDK transition gap, not the cause of all app URL overflow.

The correction applies a permanent half-host clip after native presentation for
top-leading/top-trailing and intersects interaction anchors with the same region.
Other positions retain the full-host clip. The drawing and hit shapes use fixed
layout-direction behavior because their paths already resolve physical RTL/LTR
coordinates; automatic shape mirroring would otherwise flip them twice.
Reference: [Apple Shape layout-direction behavior](https://developer.apple.com/documentation/swiftui/shape/layoutdirectionbehavior).

Original scale defaults, content width proposals, caller animation curves, timers,
measured stacking, native offsets and public API remain unchanged. The new resting
fixture covers ordinary and fixed-size long URLs, nil/explicit scale, widths
240/360/800 and both directions. The animation fixture covers both top corners,
both directions, direct/queued mounting and insertion/removal, requiring actual
visible samples. A macOS click fixture verifies visible top-corner content receives
clicks and the opposite half passes them through in both directions.

Read-only local app inspection still finds PlayerChrome directly mounting raw
M3uItemDetailsView outside BannerView. That path cannot receive SDK constraints.
No application file is modified by this correction; an app-rendered raw details
view remains a separate integration limitation. Merely updating a package cannot
change the layout of a view that bypasses its presenter.

Baseline log: /private/tmp/a1r2-midpoint-before.log. Final focused macOS log:
/private/tmp/a1r2-midpoint-final-targeted.log (two tests, zero failures).
Final verification used the unchanged correction sources:
- Complete macOS suite: 90 tests, zero failures, one existing glass-capture skip.
- Duo, iPhone and iPad: three selected tests each, zero failures (long URL at
  rest, midpoint containment during native motion, default/explicit proportions).
- Diff whitespace check passed. No app source or package resolution changed.

Full macOS evidence: /private/tmp/a1r2-midpoint-full.log. Platform evidence:
/private/tmp/a1r2-midpoint-duo.log, /private/tmp/a1r2-midpoint-iphone.log,
/private/tmp/a1r2-midpoint-ipad.log and
/private/tmp/a1r2-midpoint-platform-results.json.
The correction is tagged as SDK 0.1.3 for the existing update-and-test workflow.
These SDK results do not claim that raw app-rendered details inherit its limits.


## 0.1.4: final quadrant contract

The owner clarified that width AND height midpoints bound every banner, with
one exception: bottom-trailing piles may grow upward while retaining their
horizontal half. Single bottom-trailing banners remain in the lower quadrant.
The owner selected the leading half for topCenter/bottomCenter; those positions
are centered within that half and no longer straddle the width midpoint.

Finite measurement proposals now use half width and half height, preserving
outer and midpoint insets. Only bottomTrailing + stacks uses full height.
Intrinsic fallback hosts reserve enough room for the content plus the opposite
quadrant. Both static drawing clips and moving hit regions use these same bounds.
Original scale defaults, explicit scales, queue/timer policy and native caller
animation curves remain unchanged. Different anchors remain independently placed.

Hit diagnostics exposed a stale intermediate anchor rectangle when an extra
BannerHitRects preference was written back to state during placement. The final
implementation observes resolved anchor rectangles directly with onGeometryChange,
removing that additional preference cycle. It still uses interaction-only state;
rectangle updates never feed size proposals, host dimensions or padding.
Public click tests verify all six positions in RTL/LTR, moving hits, background
pass-through and stack gaps/removal. All four focused interaction tests pass.

Four focused quadrant raster tests pass on macOS: all positions at multiple
host sizes in direct/queued mode and RTL/LTR, the exclusive bottom-trailing pile
exception, native inward vertical insertion/removal, and width/height resizing
without remounting. Resistant 900x900 content makes both dimensions observable.
Historical tests were updated for the explicit new center alignment and bounds;
fixed-size raw native probe rectangles are not treated as their clipped paint.

The local app details path still bypasses the SDK. A minimal integration patch
is prepared at /private/tmp/iptvfaves-quadrant-integration/integration.patch,
but application changes require the owner's approval of the expanded scope.
No application file has been changed for this update.

Focused logs: /private/tmp/a1r2-quadrant-focused.log and
/private/tmp/a1r2-quadrant-observed-hits.log. Full and cross-platform verification
are recorded below after completion. Earlier hit diagnostics are retained outside
the checkout; their stale rectangles and outdated probe clicks are not final
verification results.


Final 0.1.4 verification (unchanged Swift source/test hashes):
- The complete macOS run executed 94 tests, with one existing glass-capture skip.
  Four assertions failed in one wall-clock animation method during concurrent
  simulator rendering. All other methods passed. The failed method was rerun
  alone with an idle assertion and unchanged assertions/sources: one test, zero
  failures. Across these completed runs, all 93 non-skipped methods passed.
  The first failure is preserved, not reclassified as a successful full run.
- Duo, iPhone, iPad and tvOS 27.0: seven selected tests each, zero failures,
  covering all quadrant positions, width/height resize, the pile exception,
  native motion, long URLs and original/explicit scale.
- Additional tvOS custom-button focus check: one test, zero failures.
- Source/test SHA-256 hashes remained unchanged throughout the platform batch
  and isolated macOS retry. Diff whitespace checks passed.

Evidence: /private/tmp/a1r2-quadrant-full.log,
/private/tmp/a1r2-quadrant-animation-serial.log,
/private/tmp/a1r2-quadrant-platform-results.json, the adjacent per-platform logs,
and /private/tmp/a1r2-quadrant-tvos-focus.log. These are SDK fixtures, not a claim
that the unchanged application's raw details view now uses SDK constraints.
The prepared app integration patch remains unapplied pending approval.
