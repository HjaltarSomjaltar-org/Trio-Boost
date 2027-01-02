# BGTP G7 Capability Lab — Fenix 7 — v0.2.1
Offline benchmark in the existing BGTP Direct CGM app identity. This update temporarily replaces the G6 experimental app on the watch; it cannot collect G6 or G7 readings. The G6 branch and source remain unchanged. Returning to G6 through the store would require a separately built higher-version package signed with the same developer key. No CGM or Bluetooth access, no pairing, no glucose data, no network, no background or storage permissions. No sensor is needed. Press START to generate two ephemeral P-256 key pairs and check that native ECDH produces equal, nonzero 32-byte results in both directions. Measures key generation and total elapsed time, displays only aggregate outcomes. Requires physical watch validation; compile success does not establish hardware support.

## Scope
This is a generic Watch API feasibility check, not a G7 driver. It does not implement a medical protocol, authenticate a CGM, or establish that Garmin's native P-256/ECDH API is sufficient for G7 pairing. G7SensorKit's iOS implementation uses additional cryptographic primitives and an asynchronous BLE stack; these must be assessed separately. No G6, G7 or Trio therapy logic changed.

API references:
- https://developer.garmin.com/connect-iq/api-docs/Toybox/Cryptography/KeyPair.html
- https://developer.garmin.com/connect-iq/api-docs/Toybox/Cryptography/KeyAgreement.html
- https://github.com/loopandlearn/G7SensorKit/tree/trio-next-dev

## v0.2.1
Adds SHA-256 (abc) and HMAC-SHA256 (RFC 4231 case 1) known-answer tests, an arbitrary 257-byte local buffer split into 20-byte chunks and reassembled, and minimum **sampled** free app memory with total capacity. Buffer test is not a BLE transport test; there is no radio access. User photo confirmed v0.2.0 on Fenix 7: P-256 and ECDH PASS, 60 ms key generation and 125 ms total. This does not establish CGM compatibility. All new tests require a new hardware run.
