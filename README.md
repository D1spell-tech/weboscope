# Weboscope

**[Русский](README.ru.md)**

[![Latest release](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fapi.github.com%2Frepos%2FD1spell-tech%2Fweboscope%2Freleases%2Flatest&query=%24.tag_name&label=release&logo=github)](https://github.com/D1spell-tech/weboscope/releases/latest) [![CI](https://img.shields.io/github/actions/workflow/status/D1spell-tech/weboscope/build.yml?branch=main&label=CI)](https://github.com/D1spell-tech/weboscope/actions/workflows/build.yml) [![Downloads](https://img.shields.io/github/downloads/D1spell-tech/weboscope/app-release.apk?label=downloads)](https://github.com/D1spell-tech/weboscope/releases) [![License](https://img.shields.io/github/license/D1spell-tech/weboscope)](LICENSE) [![Minimum Android](https://img.shields.io/badge/Android-7.0%2B%20(API%2024)-3DDC84?logo=android&logoColor=white)](https://developer.android.com/about/versions/nougat) [![Target Android](https://img.shields.io/badge/Target%20Android-16%20(API%2036)-3DDC84?logo=android&logoColor=white)](https://developer.android.com/about/versions/16) [![Target SDK](https://img.shields.io/badge/targetSdk-36-3DDC84?logo=android&logoColor=white)](https://developer.android.com/guide/topics/manifest/uses-sdk-element) [![Compile SDK](https://img.shields.io/badge/compileSdk-36-3DDC84?logo=android&logoColor=white)](https://developer.android.com/studio/releases/platforms) [![ABI](https://img.shields.io/badge/ABI-Universal%20APK-blue)](#android-compatibility) [![Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)

An Android Flutter app to control **rooted LG webOS TVs** over LAN: remote, files, root shell, debloat, IPK install. No LG cloud.

## Android compatibility

- Minimum OS: Android 7.0 (API 24).
- Target Android: Android 16 (API 36), with `targetSdk = 36`.
- Compile SDK: API 36.
- Releases provide one universal APK containing `arm64-v8a`, `armeabi-v7a`, and `x86_64`; there are no separate per-ABI downloads.

## Features

- **Overview**: CPU, RAM, network throughput and internal storage monitoring over SSH
- **Remote**: full-screen remote overlay with D-pad, touchpad/pointer, Back/Home/Menu/Exit, volume, channels and text input; close with Back or a horizontal edge swipe
- **Apps**: list, launch/stop, uninstall user apps, install IPK
- **Files**: SFTP browser, upload/download/delete, open media on TV
- **Shell**: default read-only command allowlist; unrestricted root shell is hidden in advanced settings
- **Tweaks**: reversible settings changes with a per-TV journal and a restore action
- **Debloat**: built-in and user-defined catalogues of optional third-party apps; removes only packages the TV marks removable; system apps are protected
- **SSH key auth**: generate keys on phone or import an existing PEM/OpenSSH private key, including encrypted keys with a passphrase
- **Discovery**: SSDP, Wake-on-LAN, RU/EN localization



## Screenshots

<table>
  <tr>
    <th align="center">Overview</th>
    <th align="center">Remote</th>
    <th align="center">Debloat</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/en/overview.png" alt="Weboscope overview screen" width="220"></td>
    <td align="center"><img src="docs/screenshots/en/remote.png" alt="Weboscope remote control" width="220"></td>
    <td align="center"><img src="docs/screenshots/en/debloat.png" alt="Weboscope debloat screen" width="220"></td>
  </tr>
</table>

## Debloat

The built-in Debloat catalogue is maintained in `lib/core/debloat_catalog.dart`; it is a manually curated list in the source code, not a live feed from a third-party service. It is intentionally not presented as a complete list of all webOS packages. Users can add package IDs manually or import/export their own versioned JSON list from the Debloat screen. The user list is stored locally on the phone and applies across configured TVs.

Debloat matches IDs against the TV's full `listApps` response. An app appears only when installed on the selected TV, and uninstall is enabled only when the TV reports `removable=true` and does not mark the package as a system app. Built-in LG apps and packages with unknown removability stay locked. Uninstalling an app is not reversible from Weboscope.

## Tweaks

Tweaks are grouped by risk:

- **Safe** — reversible promotion, sports-alert, Live Plus (ACR) and content-recommendation settings. Weboscope changes only values reported as enabled, verifies the result and stores the original values in a per-TV journal.
- **Situational** — Homebrew Channel `blockUpdates`. It also blocks firmware security and bug-fix updates, so use it only for a specific reason. It is off by default and can be reverted from Weboscope.
- **Potentially unsafe** — third-party launcher installation and its Home-button / boot-start integration. This section is hidden until the user separately enables **Allow potentially unsafe tweaks** in Settings → Advanced settings. This permission is independent from unrestricted root shell access.

The catalogue includes [Launch Home](https://github.com/gprot42/webos-launch-home) (webOS 4.x is reported working), [Luma](https://github.com/ecklf/lg-luma) (webOS 4+), and [Home Chooser](https://github.com/webosbrew/home-chooser), a Home-button selector supporting webOS 4–12. For Luma on webOS 4, install Home Chooser and select Luma there; Home Chooser restores LG Home if it or the selected launcher is removed. Weboscope downloads the latest stable IPK from each project's GitHub Releases, verifies its SHA-256 digest against GitHub's release metadata and validates the package ID before installing it over SSH/Homebrew Channel. Installing a launcher alone does not replace LG Home; Home selection and autostart are configured separately.

Weboscope's rollback journal does not undo launcher-owned boot hooks or Home-button interception. Disable those options inside the launcher before uninstalling it, and do not enable takeover in two launchers simultaneously. A full rollback restores only values recorded by Weboscope; it is not a factory reset and does not reinstall removed apps.


## Security

Safe mode is enabled by default: the shell accepts a limited read-only command allowlist, shell operators and redirections are rejected, and the file browser is restricted to internal storage and USB. Symbolic links are not followed, and recursive directory deletion is disabled.

Unrestricted root access is available in the collapsed **Advanced settings** section at the bottom of Settings and is disabled by default. Enabling it requires an explicit warning confirmation. These safeguards apply to actions performed inside Weboscope; they do not turn the TV's root SSH account into an unprivileged account, so an external SSH client still has the same root permissions.

## Transports

- **SSAP** (JSON over WebSocket): wss://TV:3001; optional ws://TV:3000 fallback for legacy TVs (explicitly enabled in Settings; unencrypted)
- **SSH/SFTP** (dartssh2, legacy algorithms for webOS 1.x)
- **Luna-send** over SSH for system operations

## Tested TV configurations

The models and webOS versions below are the configurations on which the rooting/setup workflow has been tested. **This is not a compatibility whitelist or a limit on the TVs Weboscope may work with.**

- webOS 4.x (e.g. 43UK6450PLC) — tested with root obtained via faultmanager-autoroot
- webOS 1.x–3.4.2 (e.g. 32LB650V) — tested with root obtained via mvpd-autoroot

Weboscope may also work with other rooted LG webOS TVs. A model is not required to appear in this list: what matters is whether the TV provides the required root-level SSH access and the SSAP/Luna services and protocol features used by the app. Actual feature availability and compatibility can vary by webOS version and firmware; unlisted models have not necessarily been tested.

SSH access is required (for example, through Homebrew Channel). The default password is **alpine** only when it has not been changed.

## Build

    flutter pub get
    flutter build apk --release --target-platform android-arm,android-arm64,android-x64
    # APK: build/app/outputs/flutter-apk/app-release.apk

Every push to any branch runs analysis, tests, and an APK build. Pull requests also run CI,
but do not publish a release.

## Releases

There is one stable release channel. Every successful `main` build gets its own unique tag (for example `v1.1.3+70`) and a separate entry in the [release history](https://github.com/D1spell-tech/weboscope/releases). GitHub marks the newest build as the latest release. The permanent link to the current APK is [Download the latest APK](https://github.com/D1spell-tech/weboscope/releases/latest/download/app-release.apk). Previous releases remain available, and their publication dates are no longer obscured by reusing one rolling Release.

Weboscope checks for updates automatically at startup (at most once per 24 hours), and users can also check manually in Settings. When an update is available, the app downloads the APK and verifies its SHA-256 digest against GitHub release metadata before opening the Android system installer. Android still requires the user to confirm installation; the first update may also require allowing installs from Weboscope in Android settings.

The APK is signed with the project's persistent Android release keystore, so new builds can update an existing installation. The Android version code is increased automatically for each main build. Other branches and pull requests run CI but do not publish releases.

The main-branch workflow requires these Repository Secrets under Settings → Secrets and variables → Actions:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD`. Never commit the keystore or its passwords; keep a safe long-term backup.

## Support development

See [FUNDING.md](FUNDING.md) for cryptocurrency contribution addresses and transfer information.

## Support

See [SUPPORT.md](SUPPORT.md) for questions, bug reports, and security-reporting guidance.

## Credits

Inspired by [Tellyscope](https://github.com/man15h/tellyscope) — an Android TV control tool using ADB. Weboscope adapts the concept for LG webOS using SSAP and SSH.

Special thanks:
- [webosbrew](https://github.com/webosbrew) — rooting tools and community
- [aiopylgtv](https://github.com/bendavid/aiopylgtv) — protocol reverse engineering
- [dartssh2](https://github.com/TerminalStudio/dartssh2) — SSH/SFTP library

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=D1spell-tech/weboscope&type=Date)](https://star-history.com/#D1spell-tech/weboscope&Date)

## License

GNU General Public License v3.0 only ([LICENSE](LICENSE)). Copyright (C) 2026 D1spell-tech.

## Disclaimer

Using root access may void warranty. Developers are not responsible for potential hardware damage. For trusted networks only.
