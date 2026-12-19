# Weboscope

**[English](README.md)**

Flutter-приложение для управления **rooted LG webOS TV** по локальной сети: пульт, файлы, root-shell, деблоат, установка IPK. Без облака LG.

## Возможности

- **Пульт**: D-pad, тачпад/указатель, Back/Home/Menu/Exit, громкость, каналы, ввод текста
- **Приложения**: список, запуск/остановка, удаление пользовательских, установка IPK
- **Файлы**: SFTP браузер, загрузка/скачивание/удаление, открытие медиа на ТВ
- **Shell**: команды от root с историей и подтверждением опасных
- **Деблоат**: обратимое скрытие системных приложений (блок-лист лаунчера)
- **SSH по ключу**: генерация ключа на телефоне или импорт готового приватного PEM/OpenSSH-ключа
- **Обнаружение**: SSDP, Wake-on-LAN, RU/EN локализация

## Транспорты

- **SSAP** (JSON over WebSocket): wss://TV:3001; optional ws://TV:3000 fallback for legacy TVs (explicitly enabled in Settings; unencrypted)
- **SSH/SFTP** (dartssh2, legacy-алгоритмы для webOS 1.x)
- **Luna-send** через SSH для системных операций

## Поддерживаемые ТВ

- webOS 4.x (напр. 43UK6450PLC) — root через faultmanager-autoroot
- webOS 1.x–3.4.2 (напр. 32LB650V) — root через mvpd-autoroot
- Требуется SSH (Homebrew Channel), пароль по умолчанию alpine

## Сборка

    flutter pub get
    flutter build apk --release
    # APK: build/app/outputs/flutter-apk/app-release.apk

Каждый push в любую ветку запускает анализ, тесты и сборку APK. Pull request также проходит CI,
но не публикует релиз.

## Релизы

Теперь используется один канал релизов. После каждого успешного обновления ветки `main` GitHub Actions выполняет анализ, тесты и сборку APK, а затем автоматически публикует или обновляет единый [последний релиз](https://github.com/D1spell-tech/weboscope/releases/latest) с APK и SHA-256 checksum.

APK подписывается постоянным release-keystore проекта, поэтому новые сборки могут обновлять уже установленное приложение. Android version code автоматически увеличивается при каждой сборке `main`. Другие ветки и pull request проходят CI, но не публикуют релизы.

Для сборок основной ветки нужны Repository Secrets в Settings → Secrets and variables → Actions:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` и `ANDROID_KEY_PASSWORD`. Не добавляйте keystore и пароли в репозиторий; храните резервную копию в надёжном месте.
## Поддержать разработку

Если Weboscope оказался полезен, можно поддержать разработку прямым криптовалютным переводом:

- **Bitcoin (BTC):** `bc1q9snxw3sxntxcvzyetstmd57tyjcnllf20zunv5`
- **Ethereum (ETH):** `0x9F325f199409d2f36Af00919E6388eCf930de558`
- **TON:** `UQA6cjJLkmeCVCFvm57Qg2w6LQI3IxlZ37okZhmNryMZzgAp`

Перед отправкой внимательно проверьте сеть и адрес. Переводы в блокчейне необратимы; комиссию сети оплачивает отправитель.

## Поддержка

Инструкции для вопросов, сообщений об ошибках и отчётов об уязвимостях — в
[SUPPORT.md](SUPPORT.md).

## Благодарности

Вдохновлено проектом [Tellyscope](https://github.com/man15h/tellyscope) — инструментом для управления Android TV через ADB. Weboscope адаптирует концепцию для LG webOS с использованием SSAP и SSH.## Поддержать разработку

Адреса для криптовалютных переводов и информация о них находятся в [FUNDING.md](FUNDING.md).

