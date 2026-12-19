# Weboscope

**[Русский](README.md)**

An Android Flutter app to control **rooted LG webOS TVs** over LAN: remote, files, root shell, debloat, IPK install. No LG cloud.

## Features

- **Remote**: D-pad, touchpad/pointer, Back/Home/Menu/Exit, volume, channels, text input
- **Apps**: list, launch/stop, uninstall user apps, install IPK
- **Files**: SFTP browser, upload/download/delete, open media on TV
- **Shell**: root commands with history and dangerous-command confirmation
- **Debloat**: reversible hiding of system apps (launcher block-list)
- **SSH key auth**: RSA generation on phone and install on TV
- **Discovery**: SSDP, Wake-on-LAN, RU/EN localization

## Transports

- **SSAP** (JSON over WebSocket): wss://TV:3001 → fallback ws://TV:3000
- **SSH/SFTP** (dartssh2, legacy algorithms for webOS 1.x)
- **Luna-send** over SSH for system operations

## Supported TVs

- webOS 4.x (e.g. 43UK6450PLC) — root via faultmanager-autoroot
- webOS 1.x–3.4.2 (e.g. 32LB650V) — root via mvpd-autoroot
- Requires SSH (Homebrew Channel), default password lpine

## Build

    flutter pub get
    flutter build apk --release
    # APK: build/app/outputs/flutter-apk/app-release.apk

CI builds the APK on every push/PR and attaches it as an artifact.

## Releases

The [Releases](https://github.com/D1spell-tech/weboscope/releases) page has pre-built APKs. Create new ones:

    git tag v1.0.0
    git push origin v1.0.0

Actions automatically creates a Release with the attached APK.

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
