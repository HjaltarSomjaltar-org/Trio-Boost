# BGTP for Garmin Fenix 7
Titanium Precision v1.3.1 (user-supplied reference): date and large gold clock with Boost mark, dominant glucose with matching dynamic trend/delta, central Boost messages, aligned IOB/TBR/ISF, HR/steps row and battery. Trio's dark activity colors (HR coral #FF6267, steps mint #43DDC2) and BG/ISF anchors use nearest native 64-color MIP values. Same configurable neutral text and warm gold frame. No COB/TIR.
This release keeps the same private beta identity and source transport. Loop age is displayed within its status ring; CGM age is explicitly separate.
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

Version 1.3.1 uses larger fixed-height numeric glyphs for clock, glucose and IOB/TBR/ISF, and stronger default gold with a new neutral-text preference key. Other selectable colors remain available. No dosing or transport changes. Numeric glyphs rasterized from DejaVu Sans Condensed Bold (DejaVu fonts license).
