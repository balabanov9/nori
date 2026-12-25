# Развёртывание сервера обновлений (OTA) и Push (FCM v1) для Nori

В папке `server/` лежит готовый **self-hosted сервер** на чистом Python 3 (нулевые внешние pip-зависимости, подпись JWT через системный `openssl`) и **Apple-стиль веб-панель** (`admin.html` в цветах **Nori**: Deep Sapphire × Ice Cyan).

> **Безопасность:** **Никогда** не выставляйте `/admin` наружу в интернет! Публично через nginx / Cloudflare должны быть доступны только read-only маршруты: `/health`, `/nori/latest`, `/api/announcements` и `/dl/*.apk`.

---

## 1. Подготовка на сервере (Debian / Ubuntu)
```bash
sudo mkdir -p /opt/nori-updates/data/apks
sudo cp server.py admin.html /opt/nori-updates/
sudo chmod +x /opt/nori-updates/server.py
sudo apt-get install -y python3 openssl nginx
```

### Запуск как systemd-сервис (`/etc/systemd/system/nori-updates.service`)
```ini
[Unit]
Description=Nori Updates & Push Server
After=network.target

[Service]
Type=simple
User=www-data
Environment=NORI_DATA_DIR=/opt/nori-updates/data
Environment=NORI_BIND=127.0.0.1
Environment=NORI_PORT=8117
Environment=NORI_FCM_TOPIC=nori_all
ExecStart=/usr/bin/python3 /opt/nori-updates/server.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
```
```bash
sudo chown -R www-data:www-data /opt/nori-updates
sudo systemctl daemon-reload
sudo systemctl enable --now nori-updates
```

---

## 2. Настройка Nginx (строгий белый список)
Скопируйте `server/nginx-example.conf` в `/etc/nginx/sites-available/nori-updates`, замените `updates.example.com` на свой домен, включите сайт и перезагрузите nginx:
```bash
sudo ln -s /etc/nginx/sites-available/nori-updates /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
```
- **Админ-панель** остаётся только на `127.0.0.1:8117/admin` (или в вашей локальной сети/VPN через отдельный server-блок с `allow 192.168.0.0/16; deny all;`!).
- Для HTTPS подключите **Cloudflare Tunnel** (`cloudflared`) или **Certbot / Let's Encrypt**.

---

## 3. Подключение мгновенных Push-уведомлений (Firebase Cloud Messaging V1)
Если FCM не нужен — пропустите этот шаг: сервер работает и без него (клиент может опрашивать `/api/announcements` напрямую).

1. Откройте [Firebase Console](https://console.firebase.google.com/) → **Create a project** (Analytics можно выключить).
2. Добавьте **Android app** с вашим `applicationId` (по умолчанию `org.nori.app`).
3. Скачайте **`google-services.json`** и положите в проект:
   `android/app/google-services.json` *(файл в `.gitignore` — **не коммитьте его!**)*
   Gradle-плагин `com.google.gms.google-services` активируется автоматически при сборке.
4. В **Project settings → Cloud Messaging** убедитесь, что **Firebase Cloud Messaging API (V1)** включён.
5. В **Project settings → Service accounts → Generate new private key** скачайте JSON-ключ и загрузите **только на сервер**:
   ```bash
   sudo cp firebase-adminsdk.json /opt/nori-updates/data/fcm-service-account.json
   sudo chmod 600 /opt/nori-updates/data/fcm-service-account.json
   sudo chown www-data:www-data /opt/nori-updates/data/fcm-service-account.json
   ```
6. В админ-панели `admin.html` в правом верхнем углу загорится зелёный индикатор **`FCM: <project_id>`**!

---

## 4. Публикация нового релиза Nori
1. Соберите APK:
   ```bash
   flutter build apk --release --target-platform=android-arm64 --build-name=1.0.1 --build-number=2
   ```
2. Скопируйте файл в `/opt/nori-updates/data/apks/nori-v1.0.1.apk`.
3. Откройте панель **`/admin`**, нажмите кнопку **SHA** рядом с новым APK, заполните версию, `versionCode`, ссылку и описание → **«Опубликовать»**.
4. Убедитесь, что в приложении `lib/services/update_service.dart` переменная `defaultEndpoint` указывает на `https://ваш-домен/nori/latest`.
