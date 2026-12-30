"""Free fixes during a free user's first week (1.13, `billing.freefix`).

The half that matters most is the first class: a request without the new
signals — every request 1.12.1 makes — is handled exactly as before. The rest
is what keeps a "fix" from being a free scan: the scan has to be this
subject's, the photo has to be that scan's, there is one per scan, the week
has to be running, and any doubt is the normal, charged path.
"""

from __future__ import annotations

import asyncio
import io
import json
import random
import time
from datetime import datetime, timedelta, timezone
from unittest.mock import AsyncMock, MagicMock, patch

import pytest
from PIL import Image, ImageDraw, ImageFilter

from billing import freefix
from billing import quota as quota_module
from billing.freefix import FreeFixes
from core.cache import CacheUnavailable, InMemoryCache, ResilientCache
from scan import prompts
from security import auth
from tests.conftest import build_deps
from tests.test_ai_pipeline import V2_PAYLOAD, _client, _ip_rate_store, _pro_headers, _rate_store

START = datetime(2026, 12, 30, 12, tzinfo=timezone.utc)


def run(coro):
    return asyncio.run(coro)


# ── Photos ───────────────────────────────────────────────────────────────────

def _scene(seed: int, size=(800, 600)) -> Image.Image:
    r = random.Random(seed)
    img = Image.new("RGB", size, (r.randrange(256),) * 3)
    draw = ImageDraw.Draw(img)
    for _ in range(30):
        x, y = r.randrange(size[0]), r.randrange(size[1])
        draw.ellipse([x, y, x + r.randrange(30, 300), y + r.randrange(30, 300)],
                     fill=tuple(r.randrange(256) for _ in range(3)))
    return img.filter(ImageFilter.GaussianBlur(3))


def _jpeg(img: Image.Image, quality: int = 80) -> bytes:
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=quality)
    return buf.getvalue()


def photo(seed: int = 1) -> bytes:
    """What the app uploads for a scan."""
    return _jpeg(_scene(seed))


def stored_copy(seed: int = 1) -> bytes:
    """What the app uploads for a fix: the My Finds copy (smaller, encoded at
    0.75), decoded and encoded again for upload."""
    uploaded = Image.open(io.BytesIO(photo(seed)))
    kept = _jpeg(uploaded.resize((520, 390), Image.Resampling.LANCZOS), 75)
    return _jpeg(Image.open(io.BytesIO(kept)).convert("RGB"), 80)


LABEL = _jpeg(_scene(99, (300, 300)))


# ── Wiring ───────────────────────────────────────────────────────────────────

@pytest.fixture
def clock(monkeypatch):
    now = {"t": START}
    monkeypatch.setattr(quota_module, "_now", lambda: now["t"])

    def set_(when: datetime) -> None:
        now["t"] = when
    return set_


def new_subject(subject: str, *, seen: str | None = None) -> dict:
    """A free, authenticated subject first seen now — or with `seen` written
    as its marker instead, as a subject from before 1.13 carries "1"."""
    if seen is None:
        run(auth.deps.quota.starting_balance(subject, None))
    else:
        run(auth.deps.cache.set(f"quota:seen:{subject}", seen))
    assert auth.deps.signer is not None
    token, _ = auth.deps.signer.mint(subject, tier="free")
    return {"Authorization": f"Bearer {token}"}


def post_scan(headers: dict, image: bytes, *, data: dict | None = None,
              tag: bytes | None = None, model_fails: bool = False):
    _rate_store.clear()
    _ip_rate_store.clear()
    files = {"file": ("s.jpg", io.BytesIO(image), "image/jpeg")}
    if tag is not None:
        files["tag"] = ("t.jpg", io.BytesIO(tag), "image/jpeg")
    reply = MagicMock()
    reply.text = json.dumps(V2_PAYLOAD)
    with patch("main._model") as model:
        if model_fails:
            model.generate_content_async = AsyncMock(side_effect=RuntimeError("boom"))
        else:
            model.generate_content_async = AsyncMock(return_value=reply)
        response = _client.post("/scan", headers=headers, files=files, data=data or None)
        prompts_sent = [c.args[0][0] for c in model.generate_content_async.await_args_list]
    return response, prompts_sent


def used(subject: str) -> int:
    """Free scans counted today (UTC keys: these requests name no zone)."""
    day = quota_module._utc_day()
    return int(run(auth.deps.cache.get(f"quota:{subject}:{day}")) or 0)


OFFER = {"X-Fix-Offer": "1"}


def scan_with_offer(subject: str, seed: int = 1) -> tuple[dict, str]:
    headers = new_subject(subject)
    first, _ = post_scan(headers | OFFER, photo(seed))
    assert first.status_code == 200
    return headers, first.headers["x-fix-ref"]


def fix(headers: dict, ref: str, *, image: bytes | None = None,
        identity: str | None = "Levi's 501 jeans",
        tag: bytes | None = None, model_fails: bool = False):
    data = {"fix_of": ref, "reread": "1"}
    if identity is not None:
        data["identity"] = identity
    return post_scan(headers, image if image is not None else stored_copy(),
                     data=data, tag=tag, model_fails=model_fails)


# ── 1.12.1 ───────────────────────────────────────────────────────────────────

class TestWithoutTheSignalNothingChanges:
    def test_a_scan_is_charged_and_answered_as_before(self, clock):
        build_deps(free_scans=1)
        headers = new_subject("old-build")
        r, _ = post_scan(headers, photo())
        assert r.status_code == 200
        assert "x-fix-ref" not in r.headers and "x-free-fix" not in r.headers
        assert r.json()["free_scans_remaining"] == 0
        assert used("old-build") == 1
        # Nothing stored for a scan that did not ask.
        assert not [k for k in auth.deps.cache._fallback._data if k.startswith("fix:")]

    def test_a_correction_is_charged_as_before(self, clock):
        build_deps(free_scans=2)
        headers = new_subject("old-fix")
        post_scan(headers, photo())
        r, sent = post_scan(headers, stored_copy(), data={"identity": "Levi's 501 jeans"})
        assert r.status_code == 200
        assert "x-free-fix" not in r.headers
        assert used("old-fix") == 2
        assert prompts.IDENTITY_ADDENDUM in sent[0]

    def test_a_free_users_tag_is_still_dropped(self, clock):
        build_deps(free_scans=2)
        headers = new_subject("old-tag")
        r, sent = post_scan(headers, photo(), tag=LABEL, data={"reread": "1"})
        assert r.status_code == 200
        assert prompts.TAG_PHOTO_ADDENDUM not in sent[0]
        assert used("old-tag") == 1

    def test_out_of_scans_is_still_a_402(self, clock):
        build_deps(free_scans=1)
        headers = new_subject("old-out")
        post_scan(headers, photo())
        r, _ = post_scan(headers, stored_copy(), data={"identity": "Levi's 501 jeans"})
        assert r.status_code == 402
        assert r.json()["code"] == "quota_exhausted"
        assert "x-free-fix" not in r.headers


# ── The offer ────────────────────────────────────────────────────────────────

class TestTheOffer:
    def test_a_first_week_free_scan_gets_a_reference(self, clock):
        build_deps(free_scans=1)
        _, ref = scan_with_offer("new")
        assert freefix._REF_PATTERN.match(ref)
        raw = run(auth.deps.cache.get(f"fix:ref:{ref}"))
        assert raw is not None
        record = json.loads(raw)
        # A keyed tag and a fingerprint; not the subject id, not the photo.
        assert set(record) == {"s", "f"}
        assert "new" not in record["s"]

    def test_the_record_lasts_no_longer_than_the_week(self, clock):
        build_deps(free_scans=5)
        headers = new_subject("ttl")
        clock(START + timedelta(days=6))
        r, _ = post_scan(headers | OFFER, photo())
        ref = r.headers["x-fix-ref"]
        expires = auth.deps.cache._fallback._data[f"fix:ref:{ref}"][1]
        assert expires is not None
        assert expires - time.time() <= 86_400 + 5

    def test_not_after_the_week(self, clock):
        build_deps(free_scans=1)
        headers = new_subject("late")
        clock(START + timedelta(days=7, seconds=1))
        r, _ = post_scan(headers | OFFER, photo())
        assert r.status_code == 200 and "x-fix-ref" not in r.headers

    def test_not_for_a_subject_seen_before_1_13(self, clock):
        build_deps(free_scans=1)
        headers = new_subject("veteran", seen="1")
        r, _ = post_scan(headers | OFFER, photo())
        assert r.status_code == 200 and "x-fix-ref" not in r.headers

    def test_not_for_pro(self, clock):
        build_deps(free_scans=1)
        run(auth.deps.quota.starting_balance("pro-new", None))
        r, _ = post_scan(_pro_headers("pro-new") | OFFER, photo())
        assert r.status_code == 200 and "x-fix-ref" not in r.headers

    def test_not_for_an_unauthenticated_device_id(self, clock):
        build_deps(free_scans=1)
        r, _ = post_scan({"x-device-id": "anyone"} | OFFER, photo())
        assert r.status_code == 200 and "x-fix-ref" not in r.headers

    def test_not_for_a_flat_photo(self, clock):
        build_deps(free_scans=1)
        headers = new_subject("flat")
        r, _ = post_scan(headers | OFFER, _jpeg(Image.new("RGB", (400, 300), (200, 200, 200))))
        assert r.status_code == 200 and "x-fix-ref" not in r.headers

    def test_not_for_a_re_read(self, clock):
        build_deps(free_scans=2)
        headers = new_subject("reread")
        r, _ = post_scan(headers | OFFER, photo(), data={"identity": "Levi's 501 jeans"})
        assert r.status_code == 200 and "x-fix-ref" not in r.headers


# ── The fix ──────────────────────────────────────────────────────────────────

class TestAFreeFix:
    def test_a_correction_spends_no_scan(self, clock):
        build_deps(free_scans=1)
        headers, ref = scan_with_offer("fixer")
        assert used("fixer") == 1
        r, sent = fix(headers, ref)
        assert r.status_code == 200, r.text
        assert r.headers["x-free-fix"] == "applied"
        assert used("fixer") == 1
        assert r.json()["free_scans_remaining"] == 0
        assert prompts.IDENTITY_ADDENDUM in sent[0]
        # Still a free answer.
        assert r.json()["expected_price_usd"] is None

    def test_a_label_is_read_for_free(self, clock):
        build_deps(free_scans=1)
        headers, ref = scan_with_offer("labeller")
        r, sent = fix(headers, ref, identity=None, tag=LABEL)
        assert r.status_code == 200
        assert r.headers["x-free-fix"] == "applied"
        assert prompts.TAG_PHOTO_ADDENDUM in sent[0]
        assert used("labeller") == 1

    def test_the_second_fix_of_a_scan_is_refused_without_a_charge(self, clock):
        build_deps(free_scans=1)
        headers, ref = scan_with_offer("twice")
        assert fix(headers, ref)[0].status_code == 200
        r, _ = fix(headers, ref, identity="Wrangler jeans")
        assert r.status_code == 402
        assert r.json()["code"] == "pro_required"
        assert r.headers["x-free-fix"] == "refused"


    def test_the_second_fix_spends_nothing_even_with_a_scan_left(self, clock):
        # The app offered it as "without using a scan": a refused fix is a
        # 402 with nothing spent, never a charged read without its label.
        build_deps(free_scans=2)
        headers, ref = scan_with_offer("twice-paid")
        fix(headers, ref)
        r, sent = fix(headers, ref, identity=None, tag=LABEL)
        assert r.status_code == 402
        assert r.json()["code"] == "pro_required"
        assert r.headers["x-free-fix"] == "refused"
        assert used("twice-paid") == 1
        assert sent == []

    def test_another_subjects_scan_is_refused_without_a_charge(self, clock):
        build_deps(free_scans=1)
        _, ref = scan_with_offer("owner")
        thief = new_subject("thief")
        r, _ = fix(thief, ref)
        assert r.status_code == 402
        assert r.json()["code"] == "pro_required"
        assert r.headers["x-free-fix"] == "refused"
        assert used("thief") == 0
        # And the owner's fix is still there.
        owner_headers = new_subject("owner")
        assert fix(owner_headers, ref)[0].headers["x-free-fix"] == "applied"

    def test_after_the_week_is_refused_without_a_charge(self, clock):
        build_deps(free_scans=1)
        headers, ref = scan_with_offer("slow")
        clock(START + timedelta(days=7, minutes=1))
        r, _ = fix(headers, ref)
        assert r.status_code == 402
        assert r.json()["code"] == "pro_required"
        assert r.headers["x-free-fix"] == "refused"


    def test_another_photo_takes_the_normal_path_and_keeps_the_fix(self, clock):
        build_deps(free_scans=1)
        headers, ref = scan_with_offer("swapper", seed=1)
        r, _ = fix(headers, ref, image=photo(seed=2))
        assert r.status_code == 402
        r, _ = fix(headers, ref)
        assert r.headers["x-free-fix"] == "applied"

    def test_an_unknown_or_malformed_reference_is_refused_without_a_charge(self, clock):
        build_deps(free_scans=3)
        headers, _ = scan_with_offer("guesser")
        for ref in ("A" * 22, "../../etc"):
            r, _ = fix(headers, ref)
            assert r.status_code == 402
            assert r.json()["code"] == "pro_required"
            assert r.headers["x-free-fix"] == "refused"
        assert used("guesser") == 1

    def test_a_bare_re_read_is_not_a_fix(self, clock):
        build_deps(free_scans=2)
        headers, ref = scan_with_offer("bare")
        r, _ = fix(headers, ref, identity=None)
        assert r.status_code == 402
        assert r.json()["code"] == "pro_required"
        assert r.headers["x-free-fix"] == "refused"
        assert used("bare") == 1

    def test_a_failed_fix_hands_the_fix_back(self, clock):
        build_deps(free_scans=1)
        headers, ref = scan_with_offer("unlucky")
        r, _ = fix(headers, ref, model_fails=True)
        assert r.status_code >= 500
        assert used("unlucky") == 1
        r, _ = fix(headers, ref)
        assert r.status_code == 200 and r.headers["x-free-fix"] == "applied"

    def test_a_fix_store_failure_is_refused_without_a_charge(self, clock):
        build_deps(free_scans=2)
        headers, ref = scan_with_offer("outage")
        cache = auth.deps.cache
        real_get = cache.get

        async def failing_get(key, *, required=False):
            if key.startswith("fix:"):
                raise CacheUnavailable("down")
            return await real_get(key, required=required)

        with patch.object(cache, "get", failing_get):
            r, _ = fix(headers, ref)
        assert r.status_code == 402
        assert r.json()["code"] == "pro_required"
        assert r.headers["x-free-fix"] == "refused"
        assert used("outage") == 1

    def test_pro_is_unaffected(self, clock):
        build_deps(free_scans=1)
        run(auth.deps.quota.starting_balance("pro-fix", None))
        r, sent = fix(_pro_headers("pro-fix"), "A" * 22, tag=LABEL)
        assert r.status_code == 200
        assert r.json()["free_scans_remaining"] is None
        assert prompts.TAG_PHOTO_ADDENDUM in sent[0]


# ── The store, directly ──────────────────────────────────────────────────────

def _fixes(memory: InMemoryCache | None = None, *, down: bool = False) -> FreeFixes:
    cache = ResilientCache(None, memory or InMemoryCache())
    if down:
        cache._configured = True          # configured, never connected
    q = quota_module.ScanQuota(cache, None, limit=1)
    return FreeFixes(cache, q)


class TestTheStore:
    def test_racing_claims_get_one_fix(self, clock):
        fixes = _fixes()
        run(fixes._quota.starting_balance("racer", None))
        ref = run(fixes.offer("racer", photo()))
        assert ref

        async def both():
            return await asyncio.gather(*(fixes.claim(ref, "racer", stored_copy())
                                          for _ in range(5)))
        assert sum(c is not None for c in run(both())) == 1

    def test_a_store_that_is_down_offers_and_grants_nothing(self, clock):
        fixes = _fixes(down=True)
        assert run(fixes.offer("s", photo())) is None
        assert run(fixes.claim("A" * 22, "s", photo())) is None

    def test_first_seen_is_recorded_once(self, clock):
        fixes = _fixes()
        run(fixes._quota.starting_balance("once", None))
        clock(START + timedelta(days=3))
        run(fixes._quota.starting_balance("once", None))
        assert run(fixes._quota.first_seen("once")) == START

    def test_the_old_marker_is_no_time(self, clock):
        memory = InMemoryCache()
        fixes = _fixes(memory)
        run(memory.set("quota:seen:old", "1"))
        assert run(fixes._quota.first_seen("old")) is None


class TestTheFingerprint:
    def test_the_stored_copy_matches(self):
        for seed in range(10):
            a = freefix.fingerprint(photo(seed))
            b = freefix.fingerprint(stored_copy(seed))
            assert a is not None and b is not None
            assert freefix.distance(a, b) <= freefix.MAX_DISTANCE

    def test_other_scenes_do_not(self):
        for seed in range(10):
            a = freefix.fingerprint(photo(seed))
            b = freefix.fingerprint(photo(seed + 100))
            assert a is not None and b is not None
            assert freefix.distance(a, b) > freefix.MAX_DISTANCE

    def test_unreadable_bytes_have_none(self):
        assert freefix.fingerprint(b"not an image") is None
