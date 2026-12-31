# ClearQuickActions

Makes the background of the Lock Screen Quick Actions (flashlight and camera) translucent. iOS 15+.

The buttons also stay translucent while the flashlight is on?

## Build

<details>
<summary>Build instructions</summary>

Build with Theos (roothide fork).

```sh
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
```

</details>

## License

**ClearQuickActions** is licensed under the MIT license. See [LICENSE](LICENSE)
