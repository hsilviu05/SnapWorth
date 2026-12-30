"""What an error report to Sentry carries, checked on a real event.

The SDK's defaults collect request bodies, headers, the client IP and frame
variables. `ops/errortracking.py` turns them off, and these tests send a
request built to leak each of them through a real FastAPI app with the real
SDK, then read the envelope the SDK would have posted.

The end-to-end case runs in a subprocess: starting the SDK patches Starlette
and `logging` for the life of the process, which must not leak into the rest
of the suite.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import textwrap
from pathlib import Path

from ops import errortracking

BACKEND = Path(__file__).resolve().parent.parent

TOKEN = "Bearer sw1.abcdefghijklmnopqrstuvwxyz0123456789"
DEVICE_ID = "device-7f3a9c2e-should-not-leave"
PHOTO_MARKER = "PHOTOBYTES-should-not-leave"
LOCAL_SECRET = "local-variable-should-not-leave"
QUERY_SECRET = "query-should-not-leave"
CLIENT_IP = "203.0.113.77"
KEY_ID = "a" * 64

_CHILD = textwrap.dedent(f"""
    import json, logging, sys
    import sentry_sdk
    from sentry_sdk.transport import Transport

    sent = []

    class Capture(Transport):
        def capture_envelope(self, envelope):
            for item in envelope.items:
                if item.type == "event":
                    sent.append(item.payload.json)

    _real_init = sentry_sdk.init
    def _init(*a, **kw):
        kw["transport"] = Capture
        return _real_init(*a, **kw)
    sentry_sdk.init = _init

    from ops import errortracking
    assert errortracking.init_from_env(
        {{"SENTRY_DSN": "https://public@o0.ingest.de.sentry.io/0"}},
        release="abc123", environment="test")

    from fastapi import FastAPI, Request
    from fastapi.testclient import TestClient

    app = FastAPI()
    log = logging.getLogger("snapworth")

    @app.post("/scan")
    async def scan(request: Request):
        body = await request.body()
        secret = {LOCAL_SECRET!r}
        raise RuntimeError("model failed for key {KEY_ID}")

    @app.post("/logged")
    async def logged(request: Request):
        await request.body()
        log.error("gemini failed after retries: %s", "{TOKEN}")
        return {{"ok": True}}

    client = TestClient(app, raise_server_exceptions=False,
                        client=({CLIENT_IP!r}, 50000))
    headers = {{"Authorization": {TOKEN!r}, "x-device-id": {DEVICE_ID!r},
               "X-Forwarded-For": {CLIENT_IP!r}, "User-Agent": "SnapWorth/52 CFNetwork",
               "Cookie": "session={DEVICE_ID}"}}
    files = {{"file": ("item.jpg", b{PHOTO_MARKER!r}, "image/jpeg")}}
    r1 = client.post("/scan?key={QUERY_SECRET}", headers=headers, files=files)
    r2 = client.post("/logged?key={QUERY_SECRET}", headers=headers,
                     json={{"note": {PHOTO_MARKER!r}}})
    sentry_sdk.flush(2)
    print(json.dumps({{"status": [r1.status_code, r2.status_code], "events": sent}}))
""")


def _run_child() -> dict:
    env = {k: v for k, v in os.environ.items() if not k.startswith("SENTRY_")}
    proc = subprocess.run([sys.executable, "-c", _CHILD], cwd=BACKEND, env=env,
                          capture_output=True, text=True, timeout=60)
    assert proc.returncode == 0, proc.stderr
    return json.loads(proc.stdout.strip().splitlines()[-1])


def test_off_without_a_dsn():
    assert errortracking.init_from_env({}, release=None, environment="test") is False
    assert errortracking.init_from_env({"SENTRY_DSN": "  "}, release=None,
                                       environment="test") is False


def test_a_real_event_carries_no_photo_token_device_ip_or_frame_variable():
    result = _run_child()
    assert result["status"] == [500, 200]
    events = result["events"]
    # One for the unhandled exception, one for the ERROR log line.
    assert len(events) == 2, [e.get("message") or e.get("logentry") for e in events]

    blob = json.dumps(events)
    for leak in (TOKEN, TOKEN.split()[1], DEVICE_ID, PHOTO_MARKER, LOCAL_SECRET,
                 QUERY_SECRET, CLIENT_IP, KEY_ID):
        assert leak not in blob, f"{leak!r} reached the Sentry event"

    crash = next(e for e in events if e.get("exception"))
    assert crash["release"] == "abc123"
    assert crash["environment"] == "test"
    assert "user" not in crash
    request = crash["request"]
    assert set(request) <= {"method", "url", "headers"}
    assert request["url"].endswith("/scan")
    headers = {k.lower(): v for k, v in request["headers"].items()}
    # Kept: what ties a report to a build.
    assert headers["user-agent"] == "SnapWorth/52 CFNetwork"
    for frame in crash["exception"]["values"][-1]["stacktrace"]["frames"]:
        assert "vars" not in frame
    # The message is still useful once redacted.
    assert "<subject-redacted>" in crash["exception"]["values"][-1]["value"]

    logged = next(e for e in events if not e.get("exception"))
    assert logged["level"] == "error"
    assert "gemini failed after retries" in json.dumps(logged)


def test_scrub_event_drops_request_extras_and_user():
    event = {
        "user": {"ip_address": CLIENT_IP},
        "request": {"method": "POST", "url": f"https://api.example/scan?k={QUERY_SECRET}",
                    "data": PHOTO_MARKER, "cookies": {"a": "b"},
                    "env": {"REMOTE_ADDR": CLIENT_IP}, "query_string": QUERY_SECRET,
                    "headers": {"User-Agent": "SnapWorth/52"}},
        "extra": {"error": f"upstream said {TOKEN}"},
    }
    out = errortracking._scrub_event(event)
    assert out is not None
    assert "user" not in out
    assert out["request"] == {"method": "POST", "url": "https://api.example/scan",
                              "headers": {"User-Agent": "SnapWorth/52"}}
    assert out["extra"]["error"] == "upstream said Bearer <redacted>"


def test_scrub_breadcrumb_redacts_a_telegram_url():
    crumb = {"type": "http", "category": "httpx",
             "data": {"url": "https://api.telegram.org/bot123456789:"
                             "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefgh/sendMessage?chat_id=1",
                      "http.query": "chat_id=1"}}
    out = errortracking._scrub_breadcrumb(crumb)
    assert out is not None
    assert out["data"]["url"] == ("https://api.telegram.org/bot<telegram-token-redacted>"
                                  "/sendMessage")
    assert "http.query" not in out["data"]
