#!/usr/bin/env python3
"""App Store Connect API helper (stdlib only; ES256 signing via openssl CLI)."""
import base64, json, os, subprocess, sys, tempfile, time
import urllib.request, urllib.error

KEY_ID = "927A223PAT"
ISSUER = "bf626dbd-020d-4e1c-a41e-abd8c1685e55"
P8 = os.path.expanduser("~/asc-keys/AuthKey_927A223PAT.p8")
BASE = "https://api.appstoreconnect.apple.com"

def b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()

def der_to_raw(sig):
    assert sig[0] == 0x30
    i = 2
    if sig[1] & 0x80:
        i = 2 + (sig[1] & 0x7F)
    assert sig[i] == 0x02
    rl = sig[i + 1]
    r = sig[i + 2:i + 2 + rl].lstrip(b"\x00").rjust(32, b"\x00")
    j = i + 2 + rl
    assert sig[j] == 0x02
    sl = sig[j + 1]
    s = sig[j + 2:j + 2 + sl].lstrip(b"\x00").rjust(32, b"\x00")
    return r + s

def make_jwt():
    now = int(time.time())
    header = {"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}
    payload = {"iss": ISSUER, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"}
    msg = (b64u(json.dumps(header, separators=(",", ":")).encode()) + "." +
           b64u(json.dumps(payload, separators=(",", ":")).encode()))
    with tempfile.NamedTemporaryFile(delete=False) as f:
        f.write(msg.encode())
        path = f.name
    try:
        der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", P8, path],
                             capture_output=True, check=True).stdout
    finally:
        os.unlink(path)
    return msg + "." + b64u(der_to_raw(der))

def main():
    method, path = sys.argv[1], sys.argv[2]
    body = None
    if len(sys.argv) > 3 and sys.argv[3] != "-":
        with open(sys.argv[3], "rb") as f:
            body = f.read()
    req = urllib.request.Request(BASE + path, data=body, method=method)
    req.add_header("Authorization", "Bearer " + make_jwt())
    if body:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req) as r:
            sys.stdout.write(r.read().decode())
    except urllib.error.HTTPError as e:
        sys.stdout.write(e.read().decode())
        sys.exit(3)

if __name__ == "__main__":
    main()
