#!/usr/bin/env python3
"""
Nori Updates & Push Server (Self-Hosted OTA + Optional FCM v1)
MIT License — Copyright (c) 2026 Nori Contributors

Public read-only endpoints (expose ONLY these through nginx/Cloudflare):
  GET  /health
  GET  /nori/latest
  GET  /api/announcements
  GET  /dl/<filename.apk>

Admin endpoints (keep strictly LAN-only or behind Basic Auth/VPN!):
  GET  /admin
  GET  /admin/api/status
  POST /admin/api/release
  POST /admin/api/push
  DELETE /admin/api/announcements/<id>
"""
import base64
import datetime
import hashlib
import json
import mimetypes
import os
import re
import subprocess
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

BASE_DIR = Path(os.environ.get("NORI_DATA_DIR", "/opt/nori-updates/data"))
APKS_DIR = BASE_DIR / "apks"
RELEASE_FILE = BASE_DIR / "nori-release.json"
ANNOUNCE_FILE = BASE_DIR / "announcements.json"
FCM_SA_FILE = Path(os.environ.get("NORI_FCM_SA", str(BASE_DIR / "fcm-service-account.json")))
FCM_TOPIC = os.environ.get("NORI_FCM_TOPIC", "nori_all")
ADMIN_HTML = Path(__file__).with_name("admin.html")
BIND_HOST = os.environ.get("NORI_BIND", "127.0.0.1")
BIND_PORT = int(os.environ.get("NORI_PORT", "8117"))

for d in (BASE_DIR, APKS_DIR):
    d.mkdir(parents=True, exist_ok=True)


def load_json(path: Path, default):
    if path.exists():
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception:
            pass
    return default


def save_json(path: Path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8")


def fcm_configured() -> dict:
    if not FCM_SA_FILE.exists():
        return {"enabled": False, "project_id": ""}
    try:
        sa = json.loads(FCM_SA_FILE.read_text(encoding="utf-8"))
        return {
            "enabled": bool(sa.get("private_key") and sa.get("client_email") and sa.get("project_id")),
            "project_id": sa.get("project_id", ""),
        }
    except Exception:
        return {"enabled": False, "project_id": ""}


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _get_fcm_access_token(sa: dict) -> str:
    """Signs an RS256 JWT via system openssl (zero heavy Python crypto dependencies)."""
    now = int(datetime.datetime.now(datetime.timezone.utc).timestamp())
    header = _b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claims = _b64url(
        json.dumps(
            {
                "iss": sa["client_email"],
                "scope": "https://www.googleapis.com/auth/firebase.messaging",
                "aud": "https://oauth2.googleapis.com/token",
                "iat": now,
                "exp": now + 3600,
            }
        ).encode()
    )
    signing_input = f"{header}.{claims}".encode("ascii")
    with tempfile.NamedTemporaryFile("w", delete=False) as kf:
        kf.write(sa["private_key"])
        key_path = kf.name
    try:
        os.chmod(key_path, 0o600)
        sig = subprocess.check_output(
            ["openssl", "dgst", "-sha256", "-sign", key_path],
            input=signing_input,
        )
    finally:
        try:
            os.remove(key_path)
        except OSError:
            pass
    assertion = f"{header}.{claims}.{_b64url(sig)}"
    body = urllib.parse.urlencode(
        {"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": assertion}
    ).encode()
    req = urllib.request.Request(
        "https://oauth2.googleapis.com/token",
        data=body,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=12) as resp:
        return json.loads(resp.read().decode())["access_token"]


def send_fcm_topic(title: str, body: str, ann_id: str) -> dict:
    if not FCM_SA_FILE.exists():
        return {"sent": False, "reason": "fcm-service-account.json not found"}
    sa = json.loads(FCM_SA_FILE.read_text(encoding="utf-8"))
    token = _get_fcm_access_token(sa)
    project_id = sa["project_id"]
    payload = {
        "message": {
            "topic": FCM_TOPIC,
            "notification": {"title": title, "body": body},
            "data": {"id": ann_id, "title": title, "body": body},
            "android": {
                "priority": "HIGH",
                "ttl": "86400s",
                "notification": {
                    "channel_id": "flozvpn_announcements",
                    "default_sound": True,
                    "visibility": "PUBLIC",
                    "tag": ann_id,
                },
            },
        }
    }
    req = urllib.request.Request(
        f"https://fcm.googleapis.com/v1/projects/{project_id}/messages:send",
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=12) as resp:
        return {"sent": True, "status": resp.status, "response": json.loads(resp.read().decode())}


class NoriHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def _send_json(self, code: int, data):
        raw = json.dumps(data, ensure_ascii=False, indent=2).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(raw)

    def _read_json(self) -> dict:
        length = int(self.headers.get("Content-Length", "0"))
        if length <= 0 or length > 2_000_000:
            return {}
        return json.loads(self.rfile.read(length).decode("utf-8"))

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path == "/health":
            return self._send_json(200, {"ok": True, "service": "nori-updates"})

        if path in ("/nori/latest", "/api/latest"):
            rel = load_json(
                RELEASE_FILE,
                {
                    "enabled": False,
                    "version": "1.0.0",
                    "versionCode": 1,
                    "title": "Nori 1.0.0",
                    "download_url": "",
                    "sha256": "",
                    "notes": [],
                },
            )
            return self._send_json(200, rel)

        if path == "/api/announcements":
            items = load_json(ANNOUNCE_FILE, [])
            return self._send_json(200, {"items": items[:30]})

        if path.startswith("/dl/"):
            name = os.path.basename(path[4:])
            if not re.fullmatch(r"[A-Za-z0-9._-]+\.apk", name):
                return self._send_json(400, {"error": "invalid apk name"})
            fp = APKS_DIR / name
            if not fp.exists():
                return self._send_json(404, {"error": "not found"})
            self.send_response(200)
            self.send_header("Content-Type", mimetypes.guess_type(name)[0] or "application/vnd.android.package-archive")
            self.send_header("Content-Length", str(fp.stat().st_size))
            self.send_header("Content-Disposition", f'attachment; filename="{name}"')
            self.end_headers()
            if self.command != "HEAD":
                with fp.open("rb") as f:
                    while True:
                        chunk = f.read(65536)
                        if not chunk:
                            break
                        self.wfile.write(chunk)
            return

        if path in ("/", "/admin", "/admin/"):
            html = ADMIN_HTML.read_bytes() if ADMIN_HTML.exists() else b"<h1>Nori Admin</h1>"
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(html)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(html)
            return

        if path == "/admin/api/status":
            apks = []
            for p in sorted(APKS_DIR.glob("*.apk"), reverse=True):
                h = hashlib.sha256(p.read_bytes()).hexdigest()
                apks.append({"name": p.name, "sizeBytes": p.stat().st_size, "sha256": h})
            return self._send_json(
                200,
                {
                    "release": load_json(RELEASE_FILE, {}),
                    "announcements": load_json(ANNOUNCE_FILE, [])[:30],
                    "apks": apks,
                    "fcm": fcm_configured(),
                },
            )

        return self._send_json(404, {"error": "not found"})

    def do_POST(self):
        path = urllib.parse.urlparse(self.path).path
        if path == "/admin/api/release":
            data = self._read_json()
            if not data.get("version") or not data.get("versionCode"):
                return self._send_json(400, {"error": "version and versionCode required"})
            data["publishedAt"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
            save_json(RELEASE_FILE, data)
            return self._send_json(200, {"ok": True, "release": data})

        if path == "/admin/api/push":
            data = self._read_json()
            title = str(data.get("title") or "Nori").strip()
            body = str(data.get("body") or "").strip()
            if not body:
                return self._send_json(400, {"error": "body is required"})
            ann_id = f"nori_{int(datetime.datetime.now(datetime.timezone.utc).timestamp())}"
            item = {
                "id": ann_id,
                "title": title,
                "body": body,
                "severity": str(data.get("severity") or "info"),
                "createdAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            }
            items = load_json(ANNOUNCE_FILE, [])
            items.insert(0, item)
            save_json(ANNOUNCE_FILE, items[:50])
            fcm_res = {"sent": False, "reason": "skipped"}
            if data.get("sendFcm", True):
                try:
                    fcm_res = send_fcm_topic(title, body, ann_id)
                except Exception as exc:
                    fcm_res = {"sent": False, "error": str(exc)}
            return self._send_json(200, {"ok": True, "item": item, "fcm": fcm_res})

        return self._send_json(404, {"error": "not found"})

    def do_DELETE(self):
        path = urllib.parse.urlparse(self.path).path
        if path.startswith("/admin/api/announcements/"):
            target_id = path.split("/")[-1]
            items = [x for x in load_json(ANNOUNCE_FILE, []) if x.get("id") != target_id]
            save_json(ANNOUNCE_FILE, items)
            return self._send_json(200, {"ok": True})
        return self._send_json(404, {"error": "not found"})


if __name__ == "__main__":
    print(f"Nori Updates server listening on http://{BIND_HOST}:{BIND_PORT}")
    ThreadingHTTPServer((BIND_HOST, BIND_PORT), NoriHandler).serve_forever()
