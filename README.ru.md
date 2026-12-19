# Weboscope

**[English](README.md)**

Flutter-приложение для управления **rooted LG webOS TV** по локальной сети: пульт, файлы, root-shell, деблоат, установка IPK. Без облака LG.

## Возможности

- **Пульт**: D-pad, тачпад/указатель, Back/Home/Menu/Exit, громкость, каналы, ввод текста
- **Приложения**: список, запуск/остановка, удаление пользовательских, установка IPK
- **Файлы**: SFTP-браузер, загрузка/скачивание/удаление, открытие медиа на ТВ
- **Shell**: команды от root с историей и подтверждением опасных
- **Деблоат**: обратимое скрытие системных приложений (блок-лист лаунчера)
- **SSH по ключу**: генерация ключа на телефоне или импорт готового приватного PEM/OpenSSH-ключа, в том числе зашифрованного
- **Обнаружение**: SSDP, Wake-on-LAN, локализация на русском и английском

## Транспорты

- **SSAP** (JSON over WebSocket): wss://TV:3001; дополнительный ws://TV:3000 для старых телевизоров (включается вручную в настройках; без шифрования)
- **SSH/SFTP** (dartssh2, legacy-алгоритмы для webOS 1.x)
- **Luna-send** через SSH для системных операций

## Поддерживаемые ТВ

- webOS 4.x (например, 43UK6450PLC) — root через faultmanager-autoroot
- webOS 1.x–3.4.2 (например, 32LB650V) — root через mvpd-autoroot
- Требуется SSH (Homebrew Channel), пароль по умолчанию alpine

## Сборка

    flutter pub get
    flutter build apk --release
    # APK: build/app/outputs/flutter-apk/app-release.apk

Каждый push запускает анализ, тесты и сборку APK. Pull request также проходит CI, но не публикует релиз.

## Релизы

Используется один канал релизов. После каждого успешного обновления ветки `main` GitHub Actions выполняет анализ, тесты и сборку APK, а затем автоматически публикует или обновляет единый [последний релиз](https://github.com/D1spell-tech/weboscope/releases/latest) с APK и SHA-256 checksum.

APK подписывается постоянным release-keystore проекта, поэтому новые сборки могут обновлять уже установленное приложение. Android version code автоматически увеличивается при каждой сборке `main`. Другие ветки и pull request проходят CI, но не публикуют релизы.

Для сборок основной ветки нужны Repository Secrets в Settings → Secrets and variables → Actions:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` и `ANDROID_KEY_PASSWORD`. Не добавляйте keystore и пароли в репозиторий; храните резервную копию в надёжном месте.

## Поддержать разработку

Адреса для криптовалютных переводов и информация о них находятся в [FUNDING.md](FUNDING.md).

## Поддержка

Инструкции для вопросов, сообщений об ошибках и отчётов об уязвимостях — в
[SUPPORT.md](SUPPORT.md).

## Благодарности

Вдохновлено проектом [Tellyscope](https://github.com/man15h/tellyscope) — инструментом для управления Android TV через ADB. Weboscope адаптирует концепцию для LG webOS с использованием SSAP и SSH.

Особая благодарность:
- [webosbrew](https://github.com/webosbrew) — инструменты root и сообщество
- [aiopylgtv](https://github.com/bendavid/aiopylgtv) — реверс-инжиниринг протокола
- [dartssh2](https://github.com/TerminalStudio/dartssh2) — SSH/SFTP-библиотека

## История звёзд

[![Star History Chart](https://api.star-history.com/svg?repos=D1spell-tech/weboscope&type=Date)](https://star-history.com/#D1spell-tech/weboscope&Date)

## Лицензия

[MIT](LICENSE)

## Отказ от ответственности

Использование root-доступа может аннулировать гарантию. Разработчики не несут ответственности за возможные повреждения оборудования. Используйте приложение только в доверенных сетях.
