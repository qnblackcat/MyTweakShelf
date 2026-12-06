# FindMyInspector: why a mismatched AirPods Pro 2 can't use Find My / Precision Finding

> Sections 1–8 cover the beacon path (`searchpartyd`), which turned out to be impossible to fix.
> Sections 9–11 cover the iCloud (FMIP) path, which works. Version 0.1.3 restores Play Sound and
> Notifications on the AirPods card of a mismatched set.

Device: iPhone 15 Pro, iOS 17.1.1 (21B91), roothide jailbreak.
Earbuds: AirPods Pro 2 (product id 0x2014) with one bud replaced by a retail unit, so the set is mismatched.

## 1. Question

A mismatched set cannot use Find My: no location, and no Precision Finding ("Find Nearby", UWB via
the iPhone's U2 chip and the UWB chip in the case). Where does it fail, and can a hook fix it?

## 2. Background

- Only the **case** of AirPods Pro 2 has a UWB chip. The buds have none, so they can only play a
  sound and be ranged coarsely over Bluetooth.
- Find My uses two separate data sources:
  - The **device list** in the Find My app comes from the iCloud server (FMIP, `findmydeviced`).
  - **Beacons** (network location, Play Sound / Find Nearby for accessories) are managed by
    `searchpartyd`; its data lives under `/var/mobile/Library/com.apple.icloud.searchpartyd/`.
- Each part (case, left bud, right bud) has its own Find My key in firmware. During pairing the
  key of each part is registered with the account, and `searchpartyd` creates one beacon per part
  inside a beacon group.
- Find Nearby needs the case's beacon (owner key) to recognise the case over Bluetooth, wake the
  UWB chip and open an encrypted ranging session. Without the beacon the button never appears.
  This is general knowledge; the UWB flow inside `FMFindingUI` was not reverse engineered.

## 3. `searchpartyd` data on disk

The directory contains `OwnedBeacons`, `OwnedBeaconGroups`, `BeaconNamingRecord`, `KeySyncRecord`,
`KeyAlignmentRecords`, `Keys`, ...

- Each `*.record` is a bplist `[nonce (16 B), tag (16 B), ciphertext]`, i.e. **encrypted**
  (AES-GCM, key in the keychain). The content cannot be read directly.
- Before re-pairing: 7 owned beacons and 1 owned beacon group.

## 4. Tool: the FindMyInspector tweak

- Injected into the Find My app (`com.apple.findmy`). Read-only, logs to `tmp/FMI.log` inside the
  app's data container.
- On roothide the app must be enabled in the Bootstrap app list for the tweak to load.
- API used (`SPOwner.framework`, class `SPOwnerSession`):
  - `allBeaconsWithCompletion:` (completion `^(NSSet *)` or `^(NSSet *, NSError *)`)
  - `beaconGroupsForUUIDs:completion:` (completion `^(NSSet *, NSError *)`)
  - `beaconForUUID:completion:`, `beaconGroupForIdentifier:completion:`, `unknownBeaconsForUUIDs:completion:`
  - Block signatures come from the extended type strings in SPOwner 17.1.1 (`ipsw dyld extract`,
    then `strings`). Only the first block argument is used, so both forms are safe.
- Fields are read with `valueForKey` inside `@try`. `role.role` and `role.roleId` throw
  `NSUnknownKeyException` and were dropped.

## 5. Results

### 5.1 `allBeacons`

Six beacons, **none is the AirPods**:

| Kind | type | Note |
|---|---|---|
| Third-party tracker (wallet) | accessory | |
| AirTag | durian | |
| Apple Watch | selfBeaconing | |
| iPhone (this device) | selfBeaconing | |
| MacBook Air | selfBeaconing | |
| iPad Pro | selfBeaconing | |

No beacon has a `groupIdentifier`, a `partIdentifier` other than -1, or `isAppleAudioAccessory` = 1.

### 5.2 Direct UUID lookups

- One UUID found on disk but absent from `allBeacons` is a `virtualMeDevice` of an old iPhone,
  unrelated to the AirPods.
- For the AirPods group UUID and the UUIDs from `BeaconNamingRecord`, `beaconForUUID:`,
  `beaconGroupForIdentifier:`, `beaconGroupsForUUIDs:` and `unknownBeaconsForUUIDs:` **never invoked
  their completion** (not even with nil) after more than 20 seconds.

### 5.3 Find My app UI

- The AirPods still appear in the Devices list (iCloud source) with "No location found".
- The card shows **"AirPods Setup Incomplete – Some features aren't available"**. There is no
  Play Sound and no Find Nearby, only "Remove This Device".

### 5.4 After re-pairing the AirPods

- The app additionally shows **"AirPods Mismatch – Some parts are not findable"**.
- `OwnedBeaconGroups`: the old group is deleted and a new one is created.
- `OwnedBeacons`: **still no beacon** for the case or either bud. `allBeacons` is unchanged.

## 6. Conclusion

1. The fault is neither the U2 chip nor an iOS restriction. Find My pairing stops at the
   **beacon group** step and produces no beacon (key) for any part, including the case and the
   original bud.
2. Without the case beacon there is no network location and no Find Nearby.
3. The reason is the mismatched set (the replacement bud): Find My only issues keys for a whole
   set when its parts match and Apple confirms it. This is an anti-part-swapping mechanism.
4. A hook on the iPhone **cannot fix this**: the keys live in the accessory firmware and must be
   registered with Apple's servers. Hiding the warnings does not make location or UWB work.
5. The real fix is to have the replacement bud properly paired through Apple / an authorised
   service provider, or to use a matching set. If the bud is still tied to another Apple ID,
   only the previous owner or Apple can release it.

## 7. Alternatives (not implemented)

Build a local "find my AirPods" without Find My:

| Feature | Mechanism | Feasible |
|---|---|---|
| Last location when AirPods disconnect | Bluetooth disconnect event + CoreLocation, with a notification | high |
| Hot/cold ranging by RSSI for case/buds | the case's advertisements, which the companion AirPods battery tweak already decodes (Magic Pairing key) | high |
| Play a sound on the buds while connected | AACP command via `bluetoothd` | medium, needs RE |
| Play a sound on the case / UWB | needs the case's Find My key | almost none |

## 8. Open items

- Read the decrypted content of the current group (`isPairingComplete`, `multipartStatus`,
  `beaconMap`) with a tweak inside `searchpartyd`. Diagnostic only; it would not change the conclusion.
- Why the lookup-by-UUID APIs never call back (the UUID may not be in `searchpartyd`'s store, or
  the XPC flow differs). Not reverse engineered.

## 9. The iCloud (FMIP) path: the server still lets the AirPods play a sound

- The app loads the device list with `POST <host>.icloud.com/fmipservice/device/<dsid>/initClient`
  and `.../refreshClient`. It decodes with Swift's `JSONDecoder`, so hooking `NSJSONSerialization`
  sees nothing (0.0.3). The completion handler of
  `NSURLSession dataTaskWithRequest:completionHandler:` has to be wrapped instead (0.0.4).
- The AirPods entry in the JSON: `deviceStatus=200`, `features` true for `SND`, `LOC`, `BTR`,
  `MCS`, `MSG`, `PSS`, `audioChannels` left/right `available=1`, and `baUUID` equal to the new
  group. `LST` and `NWF` are absent (the iPad has them).
- Conclusion: the server allows a "classic" Play Sound (the command goes through iCloud to the
  connected iPhone, which sends it to the buds). No beacon key is needed. The hidden buttons are
  purely a **Find My app UI** decision.

## 10. Reverse engineering the Find My app 17.1.1 (`FindMy.app/FindMy`, arm64e)

- Detail card: `FindMy.FMDeviceDetailContentViewController` (Swift, with ObjC ivars such as
  `playSoundButton`, `directionsButton`, `firstButtonsStackView`, `pairingIncompleteAttention`,
  `mismatchAttention`, ...).
- `-handlePlaySound` (`sub_10019daf4`) does not check the pairing state. It sends
  `FMIPPlaySoundMethod.classic`. If `capabilities & 0x800` it shows a Bluetooth warning first.
- View model `FindMy.FMDeviceDetailViewModel` (struct). Metadata accessor at `0x100477978`.
  The field offset vector (uint32) starts at metadata+0x10, in declaration order:
  `14 title`, `18 capabilities: FMDeviceCapabilities`, `19 state: FMDeviceState`, `33 isAccessory`.
  Verified against field reads in the pseudo-code (`requiresAdditionalConnectionTime` = 9,
  `tertiaryLabel` = 13).
- Setter `FMDeviceDetailDataSource.deviceViewModel` at `0x1004c7174`: swiftcc, x0 = pointer to the
  new value, x20 = self. It copies into storage, calls the UI update (`0x10018df84`) and the
  delegate, which builds the buttons (`0x100190f08`).
- Decoded bits:

| Field | Bit | Meaning |
|---|---|---|
| state | `0x40000` | "AirPods Setup Incomplete" card (`pairingIncompleteAttention`) |
| state | `0x80000` | "AirPods Mismatch" card (`mismatchAttention`) |
| state | `0x100` | blocks Mark As Lost |
| capabilities | `0x20` | multi channel audio group: Play Sound, mute left/right bud |
| capabilities | `0x800` | `handlePlaySound` shows a Bluetooth warning |
| capabilities | `0x4000` / `0x8000` / `0x10000` | Notifications section (`notificationsView`) |
| capabilities | `0x4` / `0x8` | Mark As Lost (`markAsLostView`) |
| capabilities | `0x20000` | show contact details |
| capabilities | `0x2` | iPhone-type device (lock/erase) |
| capabilities | `0x40`, `0x400`, `0x1000` | unknown, no visible UI change when set |

- Observed values: the mismatched AirPods read `caps=0x201 state=0x40001`; a family member's
  AirPods (shared, not owned) read `caps=0x1e61 state=0x1`.

## 11. Tweak 0.1.3

- Hooks `deviceViewModel.setter` with `MSHookFunction` and a naked trampoline that keeps x20
  (swiftself) intact when calling the original. The first 32 bytes of the setter and of the
  metadata accessor are checked before hooking.
- Only cards with `state & (0x40000 | 0x80000)` are changed:
  - `caps |= 0x20 | 0x4000 | 0x8000` and `caps &= ~(0x4 | 0x8)` (Mark As Lost stays hidden because
    the server does not report `LST`).
  - `state &= ~(0x40000 | 0x80000)` (hides both warning cards).
- The debug build reads `tmp/FMI-override.plist` (`addCaps` / `removeCaps`) to try bits without rebuilding.
- Result: the card shows Play Sound (**the buds really beep**), Directions (greyed out, no
  coordinates), and Notifications (Notify When Found). The Incomplete/Mismatch warnings are gone.
- Not possible: **Find (Nearby)** over UWB and Notify When Left Behind. Both need the case's
  beacon/Find My key in `searchpartyd` (`rangingAllowed`, `itemConnectionManager`), which this set lacks.
- Unverified: whether Notify When Found actually delivers notifications (the server does not report `NWF`).

### Source layout

| File | Role | Built in |
|---|---|---|
| `Tweak.x` | `%ctor`, decides which modules to start | all builds |
| `ViewModelFix.m` / `.h` | the card fix (setter hook, trampoline, signature checks) | all builds |
| `Log.m` / `.h` | file logger (compiled out of release) | debug |
| `DebugNetwork.x` / `.h` | logs the FMIP device list from `NSURLSession` responses | debug |
| `DebugBeacon.m` / `.h` | one-shot read-only beacon / group dump | debug |

Debug builds are produced with `FMI_DEBUG=1`; release builds contain only the card fix and write no log.
