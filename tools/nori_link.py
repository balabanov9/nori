#!/usr/bin/env python3
"""Create Nori crypt2 links locally. Requires Python 3 and cryptography."""
import argparse
import base64
import json
import os
import sys
from urllib.parse import urlsplit

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

PUBLIC = "SDRvYQltC+N1HwaSZnmRgOZPfx/8WP0T0I/8qb76FVU="
PREFIX = "nori://crypt2/"


def encrypt_link(content, name="", recipient=None):
    """Omit recipient for a portable link or pass the recipient's N2- code."""
    value = content.strip()
    if not value or len(value) > 32000 or len(value.splitlines()) != 1:
        raise ValueError("Expected one URL or VPN key")
    url = urlsplit(value)
    if url.scheme not in ("https", "http", "vless", "vmess", "trojan", "ss", "hy2", "hysteria2") or not url.netloc:
        raise ValueError("Unsupported URL")
    if len(name) > 64 or len(name.splitlines()) > 1:
        raise ValueError("Invalid name")
    public = base64.b64decode(PUBLIC)
    if recipient is not None:
        code = recipient.strip()
        if not code.startswith("N2-") or len(code) != 46:
            raise ValueError("Invalid N2- recipient code")
        public = base64.b64decode(code[3:] + "=", altchars=b"-_", validate=True)
    ephemeral = X25519PrivateKey.generate()
    header = bytes([2, int(recipient is not None)]) + ephemeral.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw)
    shared = ephemeral.exchange(X25519PublicKey.from_public_bytes(public))
    key = HKDF(algorithm=hashes.SHA256(), length=32, salt=header, info=PREFIX.encode()).derive(shared)
    nonce = os.urandom(12)
    plain = json.dumps({"u": value, "n": name.strip()}, ensure_ascii=False).encode()
    blob = header + nonce + AESGCM(key).encrypt(nonce, plain, header)
    return PREFIX + base64.urlsafe_b64encode(blob).rstrip(b"=").decode()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["encrypt"])
    parser.add_argument("content", nargs="?", help="Reads from standard input if omitted")
    parser.add_argument("-n", "--name", default="")
    parser.add_argument("--recipient")
    args = parser.parse_args()
    try:
        print(encrypt_link(args.content or sys.stdin.readline(), args.name, args.recipient))
    except ValueError:
        sys.exit("Invalid VPN key, URL, display name or N2- code")
