# Weboscope

**[English](README.en.md)**

Flutter-приложение для управления **rooted LG webOS TV** по локальной сети: пульт, файлы, root-shell, деблоат, установка IPK. Без облака LG.

## Возможности

- **Пульт**: D-pad, тачпад/указатель, Back/Home/Menu/Exit, громкость, каналы, ввод текста
- **Приложения**: список, запуск/остановка, удаление пользовательских, установка IPK
- **Файлы**: SFTP браузер, загрузка/скачивание/удаление, открытие медиа на ТВ
- **Shell**: команды от root с историей и подтверждением опасных
- **Деблоат**: обратимое скрытие системных приложений (блок-лист лаунчера)
- **SSH по ключу**: генерация RSA на телефоне и установка на ТВ
- **Обнаружение**: SSDP, Wake-on-LAN, RU/EN локализация

## Транспорты

- **SSAP** (JSON over WebSocket): wss://TV:3001 → fallback ws://TV:3000
- **SSH/SFTP** (dartssh2, legacy-алгоритмы для webOS 1.x)
- **Luna-send** через SSH для системных операций

## Поддерживаемые ТВ

- webOS 4.x (напр. 43UK6450PLC) — root через faultmanager-autoroot
- webOS 1.x–3.4.2 (напр. 32LB650V) — root через mvpd-autoroot
- Требуется SSH (Homebrew Channel), пароль по умолчанию lpine

## Сборка

    flutter pub get
    flutter build apk --release
    # APK: build/app/outputs/flutter-apk/app-release.apk

CI собирает APK на каждый push/PR и прикладывает артефакт.

## Релизы

На странице [Releases](https://github.com/D1spell-tech/weboscope/releases) готовые APK. Создавайте новые:

    git tag v1.0.0
    git push origin v1.0.0

Actions автоматически создаст Release с прикреплённым APK.

## Благодарности

Вдохновлено проектом [Tellyscope](https://github.com/man15h/tellyscope) — инструментом для управления Android TV через ADB. Weboscope адаптирует концепцию для LG webOS с использованием SSAP и SSH.

Особая благодарность:
- [webosbrew](https://github.com/webosbrew) — инструменты root и сообщество
- [aiopylgtv](https://github.com/bendavid/aiopylgtv) — реверс-инжиниринг протокола
- [dartssh2](https://github.com/TerminalStudio/dartssh2) — SSH/SFTP библиотека

## История звёзд

[![Star History Chart](https://api.star-history.com/svg?repos=D1spell-tech/weboscope&type=Date)](https://star-history.com/#D1spell-tech/weboscope&Date)

## Лицензия

[MIT](LICENSE)

## Отказ от ответственности

Использование root-доступа может аннулировать гарантию. Разработчики не несут ответственности за возможные повреждения оборудования. Только для доверенных сетей.
