# Weboscope

**[Русский](README.md)**

Android Flutter app to control **rooted LG webOS TVs** over LAN: remote, files, root shell, debloat, IPK install. No LG cloud.

![build](https://github.com/D1spell-tech/weboscope/actions/workflows/build.yml/badge.svg)

## Features

- **Remote**: D-pad, touchpad pointer, Back/Home/Menu/Exit, volume/mute, channels, color keys, text input.
- **Apps**: list, launch/stop, uninstall user apps, install IPK.
- **Files**: SFTP browser, download/upload/delete, open media on TV.
- **Shell**: root commands with history and dangerous-command confirmation.
- **Debloat**: reversible hiding via launcher block-list, protected list, journal + Restore, promo/ACR off.
- **SSH key auth**: on-phone RSA generation + pubkey install on TV.
- **SSDP discovery**, Wake-on-LAN, RU/EN.

## Transports

- **SSAP** (JSON over WebSocket): `wss://TV:3001` → fallback `ws://TV:3000`; pairing client-key; pointer socket for cursor/buttons.
- **SSH/SFTP** (dartssh2, legacy algorithms for webOS 1.x): shell, files, `luna-send`.
- Capability probe on connect: graceful degradation on webOS 1.x vs 4.x.

## Supported TVs

- webOS 4.x (e.g. 43UK6450PLC) — root via `faultmanager-autoroot`.
- webOS 1.x–3.4.2 (e.g. 32LB650V) — root via `mvpd-autoroot`.
- Requires SSH (Homebrew Channel), default password `alpine` (change it or use key auth).

## Build

    flutter pub get
    flutter build apk --release
    # APK: build/app/outputs/flutter-apk/app-release.apk

CI (GitHub Actions) builds the APK on every push/PR and attaches it as an artifact.

## Security

Trusted LAN only. Root may void warranty. Disable firmware auto-update. Homebrew Channel telnet is an unauthenticated root shell: prefer SSH. Debloat never deletes system directories.

## License

MIT