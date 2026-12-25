# Nori — Инструкция по сборке (Android / Web / iOS)

## 1. Требования к окружению
- **Flutter SDK** `>= 3.47` (проверено на `3.50.4`, Dart `^3.14.4`)
- **Java JDK** `21` (`JAVA_HOME`)
- **Android SDK**: `compileSdk 36`, `targetSdk 36`, `minSdk 24`, **NDK `28.2.13676358`**
- Нативные библиотеки в `android/app/src/main/jniLibs/arm64-v8a/`:
  - `libxray.so` (XTLS/Xray-core v26.12.22+)
  - `libhev-socks5-tunnel.so`
- Geo-файлы в `android/app/src/main/assets/xray/`:
  - `geoip.dat`
  - `geosite.dat`

> **Важно про JNI:** В `android/app/build.gradle.kts` параметр `applicationId = "org.nori.app"` можно менять свободно, а `namespace = "org.flozvpn.flozvpn_app"` остаётся неизменным для совместимости с готовым `libhev-socks5-tunnel.so` (пока вы сами не пересоберёте его из исходников под другой пакет).

## 2. Проверка кода и тесты
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```
Если вы обновляли UI или версию, перегенерируйте golden-скриншоты:
```bash
flutter test --update-goldens
```

## 3. Сборка Android APK (`arm64-v8a`)
```bash
flutter build apk --release --target-platform=android-arm64
```
Готовый файл появится в:
```
build/app/outputs/flutter-apk/app-release.apk
```

### Подпись релизного APK (для публикации)
По умолчанию используется debug-подпись. Для продакшн-сборки создайте `android/key.properties` и свой keystore (оба файла добавлены в `.gitignore` — **не коммитьте их!**).

### Опциональные push-уведомления (FCM)
Проект собирается **без Firebase**. Если вы хотите включить свои FCM-уведомления, положите свой `google-services.json` (для вашего `applicationId`) в `android/app/google-services.json` — Gradle-плагин активируется автоматически.

## 4. Смена ссылки на репозиторий GitHub
Отредактируйте две константы в `lib/services/error_reporter.dart`:
- `FlozAppInfo.githubUrl`
- `FlozAppInfo.docsUrl`

## 5. Включение режима разработчика в приложении
1. Откройте **Опции → О проекте (внизу)**.
2. Нажмите **7 раз** на строку **«Версия»**.
3. В **Опциях** появится раздел **«Режим разработчика»** (ручной импорт ключей, редактор Xray JSON, сброс приветственного окна, копирование обезличенной диагностики и кнопка выключения).

## 6. iPhone с системным VPN

Flutter 3.50.4, Dart 3.14.4, iOS 15+. Сборка требует macOS и Xcode с поддержкой Swift 6.
Проверка на Windows охватывает Dart и структуру проекта. Компиляция расширения и работа
VPN на устройстве требуют отдельной проверки.

### Сборка на Mac

Из корня проекта выполните

```bash
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test test/session_test.dart
flutter build ios --release --no-codesign
test -d build/ios/iphoneos/Runner.app/PlugIns/NoriPacketTunnel.appex
```

Команда без подписи проверяет компиляцию. Для запуска на устройстве откройте
`ios/Runner.xcworkspace`, выберите схему Runner и настройте Signing & Capabilities.

| Target | Предварительный Bundle ID | Capability |
| --- | --- | --- |
| Runner | org.nori.app | Network Extensions → Packet Tunnel |
| NoriPacketTunnel | org.nori.app.PacketTunnel | Network Extensions → Packet Tunnel |

Оба идентификатора регистрируются в одной команде Apple Developer. У каждого должен быть
свой профиль подписи с разрешением packet-tunnel-provider. Если меняете идентификатор
приложения, сохраните суффикс `.PacketTunnel` для расширения во всех конфигурациях.
Секреты подписи в репозиторий не добавляйте.

### Как устроено подключение

Flutter генерирует JSON Xray, адаптирует маршруты DNS и вызывает метод startVpn.
Runner передаёт конфигурацию через NETunnelProviderSession при запуске. Ключи сервера
не записываются в системный профиль. Начинайте подключение из Nori. При первом запуске
подтвердите установку профиля iOS. Повторный запуск только из настроек iOS без
переданной конфигурации не поддерживается.

Расширение использует [MXray](https://github.com/themoein100/MXray/tree/6012bd117607db02f215288703cae907859bdf67)
через Swift Package Manager. Версия LibXray из этого пакета — v1.1.8.
Файлы geoip.dat и geosite.dat включаются в расширение из android/app/src/main/assets/xray.
Временный JSON ядра удаляется после попытки запуска. Для своего JSON учитывайте, что
MXray заменяет входящие подключения одним TUN с тегом in_proxy. Маршруты с привязкой
к старым тегам надо адаптировать. На iOS подбор сервера использует TCP-задержку.
Список исключений по приложениям и установка APK доступны только на Android.

### Приёмка на iPhone

1. Установите подписанное приложение, импортируйте тестовую подписку и запомните внешний IP.
2. Отклоните запрос VPN. Проверьте возврат в отключённое состояние и повторите с разрешением.
3. Проверьте статус VPN в iOS, внешний IPv4 и IPv6, DNS, правила прямого доступа и блокировки.
4. Проверьте смену сервера, Wi-Fi и мобильной сети, блокировку экрана и возврат в приложение.
5. Отключите VPN из настроек iOS и убедитесь, что таймер в Nori остановился.
6. Проверьте ошибочную конфигурацию, удаление активного сервера и повторное подключение.

## crypt2

A build without a release key supports device-bound links and can create portable links for official clients. Opening portable links requires a matching X25519 private key. Use a private JSON file outside the repository containing `NORI_CRYPT2_KEY` (base64 of the raw 32-byte key) and pass `--dart-define-from-file=/path/to/private.json` to Flutter build and release tests. Never commit this file. For an independent distribution replace both public constants in Dart and Python and configure the matching Actions secret. A compiled client contains the portable key. Device-bound links use independent device keys.
