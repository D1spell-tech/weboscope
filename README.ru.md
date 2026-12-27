# Weboscope

**[English](README.md)**

[![Latest release](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fapi.github.com%2Frepos%2FD1spell-tech%2Fweboscope%2Freleases%2Flatest&query=%24.tag_name&label=release&logo=github)](https://github.com/D1spell-tech/weboscope/releases/latest) [![CI](https://img.shields.io/github/actions/workflow/status/D1spell-tech/weboscope/build.yml?branch=main&label=CI)](https://github.com/D1spell-tech/weboscope/actions/workflows/build.yml) [![Downloads](https://img.shields.io/github/downloads/D1spell-tech/weboscope/app-release.apk?label=downloads)](https://github.com/D1spell-tech/weboscope/releases) [![License](https://img.shields.io/github/license/D1spell-tech/weboscope)](LICENSE) [![Minimum Android](https://img.shields.io/badge/Android-7.0%2B%20(API%2024)-3DDC84?logo=android&logoColor=white)](https://developer.android.com/about/versions/nougat) [![Target Android](https://img.shields.io/badge/Target%20Android-16%20(API%2036)-3DDC84?logo=android&logoColor=white)](https://developer.android.com/about/versions/16) [![Target SDK](https://img.shields.io/badge/targetSdk-36-3DDC84?logo=android&logoColor=white)](https://developer.android.com/guide/topics/manifest/uses-sdk-element) [![Compile SDK](https://img.shields.io/badge/compileSdk-36-3DDC84?logo=android&logoColor=white)](https://developer.android.com/studio/releases/platforms) [![ABI](https://img.shields.io/badge/ABI-Universal%20APK-blue)](#android-compatibility) [![Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)

Flutter-приложение для управления **rooted LG webOS TV** по локальной сети: пульт, файлы, root-shell, деблоат, установка IPK. Без облака LG.

## Совместимость с Android

- Минимальная версия ОС: Android 7.0 (API 24).
- Целевая версия Android: Android 16 (API 36), `targetSdk = 36`.
- Compile SDK: API 36.
- В релизе публикуется один универсальный APK с ABI `arm64-v8a`, `armeabi-v7a` и `x86_64`; отдельных APK для каждой архитектуры нет.

## Возможности

- **Обзор**: мониторинг ЦП, ОЗУ, сетевой скорости и внутреннего хранилища через SSH
- **Пульт**: полноэкранное окно управления — D-pad, тачпад/указатель, Back/Home/Menu/Exit, громкость, каналы, ввод текста; закрытие свайпом от края или системной кнопкой Back
- **Приложения**: список, запуск/остановка, удаление пользовательских, установка IPK
- **Файлы**: SFTP-браузер, загрузка/скачивание/удаление, открытие медиа на ТВ
- **Shell**: безопасный режим по умолчанию (allowlist команд только для чтения); расширенный root-shell скрыт в дополнительных настройках
- **Твики**: обратимые изменения настроек с журналом для каждого ТВ и функцией отката
- **Деблоат**: встроенный и пользовательский каталоги сторонних приложений; удаляются только пакеты, которые ТВ помечает как удаляемые; системные приложения защищены
- **SSH по ключу**: генерация ключа на телефоне или импорт готового приватного PEM/OpenSSH-ключа, в том числе зашифрованного
- **Обнаружение**: SSDP, Wake-on-LAN, локализация на русском и английском



## Скриншоты

<table>
  <tr>
    <th align="center">Обзор</th>
    <th align="center">Пульт</th>
    <th align="center">Деблоат</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/ru/overview.png" alt="Главный экран Weboscope" width="220"></td>
    <td align="center"><img src="docs/screenshots/ru/remote.png" alt="Пульт управления Weboscope" width="220"></td>
    <td align="center"><img src="docs/screenshots/ru/debloat.png" alt="Экран деблоата Weboscope" width="220"></td>
  </tr>
</table>

## Debloat

Встроенный каталог Debloat вручную поддерживается в `lib/core/debloat_catalog.dart`: это список ID в исходном коде, а не актуальная лента стороннего сервиса. Он не претендует на полноту. Пользователь может добавлять ID вручную или импортировать/экспортировать собственный список JSON из экрана Debloat. Пользовательский список хранится локально на телефоне и применяется ко всем добавленным телевизорам.

Debloat сверяет ID с полным ответом `listApps` выбранного ТВ. Приложение отображается только если оно установлено, а удаление доступно только при `removable=true` и отсутствии признака системного приложения. Встроенные приложения LG и пакеты с неподтверждённым статусом защищены. Удаление приложения нельзя отменить через Weboscope.

## Твики

Твики разделены по уровню риска:

- **Безопасные** — обратимые настройки промо, спортивных уведомлений, Live Plus (ACR) и рекомендаций. Weboscope меняет только параметры, которые ТВ сообщает как включённые, проверяет результат и сохраняет исходные значения в журнале конкретного телевизора.
- **Ситуативные** — флаг Homebrew Channel `blockUpdates`. Он блокирует в том числе обновления прошивки с исправлениями безопасности и ошибок, поэтому включать его стоит только по конкретной причине. По умолчанию он выключен; Weboscope умеет вернуть прежнее значение.
- **Потенциально небезопасные** — установка сторонних лаунчеров и настройка перехвата кнопки Home/автозапуска. Раздел скрыт, пока пользователь отдельно не включит **«Разрешить потенциально опасные твики»** в Настройки → Дополнительные настройки. Это разрешение не связано с unrestricted root-shell.

В каталоге доступны [Launch Home](https://github.com/gprot42/webos-launch-home) (для webOS 4.x заявлена работа по сообщениям пользователей), [Luma](https://github.com/ecklf/lg-luma) (запуск на webOS 4+) и [Home Chooser](https://github.com/webosbrew/home-chooser) — выбор приложения для кнопки Home с поддержкой webOS 4–12. Для Luma на webOS 4 установите Home Chooser и выберите Luma в нём; Home Chooser возвращает LG Home, если удалить его или выбранный лаунчер. Weboscope загружает последний стабильный IPK из GitHub Releases каждого проекта, сверяет SHA-256 с метаданными GitHub и проверяет ID пакета до установки через SSH/Homebrew Channel. Одна установка лаунчера не заменяет LG Home; выбор Home и автозапуск настраиваются отдельно.

Журнал отката Weboscope не отменяет хуки автозапуска и перехват Home, которые устанавливает сам сторонний лаунчер. Перед его удалением отключите эти функции в настройках самого лаунчера; не включайте перехват Home одновременно у двух лаунчеров. Полный откат возвращает только значения, записанные Weboscope, и не является заводским сбросом и не восстанавливает удалённые приложения.


## Безопасность

По умолчанию включён безопасный режим: shell принимает ограниченный набор команд только для чтения, команды с пайпами/перенаправлениями блокируются, а файловый браузер ограничен внутренним хранилищем и USB. Символьные ссылки не открываются, рекурсивное удаление папок выключено.

Расширенный root-доступ находится в свёрнутом разделе «Дополнительные настройки» внизу настроек и выключен по умолчанию. При включении приложение предупреждает о риске произвольных root-команд. Эти ограничения защищают действия внутри Weboscope, но не превращают root SSH на самом телевизоре в непривилегированную учётную запись: внешний SSH-клиент по-прежнему получает те же права.

## Транспорты

- **SSAP** (JSON over WebSocket): wss://TV:3001; дополнительный ws://TV:3000 для старых телевизоров (включается вручную в настройках; без шифрования)
- **SSH/SFTP** (dartssh2, legacy-алгоритмы для webOS 1.x)
- **Luna-send** через SSH для системных операций

## Проверенные конфигурации ТВ

Перечисленные ниже модели и версии webOS — это конфигурации, на которых проверялась процедура получения root-доступа и настройки Weboscope. **Это не белый список совместимости и не ограничение на модели телевизоров, с которыми может работать приложение.**

- webOS 4.x (например, 43UK6450PLC) — проверено с root, полученным через faultmanager-autoroot
- webOS 1.x–3.4.2 (например, 32LB650V) — проверено с root, полученным через mvpd-autoroot

Weboscope может работать и с другими телевизорами LG на webOS при наличии root-доступа. Модель не обязана присутствовать в этом списке: важно, чтобы телевизор предоставлял необходимый SSH-доступ с правами root, а также используемые приложением службы и функции SSAP/Luna. Доступность отдельных функций и совместимость зависят от версии webOS и прошивки; для моделей, которых нет в списке, совместимость отдельно не проверялась.

Требуется SSH-доступ (например, через Homebrew Channel). Пароль по умолчанию — **alpine**, только если он не был изменён.

## Сборка

    flutter pub get
    flutter build apk --release --target-platform android-arm,android-arm64,android-x64
    # APK: build/app/outputs/flutter-apk/app-release.apk

Каждый push запускает анализ, тесты и сборку APK. Pull request также проходит CI, но не публикует релиз.

## Релизы

Используется один стабильный канал релизов. Каждая успешная сборка ветки `main` получает собственный тег вида `v1.1.3+70` и отдельную запись в [истории релизов](https://github.com/D1spell-tech/weboscope/releases). GitHub автоматически помечает самую свежую сборку как последнюю; постоянная ссылка на актуальный APK: [скачать последнюю версию](https://github.com/D1spell-tech/weboscope/releases/latest/download/app-release.apk). Старые релизы сохраняются, даты публикации больше не перезаписываются обновлением одного и того же Release.

Weboscope автоматически проверяет обновления при запуске (не чаще раза в сутки), а также позволяет запустить проверку вручную в «Настройках». При обнаружении новой сборки приложение скачивает APK и проверяет его SHA-256 по данным GitHub перед открытием системного установщика Android. Для установки нужно подтвердить действие в Android; при первом обновлении может понадобиться разрешить установку приложений из Weboscope в системных настройках.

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

GNU General Public License v3.0 only ([LICENSE](LICENSE)). Copyright (C) 2026 D1spell-tech.

## Отказ от ответственности

Использование root-доступа может аннулировать гарантию. Разработчики не несут ответственности за возможные повреждения оборудования. Используйте приложение только в доверенных сетях.
