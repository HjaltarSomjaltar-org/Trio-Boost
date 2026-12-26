# Obsidian Nova — visual review branch

Based on liquid-fire-v15 (V5 Garmin and Boost features inherited). This is an experimental
visual-only branch. It must not be used for actual insulin delivery before independent
review and functional validation. The visual mockup is an art direction reference rather
than a verified simulator screenshot.

- New ambient shader uses a dark stone field, two localized molten ribbons and restrained
  animated highlights. Original V15 shader and visual preference keys remain available.
- Sculpted hero shape with no glucose ring, large glucose value, actual trend/delta, units
  and unchanged freshness/expiration tags. The loop indicator is a separate clinical status
  indicator and has not been removed or recolored.
- Pump/loop cards, rectangular chart, IOB/basal strip, settings and menu pane backgrounds
  use multilayer black glass with cold specular edges and localized hot rim illumination.
  Compact cards are static to limit rendering cost. Hero and ambient honor Reduce Motion.
- Home logo is anchored to the leading edge. The native tab bar is retained with a decorative
  rim; the central treatment action has polygonal chrome. No new actions or therapy settings.
- Existing clinical value formats, colors, stale state, status calculations, chart inputs,
  gestures, accessibility descriptions, Boost payload, bundle IDs, signing configuration and
  normal build workflow are unchanged. TestFlight note for this branch: Obsidian Nova.
- Simulator-only branch workflow performs compile check without signing or uploading.

Before considering distribution: review the comparison with liquid-fire-v15, compile on
Xcode, exercise all settings/device/meal workflows with simulated data, inspect real iPhone
layout including sensor warnings and Dynamic Type, confirm no clipping, contrast, background
GPU load and exact Garmin/Boost behavior. Do not install an unvalidated build over the
daily treatment app: they share the identifier.

## Opaque accessibility rendering
The original dark-mode fallback could suppress the ambient shader, organic hero, metal bevels and treatment/navigation chrome when Reduce Transparency or Increase Contrast was enabled. The dark-mode renderer now uses the same opaque Obsidian Nova shapes and static texture in those modes, disabling decorative animation and outer blur and increasing outline contrast where appropriate. Light mode and clinical tinted controls retain their existing behavior. Verify both accessibility settings on a simulator and a device before distribution; a compile alone does not validate the art direction or usability.
