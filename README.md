# Weboscope

**[English](#english)** | **[Русский](#russian)**

Flutter-приложение для управления **rooted LG webOS TV** по LAN: пульт, файлы, shell, деблоат, установка IPK. Без облака LG.

## <a id="russian"></a>Возможности (RU)
- Пульт: D-pad, тачпад, громкость, каналы, ввод текста
- Приложения: список, запуск/остановка, установка IPK
- Файлы: SFTP браузер, загрузка/скачивание, открытие на ТВ
- Shell: команды от root с историей
- Деблоат: обратимое скрытие системных приложений
- SSH по ключу: генерация RSA на телефоне
- SSDP обнаружение, WoL, RU/EN

## Транспорты
- SSAP: wss://TV:3001 (fallback ws:3000)
- SSH/SFTP (dartssh2, legacy-алгоритмы для webOS 1.x)

## Поддерживаемые ТВ
- webOS 4.x (напр. 43UK6450PLC) — root через faultmanager-autoroot
- webOS 1.x–3.4.2 (напр. 32LB650V) — root через mvpd-autoroot

## Сборка
    flutter pub get
    flutter build apk --release

---

## <a id="english"></a>Features (EN)
- Remote: D-pad, touchpad, volume, channels, text input
- Apps: list, launch/stop, install IPK
- Files: SFTP browser, upload/download, open on TV
- Shell: root commands with history
- Debloat: reversible hiding of system apps
- SSH key auth: RSA generation on phone
- SSDP discovery, WoL, RU/EN

## Transports
- SSAP: wss://TV:3001 (fallback ws:3000)
- SSH/SFTP (dartssh2, legacy algorithms for webOS 1.x)

## Supported TVs
- webOS 4.x (e.g. 43UK6450PLC) — root via faultmanager-autoroot
- webOS 1.x–3.4.2 (e.g. 32LB650V) — root via mvpd-autoroot

## Build
    flutter pub get
    flutter build apk --release

## Credits
Inspired by [Tellyscope](https://github.com/man15h/tellyscope).

## License
MIT
