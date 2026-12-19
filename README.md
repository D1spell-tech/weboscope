# Weboscope

**[Русский](README.ru.md)**

An Android Flutter app to control **rooted LG webOS TVs** over LAN: remote, files, root shell, debloat, IPK install. No LG cloud.

## Features

- **Remote**: D-pad, touchpad/pointer, Back/Home/Menu/Exit, volume, channels, text input
- **Apps**: list, launch/stop, uninstall user apps, install IPK
- **Files**: SFTP browser, upload/download/delete, open media on TV
- **Shell**: commands from root with history and dangerous-command confirmation
- **Debloat**: reversible hiding of system apps (launcher block-list)
- **SSH key auth**: RSA generation and installation, or import of an existing private key file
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

## Nightly and Stable

### Nightly

After CI succeeds, every branch push creates or updates a rolling prerelease dedicated to that
branch. For example, `main` and `dev` each have their own Nightly release.
A Nightly is updated only after analysis, tests, APK build, and asset verification succeed.

Nightly APKs use the temporary GitHub Actions debug signing key. Their signatures may differ
between runs, so Android may require uninstalling the previous build before installing a newer
one. Uninstalling can erase the app's local data. Nightly is for testing and is not an update
path for Stable, or vice versa.

### Stable

Stable releases are not created automatically on every push. To release a reviewed version,
manually push a tag matching the app version in `pubspec.yaml` before the `+` suffix.
For example, `version: 1.1.1+3` requires the tag `v1.1.1`.

Stable tags must point to a commit already merged into `main`; CI checks this as an additional release gate.
Stable APKs use the persistent release keystore. Before creating a tag, verify that all four
Repository Secrets exist under Settings → Secrets and variables → Actions:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
and `ANDROID_KEY_PASSWORD`. `ANDROID_KEYSTORE_BASE64` is the Base64-encoded keystore file.
Never commit the keystore or its passwords; keep a safe long-term backup of the keystore
and passwords.

After a successful build, GitHub Actions creates a **Stable draft Release** with the APK and
a SHA-256 checksum file. Review the changes and assets, then publish the draft manually on the
[Releases](https://github.com/D1spell-tech/weboscope/releases) page.

## Support development

If you find Weboscope useful, you can support development with a direct cryptocurrency contribution:

- **Bitcoin (BTC):** `bc1q9snxw3sxntxcvzyetstmd57tyjcnllf20zunv5`
- **Ethereum (ETH):** `0x9F325f199409d2f36Af00919E6388eCf930de558`
- **TON:** `UQA6cjJLkmeCVCFvm57Qg2w6LQI3IxlZ37okZhmNryMZzgAp`

Double-check the network and address before sending. Blockchain transfers are irreversible; the sender pays the network fee.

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
