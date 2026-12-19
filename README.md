# Weboscope

Flutter-приложение для Android для управления **rooted LG webOS TV** по локальной сети: пульт, файлы, root-shell, деблоат, установка IPK. Без облака LG.

An Android Flutter app to control **rooted LG webOS TVs** over LAN: remote, files, root shell, debloat, IPK install. No LG cloud.

![build](https://github.com/D1spell-tech/weboscope/actions/workflows/build.yml/badge.svg)

## Возможности / Features
- **Пульт / Remote**: D-pad, тачпад/указатель, Back/Home/Menu/Exit, громкость/mute, каналы, цветные кнопки, ввод текста.
- **Приложения / Apps**: список, запуск/остановка, удаление пользовательских, установка IPK.
- **Файлы / Files**: SFTP-браузер, скачать/залить/удалить, открыть медиа на ТВ.
- **Shell**: команды от root с историей и подтверждением опасных.
- **Деблоат / Debloat**: обратимое скрытие системных приложений (block-list лаунчера), protected-список, журнал + Restore, отключение промо/ACR.
- **SSH по ключу / Key auth**: генерация RSA на телефоне и установка pubkey на ТВ.
- **SSDP-обнаружение / SSDP discovery**, Wake-on-LAN, RU/EN.

## Транспорты / Transports
- **SSAP** (JSON over WebSocket): `wss://TV:3001` → fallback `ws://TV:3000`; pairing client-key; pointer-сокет для курсора/кнопок.
- **SSH/SFTP** (dartssh2, legacy-алгоритмы для webOS 1.x): shell, файлы, `luna-send`.
- Capability-probe при подключении: деградация функций на webOS 1.x vs 4.x.

## Поддерживаемые ТВ / Supported TVs
- webOS 4.x (напр. 43UK6450PLC) — root через `faultmanager-autoroot`.
- webOS 1.x–3.4.2 (напр. 32LB650V) — root через `mvpd-autoroot`.
- Требуется SSH (Homebrew Channel), пароль по умолчанию `alpine` (смените или используйте ключ).

## Сборка / Build

    flutter pub get
    flutter build apk --release
    # APK: build/app/outputs/flutter-apk/app-release.apk

CI (GitHub Actions) собирает APK на каждый push/PR и прикладывает артефакт.

## Релизы / Releases
На странице [Releases](https://github.com/D1spell-tech/weboscope/releases) собраны готовые APK. Создавайте новые:

    git tag v1.0.0
    git push origin v1.0.0

Actions автоматически создаст Release с прикрепленным APK.

## Безопасность / Safety
Только доверенная LAN. Root может лишить гарантии. Отключите автообновление прошивки. Telnet Homebrew Channel — неаутентифицированный root-shell: используйте SSH. Деблоат ничего не удаляет из системных каталогов.

Trusted LAN only. Root may void warranty. Disable firmware auto-update. Prefer SSH keys over telnet. Debloat never deletes system dirs.

## Credits / Acknowledgements
Вдохновлено [Tellyscope](https://github.com/man15h/tellyscope) — Android TV control app (ADB-based).

## Star History
[![Star History Chart](https://api.star-history.com/svg?repos=D1spell-tech/weboscope&type=Date)](https://star-history.com/#D1spell-tech/weboscope&Date)

## License
MIT