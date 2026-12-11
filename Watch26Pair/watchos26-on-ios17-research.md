# watchOS 26 new pairing on iOS 17.1.1: research notes (2026-11-10)

Static analysis only: iOS 17.1.1 (21B91, from iPhone 15 + dsc) vs iOS 18.6.2 (22G100 IPSW),
plus LordixDemon/apple_watch_connector. Nothing tested against a real watchOS 26 Watch.

## Layers and gap

| Layer | iOS 17.1.1 | iOS 18.6.2 | Action needed |
|---|---|---|---|
| Version gate (NRPairingCompatibilityVersionInfo) | present | present + compat index plist | hook (34306/watched) |
| Advert parsing | 8-char advertised name, key `v` → strategy clamp 0..4 | WatchSetupAdvertisementIdentifier + WatchSetupExtendedMetadata (FE25) | add FE25 parser (repo advertisement.rs has bit layout) |
| BLE pairing pipe (bluetoothd) | encryption forced without com.apple.bluetooth.internal | same policy | terminusd already entitled; reuse its endpoint |
| BT bond (LE SC OOB) | CBPairingAgent: pairPeer:options:, retrieveOOBDataForPeer:, setOOBPairingEnabled:forPeer:, respondToPairingRequest:... all present | terminusd 18 uses them ("selfManagedBluetoothPairing", "isModernPairing") | callable on 17 |
| IKE engine (NetworkExtension NEIKEv2) | single classic DH in NEIKEv2IKESA; no PPK, no IKE_INTERMEDIATE, no multi-KE, no X448/ML-KEM/SPAKE2+ | NEIKEv2KeyExchangeHandler{ECDH,MLKEM,MODP}, IntermediatePacket, FollowupKEPacket, SecurityContext, PPK, setKemProtocols/setAdditionalKEMProtocols | replace engine for terminusd sessions |
| Ordinary Class C/D IKE (post-pair) | n/a | X448 + ADDKE1 ML-KEM-768, AES-256-GCM, PRF-HMAC-SHA2-512 (repo OrdinaryIkeSaInit.java, Ultra 2) | same replacement engine |
| ESP / kernel SA | NEIPSecSAKernelSession addSA:/updateSA:/removeSA: via PF_KEY; AES-256-GCM supported | same | reuse as is |
| NanoRegistry properties | 59/60 of iOS 26.6 phone keys known (missing medicationScheduleCompatibilityVersion) | — | add one key |
| IDS topics | most alloy topics present (pbbridge, preferencessync, bulletindistributor, findmylocaldevice, clockface.sync, wifi.networksync, ...) | — | check pairedsync/telephony/idscredentials |

## terminusd ↔ NEIKEv2 boundary (same signature in 17 and 18)

- Init: `-[NEIKEv2Session initWithIKEConfig:firstChildConfig:sessionConfig:queue:ipsecInterface:ikeSocketHandler:kernelSASessionName:packetDelegate:]`
- Responder: `NEIKEv2Listener initWithListenerIKEConfig:kernelSASessionName:packetDelegate:listenerQueue:delegate:delegateQueue:`
- Control: connect, disconnect, sendPrivateNotifies:..., sendKeepaliveWithRetries:...
- Callbacks: setStateUpdateBlock:, setChildStateUpdateBlock:, setConfigurationUpdateBlock:, setPrivateNotifyStatusEvent:, setShortDPDEventBlock:, setCustomIKEAuthPrivateNotifies:, setNegotiateMOBIKE:
- IKE packets go through packetDelegate (Bluetooth), not UDP.
- terminusd 18 adds only setPpk:/setPpkIDType:/setPpkMandatory:/setRequestPPK:, setKemProtocols:/setAdditionalKEMProtocols:, plus "modern pairing" control/auth glue.

A replacement engine must provide: IKE_SA_INIT + INTERMEDIATE + multi-KE (X448, ML-KEM-768/1024), SPAKE2+/PPK auth for pairing,
private notifies, keepalive/DPD, delete/expire handling, and install child SAs through NEIPSecSAKernelSession.

## Open questions (need a real watchOS 26 Watch)

- Does the Watch accept an iOS 17 phone (properties, versions) after IKE succeeds?
- Exact control-session / PPK message flow in terminusd 18 versus repo `watch-pairing`.
- Rekey timing and behaviour on long-lived Class C/D sessions.
