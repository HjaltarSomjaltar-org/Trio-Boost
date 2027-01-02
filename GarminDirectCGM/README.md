# BGTP Direct CGM — G6 / Fenix 7 — experimental 0.1.4

Separate Connect IQ device app, not an update to BGTP Watch Face, and not a primary CGM receiver, alarm or insulin dosing input. Do not pair with a sensor used for treatment. Validate against a separate bench sensor/transmitter and an independent reference before considering any real-world integration.

## Implemented
- Settings: six-character G6 transmitter ID, disabled by default; explicit spare Anubis or unused receiver-only test slot; display units; background disabled by default.
- Foreground START scan, identity challenge verification, manual-only bonding, read-only time and glucose requests, response CRC/active session/state/timestamp checks, 6-hour local history and 3-hour graph, stale/invalid indication.
- Automatic short background attempt at the Garmin 5-minute minimum, only when user enables it and a foreground read on the exact ID and slot has succeeded. No new bond requested from background. On Fenix 7, legacy BLE bonding and the 30-second background limit may prevent reliable capture. This is a prototype, not a validated collector.
- Single private complication ID 0, same developer key as BGTP: atomic string v1|g6|Unix seconds|raw mg/dL (39 = LO, 401 = HI)|trend in tenths of mg/dL/min or na. Invalid sentinel v1|invalid. A future subscriber must reject old, invalid, unknown-source, or malformed payloads and keep direct glucose isolated from dosing. No face code changed.
- No session start/stop, reset, calibration, advertising settings, insulin, Internet or phone data commands. No automatic phone-slot selection or slot fallback.

## Validation required
Build success is not hardware success. Test with spare G6/Anubis transmitter outside therapy, compare sensor timestamps/values and connection continuity, verify bonding, duplicate rejection, CRC/state rejection, stale expiration, restart, permission behavior, background timing, battery and parallel slot isolation. Fenix 7 may not support the necessary legacy bonding path. No backfill from sensor, no alarm, no transmitter lifetime estimate yet. Local history only retains observed valid samples. Compile with CI; no public store release until tested.

Protocol references: trioneer-dev/G6SensorKit at 7b807549625e53c19f2d760eaa9581829369b7f0; MIT license included. Garmin Connect IQ BLE and Cryptography APIs, Complications API, and Background service docs.

## Scan-only diagnostics (default from v0.1.1)
START listens for BLE advertisements for at most 345 seconds, without registering a GATT profile, pairing, bonding, reading glucose or writing commands. Counts are advertisement reports, not unique devices. FEBC is the G6 advertisement service; an unnamed FEBC packet or matching ID suffix is only a discovery candidate, not an authenticated transmitter. View counters, signal strength, and scan state. Scan-only blocks automatic background collection and the bench connection path even if old settings enabled them. The diagnostic counters are temporary and do not persist or publish data. Keep scan-only enabled for diagnosis; connection testing remains restricted to separate bench hardware.


### v0.1.2 diagnostic counters
Rx and No name count reports, not verified devices. Raw/Empty count nonempty versus unavailable advertisement payloads (length only); UUID counts reports with any advertised service and Err counts UUID inspection failures. Best RSSI is the strongest report from any nearby peripheral, not a transmitter match. Seen is a bounded estimate of distinct devices (up to 24, + indicates overflow); rotating addresses and API behavior can affect it. Other err counts exceptions from name, raw data, RSSI and device comparison accessors. Scan elapsed time remains displayed after completion. No advertisement bytes, names or nearby device identities are persisted or uploaded; temporary ScanResult references are released when the scan ends. Validate with an ordinary non-medical BLE peripheral first. These counters do not establish transmitter identity, compatibility or safe clinical operation. No changes were made to the connection, collection, or dosing paths.


### v0.1.3 foreground bench trace
The separate-sensor bench screen shows the last stage, stage duration, total time, whether a connected callback occurred, most recent BLE callback and numeric operation status, and the previous three completed stages. Trace values are transient, with no identifiers, glucose, authentication payloads or new transmissions logged. The scan-only mode, existing BLE operations, their ordering, slot settings, read validation and background behavior are unchanged. The final stage and reason remain visible after failure. This does not establish reliable or clinically validated operation; do not pair with a sensor used for treatment.


### v0.1.4 foreground bench timing
Intermediate foreground status strings no longer trigger persistent object-store writes before BLE requests; the in-memory stage trace already supplies foreground status. Final accepted/rejected storage behavior and background status writes are unchanged. The trace now shows whether the peer token hash matched ("Peer OK") and whether the explicit authentication reply was received ("None", "Accepted", "Rejected", or "Invalid"). Neither peer matching nor a BLE write acknowledgement establishes successful authentication. The authentication algorithm, command sequence, slot handling, checks, timeouts, scan-only mode and background scheduling are unchanged. This removes a possible timing contributor, not a proven fix for the disconnect. Test only with the independent bench sensor.
