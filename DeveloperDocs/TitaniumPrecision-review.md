# Titanium Precision — visual review branch

Base: liquid-fire-v15, retaining the Dark Fire V5 Boost/Garmin functionality. The
original Boost in Trio top-row arrangement is restored into a shared titanium
instrument: pump left, glucose center, Loop right. IOB and COB return to the
horizontal meal strip with the alarm button. The existing actual basal/TBR
status is visible above the chart, including manual and suspended states.
The three existing chart tracks, forecast logic and gestures are retained.

- Static titanium micrograin (Metal shader) and chamfered machined frames;
  rivets on the instrument and chart. No flames, glowing magma or glucose ring.
- Leading Trio Boost logo, static metallic surfaces and native navigation;
  central treatment action has metallic key chrome.
- Only internal insulin events already flagged as an SMB get a hexagonal
  bolt marker. The amount-dependent height, dose-color mapping, timestamp, glucose
  association and annotation spacing are unchanged. Head width remains zoom-aware
  to avoid hiding adjacent events. Manual and external delivery retain their
  original distinct symbols; chart legend explains the new marker.
- Matching static titanium lock-screen Live Activity frame and expanded
  Dynamic Island underline; glucose colors, stale state, Boost text, widget
  options, watch layout and ActivityKit payload remain unchanged.
- Appearance preferences affect the decorative materials only. Existing identity,
  signing configuration and normal build workflow are unchanged. The theme branch
  TestFlight note is Titanium Precision.

The rendered concept is a visual target, not a simulator screenshot. The simulator
workflow is unsigned and does not upload to TestFlight. Independent developer
review and tests with simulated data are required before any real-device
treatment use. Check small phones, content sizes, stale/expired CGM, pump alerts,
loop status, chart marker legibility at every zoom, manual/external insulin,
and Live Activity / Dynamic Island / Garmin before approval. Same app identifier
as the daily app; do not install an unvalidated build over the daily app.

## Opaque accessibility rendering
Dark-mode screens, chamfered panels, instrument faces, treatment key, navigation rim and the lock-screen Live Activity now retain their opaque static titanium styling when Reduce Transparency or Increase Contrast is enabled. Increased contrast reduces decorative sheen on the faces and increases outline contrast. No medical data, chart geometry, event markers, foreground clinical colors or actions are modified. Check actual device appearance and readability in both accessibility modes before approval.
