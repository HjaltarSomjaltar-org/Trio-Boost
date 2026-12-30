# BGTP for Garmin Fenix 7
Vivid MIP v1.4.1: battery moved below the loop indicator; the bottom row now contains two wider groups with large, separate footprint and heart icons. Rebalanced entire 260×260 circular layout following the approved preview. Compact date/time and Boost bands, central BG, three equal therapy columns and larger vitals nearer the wider part of the display. Native 64-color high-contrast palette and complete footprint symbols. Same app identity, neutral font-color preference, loop freshness and data handling. No COB/TIR.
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

The ISF display retains its existing 100 mg/dL/U color reference because the current Trio payload does not include scheduled Therapy ISF separately. The actual displayed ISF is still received from Trio.
