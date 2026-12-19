# Weboscope

**[Русский](README.ru.md)**

An Android Flutter app to control **rooted LG webOS TVs** over LAN: remote, files, root shell, debloat, IPK install. No LG cloud.

## Features

- **Remote**: D-pad, touchpad/pointer, Back/Home/Menu/Exit, volume, channels, text input
- **Apps**: list, launch/stop, uninstall user apps, install IPK
- **Files**: SFTP browser, upload/download/delete, open media on TV
- **Shell**: commands from root with history and dangerous-command confirmation
- **Debloat**: reversible hiding of system apps (launcher block-list)
- **SSH key auth**: generate keys on phone or import an existing PEM/OpenSSH private key, including encrypted keys with a passphrase
- **Discovery**: SSDP, Wake-on-LAN, RU/EN localization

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

There is one release channel. Every successful update to the `main` branch runs analysis, tests, and a release APK build, then automatically publishes or updates the single rolling [Latest release](https://github.com/D1spell-tech/weboscope/releases/latest) with the APK and its SHA-256 checksum.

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
