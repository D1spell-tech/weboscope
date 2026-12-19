# Weboscope

**[English](README.md)**

Flutter-приложение для управления **rooted LG webOS TV** по локальной сети: пульт, файлы, root-shell, деблоат, установка IPK. Без облака LG.

## Возможности

- **Пульт**: D-pad, тачпад/указатель, Back/Home/Menu/Exit, громкость, каналы, ввод текста
- **Приложения**: список, запуск/остановка, удаление пользовательских, установка IPK
- **Файлы**: SFTP браузер, загрузка/скачивание/удаление, открытие медиа на ТВ
- **Shell**: команды от root с историей и подтверждением опасных
- **Деблоат**: обратимое скрытие системных приложений (блок-лист лаунчера)
- **SSH по ключу**: генерация и установка RSA-ключа или импорт существующего приватного ключа из файла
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

## Nightly и Stable

### Nightly

После успешного CI каждый push в ветку создаёт или обновляет отдельный rolling prerelease
для этой ветки. Например, у `main` будет свой Nightly, у `dev` — свой.
Обновление публикуется только после успешных анализа, тестов, сборки и проверки APK.

Nightly — тестовая сборка с временным debug signing key GitHub Actions. Подпись может
отличаться между запусками; Android может потребовать удалить предыдущую версию перед
установкой новой. Удаление приложения может привести к потере его локальных данных.
Nightly не предназначен для обновления Stable и наоборот.

### Stable

Stable не создаётся автоматически при каждом push. Для выпуска проверенной версии
нужно вручную создать тег, совпадающий с версией приложения в `pubspec.yaml` до знака `+`.
Например, для `version: 1.1.1+3` нужен тег `v1.1.1`.

Stable можно выпустить только тегом, указывающим на уже влитый в `main` коммит; CI дополнительно проверит это.
Stable собирается с постоянным release-keystore. Перед созданием тега проверьте наличие
четырёх Repository Secrets в Settings → Secrets and variables → Actions:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
`ANDROID_KEY_PASSWORD`. Значение `ANDROID_KEYSTORE_BASE64` — Base64 от файла
keystore. Сам keystore и пароли нельзя добавлять в репозиторий; сохраните keystore
и резервную копию паролей надолго.

После успешной сборки GitHub Actions создаст **черновик Stable Release** с APK и SHA-256
checksum-файлом. Проверьте изменения и артефакты, затем вручную опубликуйте черновик на
странице [Releases](https://github.com/D1spell-tech/weboscope/releases).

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
