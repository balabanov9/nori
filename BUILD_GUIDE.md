# Nori — Инструкция по сборке (Android / Web)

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
flutter build apk --release --target-platform=android-arm64 --build-name=1.0.0 --build-number=1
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
