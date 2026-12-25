#!/usr/bin/env python3
"""Upload a rendered screenshot set to one App Store version, every language.

    python3 marketing/upload_screenshots.py --version 1.12.1 \
        --dir marketing/screenshots/v5 --key-id ABC123 --issuer-id <uuid> \
        --key ~/.appstoreconnect/private_keys/AuthKey_ABC123.p8 [--dry-run]

`--dir` holds one folder per app language (`en`, `pt-BR`, `zh-Hans`, ...),
as build_screenshots_v5.py writes them. Each App Store localization on the
version takes the folder of its language: `en-US`, `en-GB` and `en-AU` take
`en`, `es-MX` takes `es`, and a localization with no folder is left alone.
The set it fills is replaced: its screenshots are deleted first, then the
folder's PNGs are uploaded in name order.

The key needs the App Manager role. It is read from disk and never printed.
Nothing here submits the version for review.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import jwt  # PyJWT, with `cryptography` for ES256

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "eu.snapworth.app"
# 1320×2868, the 6.9-inch iPhone. The API still names that slot 6.7-inch.
DISPLAY_TYPE = "APP_IPHONE_67"
SIZE = (1320, 2868)

# App Store locale codes whose folder is not the code's own name or its language.
FOLDER_FOR = {"zh-Hans": "zh-Hans", "pt-BR": "pt-BR", "pt-PT": "pt-PT"}


class Client:
    def __init__(self, key_id: str, issuer_id: str, key: bytes):
        self.key_id, self.issuer_id, self.key = key_id, issuer_id, key
        self._token, self._expires = "", 0.0

    def token(self) -> str:
        now = time.time()
        if now > self._expires - 60:
            self._expires = now + 15 * 60
            self._token = jwt.encode(
                {"iss": self.issuer_id, "iat": int(now), "exp": int(self._expires),
                 "aud": "appstoreconnect-v1"},
                self.key, algorithm="ES256",
                headers={"kid": self.key_id, "typ": "JWT"})
        return self._token

    def call(self, method: str, path: str, body: dict | None = None) -> dict:
        url = path if path.startswith("http") else API + path
        data = json.dumps(body).encode() if body is not None else None
        for attempt in range(4):
            req = urllib.request.Request(url, data=data, method=method, headers={
                "Authorization": f"Bearer {self.token()}",
                "Content-Type": "application/json"})
            try:
                with urllib.request.urlopen(req, timeout=60) as r:
                    raw = r.read()
                    return json.loads(raw) if raw else {}
            except urllib.error.HTTPError as e:
                detail = e.read().decode(errors="replace")
                if e.code in (429, 500, 502, 503, 504) and attempt < 3:
                    time.sleep(2 ** attempt * 3)
                    continue
                raise SystemExit(f"{method} {path} -> HTTP {e.code}\n{detail}") from None
            except urllib.error.URLError:
                if attempt < 3:
                    time.sleep(2 ** attempt * 3)
                    continue
                raise
        raise AssertionError("unreachable")

    def all(self, path: str) -> list[dict]:
        out, url = [], path + ("&" if "?" in path else "?") + "limit=200"
        while url:
            page = self.call("GET", url)
            out += page.get("data", [])
            url = page.get("links", {}).get("next")
        return out


def folder_for(locale: str, root: Path) -> Path | None:
    for name in (FOLDER_FOR.get(locale), locale, locale.split("-")[0]):
        if name and (root / name).is_dir():
            return root / name
    return None


def png_size(path: Path) -> tuple[int, int]:
    head = path.read_bytes()[:24]
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit(f"{path} is not a PNG")
    return int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")


def upload(c: Client, set_id: str, path: Path) -> str:
    blob = path.read_bytes()
    shot = c.call("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots",
        "attributes": {"fileName": path.name, "fileSize": len(blob)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    for op in shot["attributes"]["uploadOperations"]:
        part = blob[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        with urllib.request.urlopen(req, timeout=120):
            pass
    c.call("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {
        "type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()}}})
    return shot["id"]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--version", required=True)
    ap.add_argument("--dir", required=True, type=Path)
    ap.add_argument("--key-id", required=True)
    ap.add_argument("--issuer-id", required=True)
    ap.add_argument("--key", required=True, type=Path)
    ap.add_argument("--only", action="append", default=[], help="App Store locale code; repeatable")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()

    root = a.dir.expanduser()
    c = Client(a.key_id, a.issuer_id, a.key.expanduser().read_bytes())

    apps = c.call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")["data"]
    if not apps:
        raise SystemExit(f"No app with bundle id {BUNDLE_ID} on this key's team")
    versions = c.call("GET", f"/v1/apps/{apps[0]['id']}/appStoreVersions"
                             f"?filter[versionString]={a.version}&filter[platform]=IOS")["data"]
    if not versions:
        raise SystemExit(f"Version {a.version} does not exist in App Store Connect yet")
    v = versions[0]
    state = v["attributes"].get("appVersionState") or v["attributes"].get("appStoreState")
    print(f"{a.version}: {state}")

    plan = []
    for loc in c.all(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
        code = loc["attributes"]["locale"]
        if a.only and code not in a.only:
            continue
        folder = folder_for(code, root)
        files = sorted(folder.glob("*.png")) if folder else []
        if not files:
            print(f"  {code:8} no folder, left as it is")
            continue
        for f in files:
            if png_size(f) != SIZE:
                raise SystemExit(f"{f} is {png_size(f)}, not {SIZE}")
        plan.append((loc, code, files))
        print(f"  {code:8} <- {folder.name}/ ({len(files)} files)")
    if not plan:
        raise SystemExit("No localization on the version has a folder of screenshots")
    if a.dry_run:
        return 0

    pending: dict[str, str] = {}
    for loc, code, files in plan:
        sets = c.all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")
        s = next((x for x in sets if x["attributes"]["screenshotDisplayType"] == DISPLAY_TYPE), None)
        if s is None:
            s = c.call("POST", "/v1/appScreenshotSets", {"data": {
                "type": "appScreenshotSets",
                "attributes": {"screenshotDisplayType": DISPLAY_TYPE},
                "relationships": {"appStoreVersionLocalization": {"data": {
                    "type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
        for old in c.all(f"/v1/appScreenshotSets/{s['id']}/appScreenshots"):
            c.call("DELETE", f"/v1/appScreenshots/{old['id']}")
        ids = []
        for f in files:
            ids.append(upload(c, s["id"], f))
            pending[ids[-1]] = f"{code}/{f.name}"
        c.call("PATCH", f"/v1/appScreenshotSets/{s['id']}/relationships/appScreenshots",
               {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
        print(f"  {code:8} uploaded {len(ids)}")

    # Apple processes each file after the upload; wait for its verdict.
    deadline = time.time() + 15 * 60
    failed = []
    while pending and time.time() < deadline:
        time.sleep(10)
        for sid, name in list(pending.items()):
            st = c.call("GET", f"/v1/appScreenshots/{sid}")["data"]["attributes"]["assetDeliveryState"]
            if st["state"] == "COMPLETE":
                del pending[sid]
            elif st["state"] == "FAILED":
                failed.append(f"{name}: {st.get('errors')}")
                del pending[sid]
    for line in failed:
        print("FAILED", line)
    for name in pending.values():
        print("STILL PROCESSING", name)
    print("done" if not failed and not pending else "finished with problems")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
