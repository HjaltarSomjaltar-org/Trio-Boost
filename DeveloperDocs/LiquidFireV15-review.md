# Liquid Fire V15 — experimental Trio source integration

This branch is based on the user's existing **dark-fire-v5** commit `c85d3330fc2ce6268ccb08f846d16ba86aa9736f` (the functional base shown in TestFlight). The official V15 theme source files were copied from `HjaltarSomjaltar-org/LiquidFireV6`, branch `liquid-fire-theme`, commit `d214ae5f271f538bb8939de45f55188190806726`.

## Review scope
- Retains the V5 iOS target, identifier, entitlements, app groups, models, services, pump/CGM integrations, Watch/Garmin code, APS/Boost logic, controls, chart data/units, chart thresholds, and alert behavior **as source**. This includes the existing Boost message payload for Garmin (`boostPhase`, `boostDose`, `boostMealState`, `boostDoseTone`, `boostDate`), and the existing HR/steps feed. No medical model, services, or algorithm files are edited.
- The V5 surface call sites are retained but their shared neutral renderer is replaced with V15 Metal, organic obsidian panels, ambient background, original shader/clock/reflections and a small appearance-only Settings screen. The chart background is deliberately quieter. Clinical status colors, existing tinted controls, circular glucose ring and clinical actions retain their underlying semantics. No new overlay intercepts touches.
- The build's Fastlane What to Test metadata starts with "Liquid Fire V15" for this branch. Existing bundle identifier and build pipeline are otherwise unchanged; no upload is invoked by this source commit.
- Review actual diffs and run full clean-simulator and original functional regression tests, checking all alerts, controls, chart readability, dynamic type, contrast, motion, thermal/battery behavior, background behavior, and Garmin messaging. No production or in-vivo safety claim is made. Do not install an unvalidated build over the app controlling a real pump.
- The original `boost-in-trio` and `dark-fire-v5` branches remain untouched.

## Accessibility regression fix
The earlier integration returned the original black/gray fallback whenever Reduce Transparency or Increase Contrast was enabled. Dark-mode neutral panels, menus, screen background and navigation now keep the authentic V15 renderer in those modes, using opaque faces, static lava and stronger contrast where appropriate. Reduce Motion continues to pause animation. Test the dashboard and settings on-device in all accessibility combinations before approval; verify legibility and touch targets. Only decorative rendering changes in this fix.

## Synchronization
`boost-in-trio-upstream` is a clean pointer to Diabettech's `boost-in-trio` branch, initially commit `f9641ffc750808703b61c098d548147c721c555b`.

From a clean checkout of this repository, with normal access to origin:
```sh
git fetch origin
git switch liquid-fire-v15
sh scripts/sync-liquid-fire-v15-review.sh
```
The script fetches Diabettech, advances only the upstream mirror if the update is a fast-forward, and prepares a local review merge into a new review branch when there are new upstream commits. It never pushes Liquid Fire automatically, never changes `boost-in-trio` or `dark-fire-v5`, and never starts a production build. Resolve conflicts and validate the changes before publishing the review.
