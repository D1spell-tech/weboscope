# Weboscope

**[Русский](README.ru.md)**

An Android Flutter app to control **rooted LG webOS TVs** over LAN: remote, files, root shell, debloat, IPK install. No LG cloud.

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

## Debloat

The built-in Debloat catalogue is maintained in `lib/core/debloat_catalog.dart`; it is a manually curated list in the source code, not a live feed from a third-party service. It is intentionally not presented as a complete list of all webOS packages. Users can add package IDs manually or import/export their own versioned JSON list from the Debloat screen. The user list is stored locally on the phone and applies across configured TVs.

Debloat matches IDs against the TV's full `listApps` response. An app appears only when installed on the selected TV, and uninstall is enabled only when the TV reports `removable=true` and does not mark the package as a system app. Built-in LG apps and packages with unknown removability stay locked. Uninstalling an app is not reversible from Weboscope.

## Tweaks

The Tweaks screen currently includes reversible promotion, sports-alert, Live Plus (ACR) and content-recommendation settings, plus an opt-in Homebrew Channel `blockUpdates` setting. It writes only settings the TV reports as enabled and verifies each change. Weboscope records the previous value for each supported setting and provides a per-TV rollback action. Update blocking also blocks security and bug-fix firmware updates and takes effect after reboot; it is disabled by default. Rollback restores only recorded Weboscope changes and does not perform a full factory reset or reinstall removed apps.

## Security

Safe mode is enabled by default: the shell accepts a limited read-only command allowlist, shell operators and redirections are rejected, and the file browser is restricted to internal storage and USB. Symbolic links are not followed, and recursive directory deletion is disabled.

Unrestricted root access is available in the collapsed **Advanced settings** section at the bottom of Settings and is disabled by default. Enabling it requires an explicit warning confirmation. These safeguards apply to actions performed inside Weboscope; they do not turn the TV's root SSH account into an unprivileged account, so an external SSH client still has the same root permissions.

## Transports

- **SSAP** (JSON over WebSocket): wss://TV:3001; optional ws://TV:3000 fallback for legacy TVs (explicitly enabled in Settings; unencrypted)
- **SSH/SFTP** (dartssh2, legacy algorithms for webOS 1.x)
- **Luna-send** over SSH for system operations

## Supported TVs

- webOS 4.x (e.g. 43UK6450PLC) — root via faultmanager-autoroot
- webOS 1.x–3.4.2 (e.g. 32LB650V) — root via mvpd-autoroot
- Requires SSH (Homebrew Channel), default password alpine

## Build

    flutter pub get
    flutter build apk --release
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

[MIT](LICENSE)

## Disclaimer

Using root access may void warranty. Developers are not responsible for potential hardware damage. For trusted networks only.
