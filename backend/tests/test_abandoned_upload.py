"""A phone that hangs up mid-scan, against the real server.

uvicorn pauses a connection while more than 64 KB of its upload is waiting to
be read, and a paused connection does not report a close. `/scan`'s "client
gone" refund therefore missed photos of ordinary size.
`test_request_pipeline.py` drives the app without a server, so it cannot see
this one.
"""

from __future__ import annotations

import http.client
import io
import json
import os
import socket
import subprocess
import sys
import threading
import time

import httpx
import pytest
from PIL import Image

from tests.images import VALID_JPEG
from tests.test_graceful_shutdown import BACKEND, _free_port, _get, _wait_for

pytestmark = pytest.mark.skipif(sys.platform == "win32", reason="POSIX sockets")

APP = '''
import asyncio
import json
import time

import dotenv

dotenv.load_dotenv = lambda *args, **kwargs: False   # never a developer's .env

import main  # noqa: E402
from main import app  # noqa: E402
from security import auth  # noqa: E402


async def model(*args, **kwargs):
    print("model called", flush=True)
    await asyncio.sleep(1.5)
    return json.dumps({
        "item_name": "Vintage jacket", "brand": "Unknown", "category": "clothing",
        "condition": "good", "est_value_low_usd": 45.0, "est_value_high_usd": 80.0,
    }), {}

main._generate_with_retry = model


@app.get("/__test/used/{device}")
async def used(device: str) -> int:
    return (await auth.deps.quota.status(f"legacy:{device}", False)).used


@app.get("/__test/stall")
async def stall() -> None:
    print("stalled", flush=True)
    time.sleep(1)   # the whole event loop, on purpose
'''


GONE = "client gone before the result"
#: More than uvicorn holds before it pauses a connection, less than one read.
LAST_PIECE = 100_000


def _photo() -> bytes:
    buf = io.BytesIO()
    Image.effect_noise((900, 900), 80).convert("RGB").save(buf, "JPEG")
    assert buf.tell() > 200_000
    return buf.getvalue()


@pytest.fixture(scope="module")
def server(tmp_path_factory):
    tmp = tmp_path_factory.mktemp("abandoned")
    (tmp / "goneapp.py").write_text(APP)
    port = _free_port()
    env = {"PATH": os.environ.get("PATH", ""), "HOME": str(tmp),
           "PYTHONPATH": os.pathsep.join([str(tmp), str(BACKEND)]),
           "PYTHONUNBUFFERED": "1", "PYTHONDONTWRITEBYTECODE": "1",
           "GEMINI_API_KEY": "ci-placeholder-not-real"}
    log = tmp / "server.log"
    with open(log, "wb") as sink:
        proc = subprocess.Popen(
            [sys.executable, "-m", "uvicorn", "goneapp:app",
             "--host", "127.0.0.1", "--port", str(port)],
            cwd=BACKEND, env=env, stdout=sink, stderr=subprocess.STDOUT)

    def live() -> bool:
        assert proc.poll() is None, log.read_text()[-4000:]
        try:
            return _get(port, "/health/live", timeout=1)[0] == 200
        except OSError:
            return False
    try:
        _wait_for(live, 60, "the server to serve /health/live")
        yield port, log
    finally:
        proc.kill()
        proc.wait(timeout=10)


def _used(port: int, device: str) -> int:
    return json.loads(_get(port, f"/__test/used/{device}", timeout=5)[1])


def _upload(port: int, device: str, photo: bytes) -> bytes:
    """The whole request, as one write."""
    request = httpx.Request("POST", f"http://127.0.0.1:{port}/scan",
                            files={"file": ("a.jpg", photo, "image/jpeg")},
                            headers={"x-device-id": device})
    body = request.read()
    head = "".join(f"{k}: {v}\r\n" for k, v in request.headers.items())
    return b"POST /scan HTTP/1.1\r\n" + head.encode() + b"\r\n" + body


@pytest.mark.parametrize("photo", [lambda: VALID_JPEG, _photo], ids=["small", "ordinary"])
def test_a_scan_nobody_is_waiting_for_is_not_charged(server, photo, request):
    port, log = server
    devices = [f"gone-{request.node.callspec.id}-{n}" for n in range(3)]
    payload = photo()
    log_start = len(log.read_text())

    def count(needle: str) -> int:
        return log.read_text()[log_start:].count(needle)

    # The last piece is sent while the server is busy, so that it reads it in
    # one go: over 64 KB for the ordinary photo, which is what pauses the
    # connection. Left to timing, some runs would never pause it.
    pending = []
    for device in devices:
        upload = _upload(port, device, payload)
        sock = socket.create_connection(("127.0.0.1", port), timeout=10)
        sock.sendall(upload[:-LAST_PIECE])
        pending.append((sock, upload[-LAST_PIECE:]))
    time.sleep(0.3)
    stall = threading.Thread(target=_get, args=(port, "/__test/stall", 10))
    stall.start()
    _wait_for(lambda: count("stalled") == 1, 5, "the server to stall")
    for sock, last in pending:
        sock.sendall(last)
    stall.join()
    _wait_for(lambda: count("model called") == len(devices),
              20, "the scans to reach the model")
    assert [_used(port, device) for device in devices] == [1] * len(devices)
    for sock, _ in pending:
        sock.close()
    # The refund, not a failed scan's: the line only this path writes.
    _wait_for(lambda: count(GONE) == len(devices), 10,
              "every abandoned scan to be noticed")
    assert [_used(port, device) for device in devices] == [0] * len(devices)


def test_a_scan_someone_waits_for_is_charged(server):
    port, _ = server
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=20)
    request = httpx.Request("POST", "http://127.0.0.1/scan",
                            files={"file": ("a.jpg", _photo(), "image/jpeg")})
    conn.request("POST", "/scan", body=request.read(), headers={
        "content-type": request.headers["content-type"], "x-device-id": "stays"})
    response = conn.getresponse()
    assert response.status == 200, response.read()
    conn.close()
    assert _used(port, "stays") == 1
