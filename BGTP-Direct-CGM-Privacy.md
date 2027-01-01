# BGTP Direct CGM — Privacy notice (private experimental beta)

Last updated: 2 January 2027  
Application ID: 78acb3db-5fbd-4b2d-a3c0-47ab29e8c1f4

## Scope and purpose

BGTP Direct CGM v0.1.2 (and earlier v0.1.0–0.1.1) is a private Connect IQ test application for Garmin fēnix 7. It is intended for personal, non-clinical bench testing with a separate Dexcom G6 or compatible Anubis transmitter, not a sensor used for treatment. It is not affiliated with Garmin or Dexcom, is not clinically validated, and is not intended for medical decisions, alarms or insulin dosing.

## Data used

The app processes the configured transmitter identifier and selected connection slot, glucose readings, trend, transmitter and reading timestamps, sensor session timing, transmitter low-battery flags, connection status, and display/background settings. Glucose data is sensitive health information. These data are used to establish and verify the experimental Bluetooth connection, display readings and their age, maintain a local history, and make a reading available to a future compatible private companion watch face.

## Storage and sharing

The app connects directly to the configured transmitter using Bluetooth Low Energy. It stores the most recent accepted reading and associated metadata, configuration and connection status in Garmin application storage. Its local history retains up to 72 observed glucose samples within approximately six hours relative to the newest accepted reading. The retained latest sample and history may remain on the device until replaced or application storage is cleared; stale data must not be interpreted as current.

A Connect IQ private complication can expose a timestamped glucose value, trend and source to compatible applications signed by the same developer; it does not expose the transmitter ID in that payload. The current BGTP watch face does not consume this feed yet. The app itself does not send data to a developer-operated server, send phone messages, use internet requests, include advertising or analytics, or sell data.

Garmin Connect, device firmware, and the transmitter are separate systems with their own settings and privacy practices. This notice does not claim that those systems never process or synchronize data.

## Choices and contact

Background reading is disabled by default and can be disabled again in application settings. The user can stop foreground scanning and uninstall the application. Manage any retained local settings or data through the device and Garmin application management tools. Uninstalling or clearing local data does not necessarily remove data held separately by other systems.

For privacy questions or requests, use the developer contact provided in the Connect IQ listing, if available, or contact the maintainer via the [project repository](https://github.com/HjaltarSomjaltar-org/Trio-Boost). Do not post transmitter identifiers, glucose readings or other personal or medical information in public issues.

This notice applies only to BGTP Direct CGM v0.1.0–0.1.2, not Trio, the separate BGTP watch face, or other applications.

## Scan-only diagnostics (v0.1.1)
The default scan-only diagnostic mode counts advertisements, unnamed advertisements, Dexcom name and FEBC service matches, and matching configured ID suffix candidates. It displays the last matching signal strength. Counts are temporary in memory; the app does not save nearby device identifiers or upload scan results. This mode does not initiate a connection or publish glucose data and prevents scheduled background collection by the application.


## Aggregate diagnostics (v0.1.2)
The scan-only mode now also counts whether advertisement data is present (length only), any advertised UUIDs, inspection errors, strongest observed signal, and an approximate bounded count of nearby devices. Up to 24 scan-result references are retained transiently in memory for comparison and released when scanning stops. No raw bytes, device names, or nearby identifiers are displayed, logged, saved or uploaded by this diagnostic mode. No connection or glucose data is initiated or published by these changes.
