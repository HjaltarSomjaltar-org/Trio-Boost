# BGTP G7 Capability Lab — Fenix 7 — v0.2.5 (synthetic BLE fixture)
Synthetic BLE fixture and offline benchmark in the existing BGTP Direct CGM app identity. This update temporarily replaces the G6 experimental app on the watch; it cannot collect G6 or G7 readings. The G6 branch and source remain unchanged. Returning to G6 through the store would require a separately built higher-version package signed with the same developer key. No CGM access, no glucose data, no network, no background or storage permissions. Bluetooth is used only by the synthetic fixture bench; the offline benchmark has no radio access. No sensor is needed. In the offline benchmark (Menu), press START to generate two ephemeral P-256 key pairs and check that native ECDH produces equal, nonzero 32-byte results in both directions. Measures key generation and total elapsed time, displays only aggregate outcomes. Requires physical watch validation; compile success does not establish hardware support.

## Scope
This is a generic Watch API feasibility check, not a G7 driver. It does not implement a medical protocol, authenticate a CGM, or establish that Garmin's native P-256/ECDH API is sufficient for G7 pairing. G7SensorKit's iOS implementation uses additional cryptographic primitives and an asynchronous BLE stack; these must be assessed separately. No G6, G7 or Trio therapy logic changed.

API references:
- https://developer.garmin.com/connect-iq/api-docs/Toybox/Cryptography/KeyPair.html
- https://developer.garmin.com/connect-iq/api-docs/Toybox/Cryptography/KeyAgreement.html
- https://github.com/loopandlearn/G7SensorKit/tree/trio-next-dev

## v0.2.1
Adds SHA-256 (abc) and HMAC-SHA256 (RFC 4231 case 1) known-answer tests, an arbitrary 257-byte local buffer split into 20-byte chunks and reassembled, and minimum **sampled** free app memory with total capacity. Buffer test is not a BLE transport test; there is no radio access. User photo confirmed v0.2.0 on Fenix 7: P-256 and ECDH PASS, 60 ms key generation and 125 ms total. This does not establish CGM compatibility. All new tests require a new hardware run.

## v0.2.2
Default screen tests an explicitly configured virtual iPhone peripheral; no CGM profiles, writes, bonding requests, medical data, storage or network. A 45-second bound; START stops, unpairs only the fixture. Menu opens historical offline tests. In LightBlue create a blank virtual device BGTP TEST; service d14af680-8435-46ce-a2d9-530cbd330001; characteristic d14af680-8435-46ce-a2d9-530cbd330002; Read permission/property only, value hex 42475450 (ASCII BGTP). Start advertising this custom service. Three sequential reads must exactly match the fixture. No claims about sensor protocol or notifications; no clinical use. Hardware testing required.

## v0.2.3
Photo showed timeout with no fixture match in v0.2.2; the old scan timer was match-only and could not distinguish no results from no match. New counters: profile/scan/stop acknowledgement, scan callbacks, received scan records (not unique devices or RF packets), names present, exact fixture name, records with service UUID, exact fixture UUID, raw little-endian fixture byte-pattern matches (diagnostic only), parsing errors. A match from the parsed service UUID (native equality or exact bytes) remains the sole connection criterion. Neither name nor raw pattern alone can authorize pairing. No unrelated data persisted or displayed. Timeout identifies stage; UUIDs and value unchanged. Hardware result pending.

## v0.2.4
A/B user photos: with fixture enabled 251 name matches, disabled 0; exact UUID remained 0. For a standalone synthetic fixture only, rename LightBlue device to **BG7Q42**, preserving service/characteristic/value. The app uses numeric exact-name comparison with positive and negative startup controls or exact parsed service UUID bytes; it pauses after scan stop to require explicit second START. If no confirmation within 45 seconds, it stops without pairing. The only read is under the configured custom service and characteristic. No broad name matching, medical profiles, writes, or requests to bond. Corrected display of asynchronous stop acknowledgement after timeout. Hardware validation pending.


## v0.2.5
LightBlue log confirms the name-only advertising request and separate custom GATT service registration. The Garmin connection consent prompt may hide the view; the previous onHide cancelled every active stage. Preserve only the explicitly confirmed, bounded connection stage across a temporary hide, with no reads while hidden; check the same deadline on return. Back or app stop cleans up the fixture; no automatic retries. Display hide/show and connection callback counts, first link time, service and characteristic discovery, and separate link/GATT timeouts. No changes to the fixture UUIDs, value or name. Hardware validation pending; the prompt lifecycle remains a hypothesis.
