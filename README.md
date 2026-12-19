# Weboscope

**[English](README.en.md)**

Flutter-приложение для Android для управления **rooted LG webOS TV** по локальной сети: пульт, файлы, root-shell, деблоат, установка IPK. Без облака LG.

![build](https://github.com/D1spell-tech/weboscope/actions/workflows/build.yml/badge.svg)

## Возможности

- **Пульт**: D-pad, тачпад/указатель, Back/Home/Menu/Exit, громкость/mute, каналы, цветные кнопки, ввод текста.
- **Приложения**: список, запуск/остановка, удаление пользовательских, установка IPK.
- **Файлы**: SFTP-браузер, скачать/залить/удалить, открыть медиа на ТВ.
- **Shell**: команды от root с историей и подтверждением опасных.
- **Деблоат**: обратимое скрытие системных приложений (block-list лаунчера), protected-список, журнал + Restore, отключение промо/ACR.
- **SSH по ключу**: генерация RSA на телефоне и установка pubkey на ТВ.
- **SSDP-обнаружение**, Wake-on-LAN, RU/EN.

## Транспорты

- **SSAP** (JSON over WebSocket): `wss://TV:3001` → fallback `ws://TV:3000`; pairing client-key; pointer-сокет для курсора/кнопок.
- **SSH/SFTP** (dartssh2, legacy-алгоритмы для webOS 1.x): shell, файлы, `luna-send`.
- Capability-probe при подключении: деградация функций на webOS 1.x vs 4.x.

## Поддерживаемые ТВ

- webOS 4.x (напр. 43UK6450PLC) — root через `faultmanager-autoroot`.
- webOS 1.x–3.4.2 (напр. 32LB650V) — root через `mvpd-autoroot`.
- Требуется SSH (Homebrew Channel), пароль по умолчанию `alpine` (смените или используйте ключ).

## Сборка

    flutter pub get
    flutter build apk --release
    # APK: build/app/outputs/flutter-apk/app-release.apk

CI (GitHub Actions) собирает APK на каждый push/PR и прикладывает артефакт.

## Безопасность

Только доверенная LAN. Root может лишить гарантии. Отключите автообновление прошивки. Telnet Homebrew Channel — неаутентифицированный root-shell: используйте SSH. Деблоат ничего не удаляет из системных каталогов.

## Лицензия

MIT