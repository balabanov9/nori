#!/usr/bin/env python3
"""CLI utility to create and inspect `nori://crypt1/...` links for Nori VPN.

Format (wire-compatible with Dart `lib/services/nori_crypto_link.dart`):
  nori://crypt1/<base64url_nopad(version[1] || salt[16] || nonce[12] || ct || tag[16])>[#label]

Crypto:
  - KDF: PBKDF2-HMAC-SHA256, 200 000 iterations, 256-bit key
  - Cipher: AES-256-GCM
  - AAD: b"nori:crypt1:" + bytes([version]) + salt + nonce

Dependencies:
  pip install cryptography
"""

from __future__ import annotations

import argparse
import base64
import getpass
import json
import os
import sys
import urllib.parse

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

VERSION = 1
ITERATIONS = 200_000
SALT_LEN = 16
NONCE_LEN = 12
TAG_LEN = 16
AAD_PREFIX = b"nori:crypt1:"
SCHEME_PREFIX = "nori://crypt1/"
ALLOWED_CONFIG_PREFIXES = (
    "vless://",
    "hy2://",
    "hysteria2://",
    "trojan://",
    "vmess://",
    "ss://",
)


def _derive_key(password: str, salt: bytes, iterations: int = ITERATIONS) -> bytes:
    kdf = PBKDF2HMAC(
        algorithm=hashes.SHA256(),
        length=32,
        salt=salt,
        iterations=iterations,
    )
    return kdf.derive(password.encode("utf-8"))


def _build_aad(version: int, salt: bytes, nonce: bytes) -> bytes:
    return AAD_PREFIX + bytes([version]) + salt + nonce


def _detect_type(content: str) -> str:
    low = content.strip().lower()
    if low.startswith("https://") or low.startswith("http://"):
        return "sub"
    lines = [ln.strip() for ln in content.splitlines() if ln.strip() and not ln.strip().startswith("#")]
    if lines and all(ln.lower().startswith(ALLOWED_CONFIG_PREFIXES) for ln in lines):
        return "cfg"
    raise ValueError("Unsupported content: expected https:// URL or vless/hy2/trojan/vmess/ss URI.")


def encrypt_link(content: str, password: str, name: str | None = None, label: str | None = None) -> str:
    if not password:
        raise ValueError("Password cannot be empty")
    clean = content.strip()
    kind = _detect_type(clean)
    payload: dict[str, object] = {"v": VERSION, "t": kind, "u": clean}
    if name and name.strip():
        payload["n"] = name.strip()
    plaintext = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")

    salt = os.urandom(SALT_LEN)
    nonce = os.urandom(NONCE_LEN)
    key = _derive_key(password, salt)
    aad = _build_aad(VERSION, salt, nonce)
    ct_and_tag = AESGCM(key).encrypt(nonce, plaintext, aad)

    blob = bytes([VERSION]) + salt + nonce + ct_and_tag
    token = base64.urlsafe_b64encode(blob).rstrip(b"=").decode("ascii")
    uri = f"{SCHEME_PREFIX}{token}"
    if label and label.strip():
        uri += "#" + urllib.parse.quote(label.strip(), safe="")
    return uri


def decrypt_link(uri: str, password: str) -> dict[str, object]:
    raw = uri.strip()
    if not raw.lower().startswith(SCHEME_PREFIX):
        raise ValueError("URI must start with nori://crypt1/")
    body = raw.split("#", 1)[0]
    token = body[len(SCHEME_PREFIX) :].split("?", 1)[0].strip()
    padded = token + ("=" * ((4 - len(token) % 4) % 4))
    blob = base64.urlsafe_b64decode(padded)

    if len(blob) < 1 + SALT_LEN + NONCE_LEN + TAG_LEN + 1:
        raise ValueError("Encrypted link is truncated or corrupted.")
    ver = blob[0]
    if ver != VERSION:
        raise ValueError(f"Unsupported version: {ver}")

    salt = blob[1 : 1 + SALT_LEN]
    nonce = blob[1 + SALT_LEN : 1 + SALT_LEN + NONCE_LEN]
    ct_and_tag = blob[1 + SALT_LEN + NONCE_LEN :]
    key = _derive_key(password, salt)
    aad = _build_aad(ver, salt, nonce)
    plaintext = AESGCM(key).decrypt(nonce, ct_and_tag, aad)
    return json.loads(plaintext.decode("utf-8"))


def _read_password(arg_password: str | None, prompt: str) -> str:
    if arg_password is not None:
        return arg_password
    if sys.stdin.isatty():
        return getpass.getpass(prompt)
    return sys.stdin.readline().rstrip("\r\n")


def main() -> int:
    parser = argparse.ArgumentParser(description="Encrypt/decrypt nori://crypt1/... links.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    enc = sub.add_parser("encrypt", help="Encrypt subscription URL or config URI")
    enc.add_argument("content", help="https:// subscription URL or single VPN config URI")
    enc.add_argument("-p", "--password", help="Encryption password (prompted if omitted)")
    enc.add_argument("-n", "--name", help="Optional display name inside encrypted payload")
    enc.add_argument("-l", "--label", help="Optional unencrypted #label fragment")

    dec = sub.add_parser("decrypt", help="Decrypt nori://crypt1/... link")
    dec.add_argument("uri", help="nori://crypt1/... link")
    dec.add_argument("-p", "--password", help="Decryption password (prompted if omitted)")

    args = parser.parse_args()
    if args.cmd == "encrypt":
        pwd = _read_password(args.password, "Password: ")
        if not pwd:
            print("Error: password cannot be empty", file=sys.stderr)
            return 1
        print(encrypt_link(args.content, pwd, name=args.name, label=args.label))
        return 0

    if args.cmd == "decrypt":
        pwd = _read_password(args.password, "Password: ")
        if not pwd:
            print("Error: password cannot be empty", file=sys.stderr)
            return 1
        data = decrypt_link(args.uri, pwd)
        print(json.dumps(data, ensure_ascii=False, indent=2))
        return 0

    return 1


if __name__ == "__main__":
    from cryptography.exceptions import InvalidTag
    try:
        raise SystemExit(main())
    except (ValueError, InvalidTag):
        sys.exit("Invalid input, damaged link or incorrect password.")
