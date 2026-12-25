<div align="center">

<img src="docs/logo.png" width="108" height="108" alt="Nori Logo" />

# Nori

**Быстрый, лёгкий и независимый open-source VPN-клиент на базе Xray-core для Android и iOS**  
*Apple iOS 26 Liquid Glass · Deep Sapphire × Ice Cyan · Xray-core v26.12.22*

<p>
  <a href="https://github.com/balabanov9/nori/releases/latest"><img src="https://img.shields.io/badge/Release-v1.0.20-10B981?style=flat-square" alt="Release v1.0.20" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-38BDF8?style=flat-square" alt="License MIT" /></a>
  <img src="https://img.shields.io/badge/Android-7.0%2B%20(arm64--v8a)-0284C7?style=flat-square&logo=android&logoColor=white" alt="Android 7.0+" />
  <img src="https://img.shields.io/badge/iOS-15%2B%20(PacketTunnel)-1E293B?style=flat-square&logo=apple&logoColor=white" alt="iOS 15+" />
  <img src="https://img.shields.io/badge/Xray--core-v26.12.22-0EA5E9?style=flat-square" alt="Xray-core v26.12.22" />
  <img src="https://img.shields.io/badge/Flutter-3.50-7DD3FC?style=flat-square&logo=flutter&logoColor=041320" alt="Flutter 3.50" />
</p>

<p>
  <a href="#скачать">Скачать</a> •
  <a href="#возможности">Возможности</a> •
  <a href="#интерфейс">Интерфейс</a> •
  <a href="#защищённые-ссылки-crypt2">Ссылки crypt2</a> •
  <a href="#версия-для-ios">iOS</a> •
  <a href="#оптимизации-ядра-и-lte5g">Ядро и LTE/5G</a> •
  <a href="#сборка-из-исходников">Сборка</a>
</p>

</div>

---

> **Nori** — независимый клиент с открытым исходным кодом под лицензией **MIT**.  
> Не содержит встроенных серверов, подписок, рекламы, трекеров и телеметрии по умолчанию. Не связан с официальными приложениями сторонних VPN-сервисов.

---

## Скачать

| Платформа | Сборка | Откуда скачать |
| :--- | :--- | :--- |
| **Android 7.0+** (`arm64-v8a`) | Готовый `.apk` + встроенные OTA-обновления | [**GitHub Releases**](https://github.com/balabanov9/nori/releases/latest) · [Прямой OTA-канал](https://updates.edgegrid.online/nori/latest) |
| **iOS 15+** (`iPhone / iPad`) | `Nori-unsigned.ipa` (`NEPacketTunnelProvider` + MXray) | [**GitHub Releases**](https://github.com/balabanov9/nori/releases/latest) · [Инструкция по установке](#версия-для-ios) |

---

## Возможности

| Категория | Что умеет Nori |
| :--- | :--- |
| **Протоколы** | `VLESS` (REALITY / Vision / xHTTP / gRPC / WS / `encryption` + `pqv` `mldsa65Verify`), **`Hysteria2`** (`salamander` через `finalmask.udp` + профиль **Brutal**), `Trojan`, `VMess`, `Shadowsocks` |
| **Живой пинг (`unified-delay`)** | Однопортовый Xray HTTP-инбаунд (`accounts` + `user`-маршрутизация) и 2-этапный замер по постоянному `CONNECT`-сокету (в стиле FlClashX / Mihomo), потоковый вывод в реальном времени, живая пилюля прогресса с отменой и 3-полосная шкала сигнала |
| **Умный автовыбор и резерв** | EWMA-сглаживание задержки, штрафы за сбои с остыванием, гистерезис `45 мс`, приоритет избранным `★`, ранний **Fast-Connect** и бесшовный резерв топ-3 серверов прямо в ядре (`burstObservatory` + `leastLoad`) |
| **Мобильный интернет LTE/5G** | `tcpKeepAliveIdle: 30с` против обрывов операторского NAT, `happyEyeballs`, `registerDefaultNetworkCallback` + `setUnderlyingNetworks`, быстрый переход Wi-Fi ↔ LTE и анти-DPI фрагментация TLS (Выкл / Мягкая / Сильная) |
| **Профили и подписки** | Несколько подписок и личных конфигов с полной изоляцией списков, пинга и автовыбора; шторка **«Все профили»**; избранные серверы `★`, фильтры по протоколам/доступности, сортировки `По пингу` и `А–Я`, квота и автообновление по `profile-update-interval` |
| **Защищённые ссылки `crypt2`** | Передача подписок и ключей по `nori://crypt2/…` без паролей и серверов (`X25519` + `HKDF-SHA256` + `AES-256-GCM`) — переносимые или с привязкой к коду устройства `N2-…`, локальное шифрование закрытых профилей в хранилище ОС |
| **Маршрутизация и приложения** | Режимы `Правила / Глобально / Прямой`, обход РФ и LAN, блокировка рекламы, пользовательские домены с высшим приоритетом, **раздельное туннелирование приложений** (банки, Mir Pay, Госуслуги) |
| **Интерфейс 120 Гц** | Дизайн Apple iOS 26 Liquid Glass (`Deep Sapphire × Ice Cyan`), свайпы между вкладками, нативная капсула **Android 16+ Live Updates** и живая скорость `↓ / ↑` в уведомлении |

---

## Интерфейс

<div align="center">
  <img src="docs/screenshots/01_home_off.png" width="24%" alt="Главная" />
  <img src="docs/screenshots/02_home_on.png" width="24%" alt="Подключено" />
  <img src="docs/screenshots/03_locations.png" width="24%" alt="Локации и пинг" />
  <img src="docs/screenshots/05_routes.png" width="24%" alt="Правила маршрутизации" />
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

## Быстрый старт и профили

1. Нажмите **`+`** на Главной или в **Локациях** и вставьте ссылку подписки (`https://…`), одиночный ключ (`vless://`, `hy2://`, `trojan://`, `vmess://`, `ss://`) или защищённую ссылку `nori://crypt2/…` — либо просто откройте ссылку `nori://…` из Telegram.
2. На главной всегда отображается **одна активная карточка** — подписки или личных конфигов. Нажмите на неё, чтобы открыть шторку **«Все профили»** и переключиться без разрыва текущего VPN.
3. В **Локациях** доступны фильтры **Избранное** (`★`), **С пингом**, фильтр по протоколам и сортировки **По пингу** / **А–Я**. Нажмите спидометр, чтобы запустить потоковый замер задержки (повторное нажатие останавливает скан).

<div align="center">
  <img src="docs/screenshots/profiles_home.png" width="36%" alt="Переключатель личных конфигов на главной" />
  <img src="docs/screenshots/profiles_sheet.png" width="36%" alt="Шторка Все профили" />
</div>

---

## Защищённые ссылки `crypt2`

Начиная с **Nori 1.0.16**, подписку или отдельный ключ можно передать ссылкой `nori://crypt2/…` **без паролей и без сервера** — шифрование и расшифровка происходят полностью на устройстве.

### Как отправить
1. Откройте **Опции → Зашифровать ссылку**, вставьте подписку или ключ и задайте понятное название.
2. **Для одного устройства (максимальная защита):** попросите получателя в том же окне нажать **«Скопировать мой код устройства»** (`N2-…`), сверьте код, включите **«Только для одного устройства»** и вставьте код. Открыть такую ссылку сможет только устройство с этим закрытым ключом.
3. **Для нескольких получателей:** оставьте переключатель выключенным — ссылку сможет импортировать любая официальная сборка Nori.
4. Нажмите **«Создать защищённую ссылку» → «Скопировать»** и отправьте `nori://crypt2/…`.

<div align="center">
  <img src="docs/screenshots/crypto_1.png" width="36%" alt="Создание переносимой ссылки" />
  <img src="docs/screenshots/crypto_2.png" width="36%" alt="Привязка по коду устройства N2" />
</div>

### Как получить
Откройте ссылку `nori://crypt2/…` или вставьте её через **`+ → Вставить → Добавить`**. Перед добавлением Nori всегда показывает подтверждение — нажимайте **«Импортировать»**, только если доверяете отправителю.

<div align="center">
  <img src="docs/screenshots/crypto_3.png" width="36%" alt="Готовая защищённая ссылка" />
  <img src="docs/screenshots/crypto_4.png" width="36%" alt="Подтверждение импорта" />
</div>

### Безопасность и CLI для ботов
- **Криптография:** эфемерная пара `X25519` для каждой ссылки + `HKDF-SHA256` + `AES-256-GCM`.
- **Защищённые профили (🔒):** скрывают параметры подключения, блокируют просмотр/редактирование/копирование Xray JSON (даже в режиме разработчика) и хранятся на диске зашифрованными через `flutter_secure_storage`.
- **Генерация из Python / Telegram-ботов** (`pip install cryptography`):
  ```bash
  echo "https://example.com/sub/token" | python3 tools/nori_link.py encrypt -n "Север" --recipient N2-XXXX
  ```
  ```python
  from tools.nori_link import encrypt_link
  link = encrypt_link(config, name="Север", recipient=device_code)
  ```

---

## Оптимизации ядра и LTE/5G

Nori спроектирован специально под нестабильные мобильные сети и жёсткие DPI-фильтры:

- **Честный `unified-delay` пинг (Android):** 1 локальный порт Xray с `user`-маршрутизацией (запуск ~50–90 мс), постоянный `CONNECT`-сокет без лишнего вложенного TLS, 16 потоков с живым стримингом результатов и авто-фолбэком `gstatic:80 → cloudflare:80 → gstatic:443`.
- **Умный автовыбор + `burstObservatory`:** сглаживание EWMA, штрафы за сбои, гистерезис `45 мс`, ранний Fast-Connect и встроенный в Xray пул из топ-3 серверов (`leastLoad`, `fallbackTag: proxy_0`, включая мобильный резерв).
- **Живучий мобильный интернет (LTE/5G):** `tcpKeepAliveIdle: 30с` + `tcpKeepAliveInterval: 15с` предотвращают тихие разрывы в операторском NAT; `happyEyeballs` ускоряет dual-stack IPv4/IPv6; `registerDefaultNetworkCallback` + `setUnderlyingNetworks` обеспечивают мгновенный переход Wi-Fi ↔ LTE без ложных обрывов.
- **Тюнинг буферов и памяти:** `hev-socks5-tunnel` (`TCP 256 КБ`, `UDP 1 МБ`, `udp-copy-buffer-nums: 20`, `MTU 8500`, встроенный `mapdns 198.18.0.2:53`), `GOMEMLIMIT=96MiB`, `policy.bufferSize: 256 КБ`, `handshake: 4`.
- **Умный QUIC и анти-DPI:** автоблокировка `UDP/443` только на TCP-нодах (YouTube быстрее по HTTP/2 + Vision, при этом Hysteria2 работает на полном QUIC) и опциональная фрагментация TLS ClientHello (`soft` / `strong`).
- **Deadlock-free DNS:** домены прокси (включая резервные) всегда резолвятся через `localhost`, прямые RU-домены — через `77.88.8.8`, `domainStrategy: AsIs`.
- **Без лишних разрешений:** список приложений для Split Tunneling строится через `<queries>` `MAIN/LAUNCHER` без `QUERY_ALL_PACKAGES`.

---

## Версия для iOS

**Nori** поддерживает системный VPN на **iOS 15+** через `NEPacketTunnelProvider` (`ios/NoriPacketTunnel`) и ядро **MXray (`LibXray`)** со встроенными `geoip.dat` и `geosite.dat`. Конфигурация передаётся в расширение через `startTunnel(options:)` и не сохраняется в системный профиль iOS.

### Установка на iPhone / iPad
1. Скачайте свежий **`Nori-v1.0.x-unsigned.ipa`** из [**GitHub Releases**](https://github.com/balabanov9/nori/releases/latest) или из артефактов **Actions → Nori iOS Release (.ipa)**.
2. Установите удобным способом:
   - **Личный P12-сертификат + `.mobileprovision` по UDID** (**Feather**, **ESign**, **Sideloadly**, `zsign`) — убедитесь, что в профиле включён entitlement **`NetworkExtension` (`packet-tunnel-provider`)** для `org.nori.app` и `org.nori.app.PacketTunnel`.
   - **TestFlight / Xcode** — откройте `ios/Runner.xcworkspace`, настройте **Signing & Capabilities** для `Runner` и `NoriPacketTunnel` (включите **Network Extensions → Packet Tunnel**).
   - **TrollStore** (iOS 14.0–16.6.1 / 17.0) — установка напрямую без подписи.
3. Подтвердите системный запрос iOS на добавление VPN-профиля **Nori**.

### Сборка iOS
- **В облаке без Mac:** форкните репозиторий и запустите workflow **Actions → Nori iOS Release (.ipa)** (`macos-15-intel`, Xcode 26.3, Flutter 3.50.4).
- **Локально на Mac:**
  ```bash
  flutter pub get --enforce-lockfile
  flutter test test/session_test.dart
  flutter build ios --release --no-codesign
  ```

---

## Архитектура

```text
lib/
├── models/       # ServerNode, SubscriptionInfo, FlozSettings
├── services/     # XrayConfigBuilder (v26 + burstObservatory), AutoSelectEngine,
│                 # NoriCryptoLink (crypt2), DeviceVault, PingService, StorageService
├── state/        # FlozController (изоляция профилей, стриминг пинга, автовыбор, гонки)
├── theme/        # Deep Sapphire × Ice Cyan (Apple iOS 26 Liquid Glass)
└── ui/
    ├── floz_shell.dart   # 120 Гц PageView + стеклянная капсула навигации
    ├── screens/          # Home, Locations, Checks, Routes (+ Split Tunnel), Settings
    └── widgets/          # Apple Glass Dialog, Crypto Sheet, About, Update, Config Editor
android/
└── app/src/main/kotlin/org/flozvpn/flozvpn_app/
    ├── FlozVpnService.kt # libxray.so + hev-socks5-tunnel + DefaultNetworkCallback + Live Updates
    ├── MainActivity.kt   # MethodChannel, single-inbound unified-delay URL-test, deep links, OTA
    └── TProxyService.kt  # JNI-мост к libhev-socks5-tunnel.so
ios/
├── Runner/               # NoriVPN.swift, SceneDelegate.swift (nori://), AppDelegate.swift
└── NoriPacketTunnel/     # PacketTunnelProvider.swift (NEPacketTunnelProvider + MXray)
tools/
└── nori_link.py          # Python CLI и библиотека генерации nori://crypt2/... для ботов
server/                   # Self-hosted OTA & FCM v1 сервер на Python 3 + веб-панель admin.html
```

---

## Сборка из исходников

### Требования
- **Android 7.0 (API 24)+**, `arm64-v8a` (для нативной капсулы Live Updates — Android 16 / API 36+)
- **Flutter SDK** `>= 3.47`, **JDK 21**, **Android SDK 36**, **NDK `28.2.13676358`**

```bash
git clone https://github.com/balabanov9/nori.git
cd nori
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release --target-platform=android-arm64
```

> Подробное руководство по сборке, подписи, скрытому режиму разработчика (**7 нажатий** на «Версия» в «О проекте») и приёмке iOS — в [**BUILD_GUIDE.md**](BUILD_GUIDE.md).  
> Установка своего OTA & FCM v1 сервера с админ-панелью — в [**server/DEPLOY_GUIDE.md**](server/DEPLOY_GUIDE.md).

---

## Приватность

- Весь исходный код открыт и собирается воспроизводимо из этого репозитория.
- Подписки, ключи и настройки хранятся **только локально** на устройстве; защищённые профили дополнительно шифруются `AES-256-GCM`.
- При копировании или отправке отчёта об ошибке автоматически вырезаются `nori://`, `vless://`, `hy2://`, `trojan://`, `vmess://`, `ss://`, UUID и ссылки подписок.
- Firebase (`google-services.json`) не входит в репозиторий и полностью опционален.

---

## Лицензия

Проект распространяется под лицензией [**MIT**](LICENSE) · © 2026 Nori Contributors.

<div align="center">
  <sub>Сделано с фокусом на скорость, чистоту интерфейса и уважение к пользователям.</sub>
</div>
