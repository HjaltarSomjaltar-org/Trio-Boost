# BGTP for Garmin Fenix 7
Titanium Precision HD v3.1.1: actual Trio Boost brushed-gold/cyan lightning icon rendered at 30×30 in the native MIP palette, moved fully inside the round display; clock spacing adjusted to avoid overlap. v3.1.0: refined the approved 260×260 Fenix 7 face with larger BG and stronger typography, two-tone champagne-gold rails, a thicker loop freshness ring, larger therapy values, complete native-pixel footprints, and centered battery. All labels retain circular bounds checks and font-size fallback. Preserves native MIP dynamic palette, user-selected neutral foreground, stable app identity, loop freshness and data handling. No COB/TIR.
Builds from tim2000s/BoostGarmin trio commit 5e25319ef10e1706cce5dffdded4d666a69d8ecd; the overlay does not edit the activity transmitter.
BGTP's private beta uses 1345ae6f-5483-4607-a16e-a6176f40a0a9. The paired BGTP Trio app offers BGTP Garmin separately from Boost. The status ring represents enacted loop freshness, not proof that closed-loop dosing is enabled; Trio's existing wire payload has no explicit loop-mode field.
The original upstream UUID was rejected by Garmin as already registered; this private beta uses a distinct UUID instead. Do not publish a public store release without appropriate source permission.
Boost phase and dose (including dose limits/reason) are decoded from existing Trio fields and aged by boostDate. No symptom/dosing settings or algorithm changes.
## Signing
Without a repository secret, the workflow uses a disposable key and creates CI test artifacts. Do not upload that IQ to the store.
For a stable beta, keep a private 4096-bit RSA PKCS#8 DER developer key and put only its base64 representation into repository Actions secret BGTP_GARMIN_KEY_BASE64. Never commit or share the private key.
Keep the existing watchface as a backup until the new beta is installed and data/HR/steps are verified.

## Beta installation
Download the BGTP-Fenix7 artifact (not BGTP-Fenix7-CI-only), extract the .iq package, and use the developer dashboard beta-test upload. Only install it after the dashboard accepts the app identity and signature; keep the original watchface available until data exchange is validated.

The original Boost timestamp validation is intentionally retained: if the phone does not supply a current matched Boost record, 'Boost data unavailable' is displayed instead of reusing stale dosing messages. The phone's transport and dosing algorithm are not changed.

v3.1.3 replaces the hatched rim with a single native bronze hairline and 12 distinct slotted gold screw heads; refines the footprints and separates the date and Boost text from adjacent rails. The v3.1.2 ISF transport and palette are unchanged. ISF coloring now uses the optional `therapyISF` reference (scheduled Therapy ISF in raw mg/dL/U) from the paired BGTP Trio app; the displayed ISF remains the calculated loop value. If the phone is older or the reference unavailable, the ISF is neutral titanium instead of using a guessed baseline. The 64-color MIP palette quantizes gradients.

The watch emblem is derived from the exact Trio app icon in iOS commit 0a7c67f683ff663dec4aa8bd3e04e4aa434a4c5a (source PNG SHA-256 cb4d8a0233fb460ed2a864767ec9f904f106804b2ab63b5ac135746fa53d928c), downsampled with Lanczos and mapped to a limited native gold/gray/cyan MIP palette. Fine brushed texture is necessarily limited at 30×30.

v3.1.4 connects all four horizontal rails to the outer screw heads; the two detached center-rail end caps move onto the circular rim. Existing data layout, colors, and typography are unchanged.

v3.1.5 removes the two extra screws introduced in v3.1.4 and connects the lower central separator directly to the existing nine- and three-o'clock rim screws. Exactly twelve regularly spaced rim screws remain; all other layout and data behavior is unchanged.


v3.1.6 increases the two Boost rows' measured height from 12 to 16 native pixels, and therapy values from 24 to 28; the lower rail moves three pixels, without changing its existing screw anchors. Full strings remain bounds-checked, with the original no-truncation fallback. Dynamic colors, data transport and dosing are unchanged.


v3.1.8 adds a default-on, user-selectable Low Power Watch Face. It uses Garmin's sleep/wake callbacks; standby displays actual glucose, trend, delta, freshness, time/date, loop freshness and battery in the selected metal theme. Switching off preserves the full face at rest. Rendering skips unchanged MIP frames, caches a bounded set of vector fonts and precomputes the static screw geometry. No background service or phone transport cadence changes, no new timers or partial-update loop. Battery savings require on-device measurement.
