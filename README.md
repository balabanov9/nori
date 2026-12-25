<div align="center">

<img src="docs/logo.png" width="108" height="108" alt="Nori Logo" />

# Nori

**Лёгкий, быстрый и независимый open-source VPN-клиент для Android**  
*Apple iOS 26 Liquid Glass · Deep Sapphire × Ice Cyan · Xray-core v26.12.22*

<p>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-38BDF8?style=flat-square" alt="License MIT" /></a>
  <img src="https://img.shields.io/badge/Android-7.0%2B%20(arm64--v8a)-0284C7?style=flat-square&logo=android&logoColor=white" alt="Android 7.0+" />
  <img src="https://img.shields.io/badge/Xray--core-v26.12.22-0EA5E9?style=flat-square" alt="Xray-core v26.12.22" />
  <img src="https://img.shields.io/badge/Flutter-3.50-7DD3FC?style=flat-square&logo=flutter&logoColor=041320" alt="Flutter" />
  <img src="https://img.shields.io/badge/Version-1.0.0-10B981?style=flat-square" alt="Version 1.0.0" />
</p>

<p>
  <a href="#возможности">Возможности</a> •
  <a href="#интерфейс">Интерфейс</a> •
  <a href="#оптимизации-ядра">Оптимизации ядра</a> •
  <a href="#сборка-из-исходников">Сборка</a> •
  <a href="#приватность">Приватность</a> •
  <a href="BUILD_GUIDE.md">BUILD_GUIDE</a> •
  <a href="server/DEPLOY_GUIDE.md">OTA &amp; FCM сервер</a>
</p>

</div>

---

> **Nori** — независимый клиент с открытым исходным кодом под лицензией **MIT**.  
> Не содержит встроенных серверов, подписок, телеметрии по умолчанию или приватных ключей. Не связан с официальными приложениями сторонних VPN-сервисов.

---

## Возможности

| Категория | Что умеет Nori |
| :--- | :--- |
| **Протоколы** | `VLESS` (Reality / Vision / xHTTP / gRPC / WS), `Trojan`, `VMess`, `Shadowsocks`, **`Hysteria2`** (`salamander` → `finalmask.udp` + профиль скорости **Brutal**) |
| **Умный URL-test** | 2-этапный keep-alive RTT до `generate_204` через встроенный `libxray.so` (12 потоков, работает даже при активном VPN), автовыбор без `н/д` |
| **Плавность 120 Гц** | Свайп между всеми 5 разделами (`PageView` + `RepaintBoundary` + живая стеклянная линза 1-в-1 за пальцем) |
| **Дизайн Apple iOS 26** | Матовые сапфирово-ледяные диалоги (`BackdropFilter` 32px, кнопки-капсулы), адаптивное стекло без фризов на слабых устройствах |
| **Маршрутизация** | Обход RU / LAN, блокировка рекламы, пользовательские домены с высшим приоритетом, **исключение приложений** (банки, Mir Pay, Госуслуги) |
| **Подписки** | Нативная поддержка Xray JSON и URI-подписок, отображение квоты (`subscription-userinfo`), дедупликация серверов с общим IP, удаление без «сирот» |
| **Статус-бар** | Нативная капсула **Android 16+ Live Updates** (без разрешения наложения поверх окон) |
| **Для разработчика** | Скрытое меню (**7 нажатий** на «Версия» в «О проекте»): импорт Xray JSON, редактор Xray JSON, превью диалогов, копирование безопасной диагностики |

---

## Интерфейс

<div align="center">
  <img src="docs/screenshots/01_home_off.png" width="24%" alt="Главная" />
  <img src="docs/screenshots/02_home_on.png" width="24%" alt="Подключено" />
  <img src="docs/screenshots/03_locations.png" width="24%" alt="Локации" />
  <img src="docs/screenshots/05_routes.png" width="24%" alt="Правила" />
</div>

<details>
<summary><b>Ещё скриншоты (Настройки, О проекте, Apple-диалог)</b></summary>
<br />
<div align="center">
  <img src="docs/screenshots/06_settings.png" width="28%" alt="Настройки" />
  <img src="docs/screenshots/11_about_sheet.png" width="28%" alt="О проекте" />
  <img src="docs/screenshots/apple_dialog_preview.png" width="28%" alt="Apple Liquid Glass диалог" />
</div>
</details>

---

## Оптимизации ядра

Nori изначально заточен под мобильные сети (Wi-Fi ↔ 4G/LTE) и устраняет типовые проблемы Xray-клиентов:

- **Ускоренный `hev-socks5-tunnel`:** `TCP 128 КБ` / `UDP 1 МБ` буферы, `MTU 8500`, встроенный `mapdns` (`198.18.0.2:53`).
- **Спокойный Go-рантайм:** `GOMEMLIMIT=64MiB`, `GOGC=100`, `policy.bufferSize: 128 КБ`, `handshake: 4`, `loglevel: error`, без лишней `user`-статистики на каждом пакете.
- **Мгновенный Wi-Fi ↔ 4G хэндофф:** `ConnectivityManager.NetworkCallback` с дебаунсом `900 мс` автоматически перепривязывает сокеты при смене сети.
- **Умное анти-лаги HTTP/3 (QUIC):** автоматически отключает `UDP/443` **только на TCP-нодах** (YouTube/Chrome быстрее по HTTP/2 + Vision), оставляя нативный QUIC на `Hysteria2`.
- **Deadlock-free DNS:** домен сервера всегда резолвится через `localhost`, прямые RU-домены — через `77.88.8.8`, `domainStrategy: AsIs`, `sniffing.routeOnly: true`.
- **Защита от убийства в фоне:** быстрый ярлык настроек батареи в «Опциях» (актуально для vivo/iQOO, Xiaomi, Realme) и честный `START_STICKY` foreground service.
- **Раздельное туннелирование без `QUERY_ALL_PACKAGES`:** использует безопасный `<queries>` `MAIN/LAUNCHER`.

---

## Архитектура

```text
lib/
├── models/       # ServerNode, SubscriptionInfo, Nori/FlozSettings
├── services/     # XrayConfigBuilder (v26 + finalmask), URL-test bridge, LinkParser, Storage
├── state/        # FlozController (reactive ChangeNotifier, autopick, orphan sweep)
├── theme/        # Deep Sapphire × Ice Cyan palette (Apple iOS 26 Liquid Glass)
└── ui/
    ├── floz_shell.dart   # 120Hz PageView + finger-tracked liquid glass capsule
    ├── screens/          # Home, Locations, Checks, Routes (+ Split Tunnel), Settings
    └── widgets/          # Apple glass dialog, About, Update, Config editor, Nori logo
android/
└── app/src/main/kotlin/org/flozvpn/flozvpn_app/
    ├── FlozVpnService.kt   # libxray.so + hev-socks5-tunnel + NetworkCallback + Live Updates
    ├── MainActivity.kt     # MethodChannel, multi-outbound URL-test, app picker, OTA installer
    └── TProxyService.kt    # JNI bridge to libhev-socks5-tunnel.so
```

---

## Личные конфиги

Нажмите **+**, чтобы добавить ключ VLESS, VMess, Trojan, Shadowsocks или Hysteria2. Подписка для этого не нужна. Если конфигов несколько, стрелки на главной переключают их по кругу. Для выбора нажмите на счётчик личных конфигов или карточку подписки. В шторке **Все профили** выберите конфиг или подписку.

На главной отображается только одна карточка. В **Локациях** видны либо личные конфиги, либо серверы выбранной подписки. Пинг и автоматический выбор работают в этом же списке. Очистка личных конфигов сохраняет подписки. Просмотр другой подписки не разрывает активное соединение. При выборе другого сервера VPN переподключится.

<img src="docs/screenshots/profiles_home.png" width="38%" alt="Стрелки выбора личного конфига на главной" /> <img src="docs/screenshots/profiles_sheet.png" width="38%" alt="Список профилей с отметкой активного сервера" />

## Защищённые ссылки crypt2

С Nori 1.0.16 можно передать подписку или один ключ без пароля. Создание и открытие ссылки происходят на устройстве. Сервер Nori не участвует. Для загрузки самой подписки после подтверждения нужен доступ к провайдеру. Старые ссылки `crypt1` больше не открываются. Создайте новую ссылку из исходных данных.

### Отправка

1. Откройте **Опции → Зашифровать ссылку**. Вставьте конфигурацию или адрес подписки. Укажите понятное название без секретов.
2. **Для одного получателя** попросите его в этом же окне нажать **Скопировать мой код устройства** и прислать код `N2-…`. Проверьте код по доверенному каналу, включите **Только для одного устройства** и вставьте код. Привязанную ссылку откроет только клиент с соответствующим закрытым ключом. После утраты ключа потребуется новая ссылка.
3. **Для нескольких получателей** оставьте переключатель выключенным. Любой, у кого есть ссылка и официальная сборка Nori, сможет импортировать профиль.

<img src="docs/screenshots/crypto_1.png" width="38%" alt="Создание переносимой ссылки" /> <img src="docs/screenshots/crypto_2.png" width="38%" alt="Код получателя и привязка" />

4. Нажмите **Создать защищённую ссылку → Скопировать**. Отправьте получателю весь текст `nori://crypt2/…`.

### Получение

Откройте ссылку или выберите **+ → Вставить → Добавить**. Нажимайте **Импортировать**, только если доверяете отправителю. Шифрование не удостоверяет личность отправителя. При включённой отправке HWID провайдер подписки получит данные устройства.

<img src="docs/screenshots/crypto_3.png" width="38%" alt="Готовая ссылка для копирования" /> <img src="docs/screenshots/crypto_4.png" width="38%" alt="Подтверждение импорта" />

### Границы защиты

Значок замка обозначает профиль со скрытыми параметрами. В Nori нельзя посмотреть, изменить или скопировать его Xray JSON даже в режиме разработчика. Профили на диске шифруются AES-256-GCM с отдельным ключом в защищённом хранилище ОС. Во время подключения ядру нужны открытые параметры. Контроль над устройством или изменённый клиент могут позволить извлечение данных. Для отзыва доступа используйте отдельные учётные данные на стороне провайдера.

Для каждой ссылки создаётся новая пара X25519. Ключ AES-256-GCM получается через HKDF-SHA256. У переносимых ссылок общий ключ получателя входит в официальные сборки и может быть извлечён. Для конфиденциальной передачи выбирайте привязку, которая использует собственную пару ключей получателя.

### Python и боты

Установите пакет `cryptography`. Запустите `python3 tools/nori_link.py encrypt -n Север` и передайте исходную ссылку через стандартный ввод. Для привязки добавьте `--recipient N2-…`. Пример для бота

```python
from tools.nori_link import encrypt_link
link = encrypt_link(config, name="Север", recipient=device_code)
```

## Быстрый выбор локации

Нажмите звезду рядом с сервером и включите **Избранное**. Нажмите спидометр, затем **С пингом**, чтобы оставить только ответившие серверы. Прокрутите ряд кнопок в сторону, чтобы выбрать протокол, если их несколько. Сортировки **А–Я** и **По пингу** переключаются одним касанием. Повторное нажатие возвращает исходный порядок.

## Сборка из исходников

### Минимальные требования
- **Android 7.0 (API 24)+**, архитектура **`arm64-v8a`** (для нативной капсулы Live Updates — **Android 16 / API 36+**)
- **Flutter SDK** `>= 3.47`, **JDK 21**, **Android SDK 36**, **NDK `28.2.13676358`**

```bash
git clone https://github.com/balabanov9/nori.git
cd nori
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release --target-platform=android-arm64
```

Подробное руководство (включая подпись APK, нативные `.so`, опциональный FCM и скрытый режим разработчика) находится в [**BUILD_GUIDE.md**](BUILD_GUIDE.md).


---

## Свой сервер обновлений (OTA) и Push (FCM v1)

В папке [**`server/`**](server/) находится готовый self-hosted сервер (`server.py` на чистом Python 3 без pip-зависимостей) с **Apple Liquid Glass веб-панелью** (`admin.html` в цветах Nori) и поддержкой **Firebase Cloud Messaging V1**.

Пошаговая инструкция по установке на VPS, настройке nginx / Cloudflare Tunnel и подключению FCM: [**server/DEPLOY_GUIDE.md**](server/DEPLOY_GUIDE.md).

---

## Приватность

- Весь код открыт и собирается воспроизводимо из этого репозитория.
- Подписки и ключи хранятся **только локально** на устройстве.
- При копировании диагностики автоматически вырезаются `vless://`, `hy2://`, `trojan://`, `ss://`, UUID и ссылки подписок.
- Firebase (`google-services.json`) не включён и полностью опционален.

---


---

## 🍎 Версия для iOS (iPhone / iPad)

**Nori** поддерживает системный VPN на **iOS 15+** через нативное расширение **`NEPacketTunnelProvider`** (`ios/NoriPacketTunnel`) и ядро **MXray (`LibXray`)** с встроенными `geoip.dat` и `geosite.dat`.

### Как установить на iPhone
1. Скачайте свежий **`Nori-unsigned.ipa`** из [GitHub Releases](https://github.com/balabanov9/nori/releases) или из артефактов вкладки **Actions → Nori iOS Release (.ipa)**.
2. Подпишите `.ipa` одним из способов:
   - **Личный P12-сертификат + `.mobileprovision` по UDID** (через **Feather**, **ESign**, **Sideloadly** или `zsign`) — обязательно убедитесь, что в профиль включены права **`NetworkExtension` (`packet-tunnel-provider`)** для `org.nori.app` и `org.nori.app.PacketTunnel`.
   - **TestFlight / Xcode** (аккаунт Apple Developer Program) — откройте `ios/Runner.xcworkspace`, настройте **Signing & Capabilities** для целей `Runner` (`org.nori.app`) и `NoriPacketTunnel` (`org.nori.app.PacketTunnel`), включив **Network Extensions → Packet Tunnel**.
   - **TrollStore** (на iOS 14.0–16.6.1 / 17.0) — устанавливается напрямую без подписи.
3. При первом подключении подтвердите системный запрос iOS на добавление профиля VPN **Nori**.

### Сборка iOS из исходников
- **Через GitHub Actions (без Mac)**: форкните репозиторий и запустите workflow **Actions → Nori iOS Release (.ipa)** (`macos-15`, Xcode 26.3, Flutter 3.50.4) — артефакт `Nori-unsigned.ipa` соберётся автоматически за ~9 минут.
- **Локально на Mac**:
  ```bash
  flutter pub get --enforce-lockfile
  flutter test test/session_test.dart
  flutter build ios --release --no-codesign
  ```
Подробный чек-лист сборки и приёмки на iPhone смотрите в [`BUILD_GUIDE.md`](BUILD_GUIDE.md).

---

## Лицензия

Проект распространяется под лицензией [**MIT**](LICENSE) · © 2026 Nori Contributors.

<div align="center">
  <sub>Сделано с фокусом на скорость, чистоту интерфейса и уважение к пользователям.</sub>
</div>
