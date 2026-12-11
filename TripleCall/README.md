# TripleCall

Triple-press power button -> FaceTime Audio call to +84941923505 (hard-coded in `Tweak.x`).
iOS 16.3.1, rootless, SpringBoard only.

## Build
```
export THEOS=~/theos
make package FINALPACKAGE=1
# install: make package install THEOS_DEVICE_IP=<ip>   (or copy .deb and install with Sileo/dpkg)
```

## No headers required
Tweak.x declares the few private classes it uses inline and looks up TelephonyUtilities
at runtime. Nothing to import from a header dump.

## Verify the hook point on-device (the only risky part)
After install + respring, check the log (Console.app on Mac, or `oslog`/`log stream` on device):
```
log stream --predicate 'eventMessage CONTAINS "[TripleCall]"'
```
`%ctor` prints every selector containing "riple" on `SBLockHardwareButtonActions` and
`SBLockHardwareButton`. If `performTriplePressActions` is missing, pick the right name from that
list (or `ipsw class-dump` SpringBoard) and change the `%hook`.

## Notes
- Triple-click replaces the Accessibility Shortcut (original is not called).
- 2s debounce against double-fire.
- If dialing via TUCallCenter fails, it falls back to opening `facetime-audio://` (may prompt).
