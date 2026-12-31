"""Phase 1 verification: authentication, entitlement, quota, replay.

Covers the acceptance criteria stated for the security phase:
  * anonymous requests fail (when enforcement is on)
  * expired tokens fail
  * tampered tokens fail
  * invalid App Attest fails
  * free-scan limits cannot be bypassed
  * reinstall does not reset limits
"""

from __future__ import annotations

import asyncio
import base64
import io
import json
import os
import sys
import time
from unittest.mock import AsyncMock, MagicMock, patch

import cbor2
import pytest
from fastapi import HTTPException, Request, Response
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from security import appattest  # noqa: E402
from security import auditlog  # noqa: E402
from security import auth  # noqa: E402
from ops import levers  # noqa: E402
from core.cache import CacheUnavailable, InMemoryCache, ResilientCache  # noqa: E402
from main import app  # noqa: E402
from billing.quota import QuotaExceeded, QuotaUnavailable, ScanQuota  # noqa: E402
from tests.conftest import TEST_APP_ID, build_deps  # noqa: E402
from tests.images import VALID_JPEG  # noqa: E402
from security.tokens import TokenError, TokenSigner  # noqa: E402

client = TestClient(app)

MOCK_AI = {
    "item_name": "Nike Shoes", "brand": "Nike", "category": "shoes",
    "condition_notes": "Good", "est_value_low_usd": 50.0, "est_value_high_usd": 100.0,
    "confidence": "High", "listing_title": "Nike Shoes", "listing_description": "Great.",
}


def _scan(headers=None, device_id="auth-test"):
    mock = MagicMock()
    mock.text = json.dumps(MOCK_AI)
    h = {"x-device-id": device_id}
    h.update(headers or {})
    with patch("main._model") as m:
        m.generate_content_async = AsyncMock(return_value=mock)
        return client.post(
            "/scan",
            files={"file": ("s.jpg", io.BytesIO(VALID_JPEG), "image/jpeg")},
            headers=h,
        )


# ── Token signing, expiry, tampering, rotation ───────────────────────────────

class TestTokens:
    def setup_method(self):
        self.signer = TokenSigner({"k1": b"secret-one-01234567890123456789"}, "k1")

    def test_round_trip(self):
        token, claims = self.signer.mint("subject-a", tier="pro")
        verified = self.signer.verify(token)
        assert verified["sub"] == "subject-a"
        assert verified["tier"] == "pro"
        assert verified["jti"] == claims["jti"]

    def test_expired_token_rejected(self):
        token, _ = self.signer.mint("subject-a", ttl=-100)
        with pytest.raises(TokenError, match="expired"):
            self.signer.verify(token, leeway=0)

    def test_tampered_payload_rejected(self):
        token, _ = self.signer.mint("subject-a", tier="free")
        payload, sig = token.split(".")
        forged = json.dumps({"sub": "subject-a", "tier": "pro", "exp": int(time.time()) + 999,
                             "iat": int(time.time()), "jti": "x", "kid": "k1"}).encode()
        bad = base64.urlsafe_b64encode(forged).rstrip(b"=").decode()
        with pytest.raises(TokenError, match="signature"):
            self.signer.verify(f"{bad}.{sig}")

    def test_tampered_signature_rejected(self):
        token, _ = self.signer.mint("subject-a")
        payload, sig = token.split(".")
        flipped = ("A" if sig[0] != "A" else "B") + sig[1:]
        with pytest.raises(TokenError, match="signature"):
            self.signer.verify(f"{payload}.{flipped}")

    def test_token_from_other_key_rejected(self):
        other = TokenSigner({"k1": b"a-completely-different-secret-key"}, "k1")
        token, _ = other.mint("subject-a")
        with pytest.raises(TokenError, match="signature"):
            self.signer.verify(token)

    def test_unknown_kid_rejected(self):
        token, _ = TokenSigner({"retired": b"old-secret-000000000000000000"}, "retired").mint("s")
        with pytest.raises(TokenError, match="key is not recognised"):
            self.signer.verify(token)

    def test_malformed_token_rejected(self):
        for bad in ["", "no-dot", "a.b.c", "!!!.???"]:
            with pytest.raises(TokenError):
                self.signer.verify(bad)

    def test_oversized_token_rejected(self):
        with pytest.raises(TokenError):
            self.signer.verify("x" * 5000)

    def test_extra_claims_cannot_override_tier(self):
        # A caller-supplied `tier` must not beat the server-set one.
        token, claims = self.signer.mint("s", tier="free", extra={"tier": "pro"})
        assert self.signer.verify(token)["tier"] == "free"

    def test_rotation_accepts_old_key_and_signs_with_new(self):
        old = TokenSigner({"k1": b"secret-one-01234567890123456789"}, "k1")
        issued_before_rotation, _ = old.mint("subject-a")
        rotated = TokenSigner(
            {"k1": b"secret-one-01234567890123456789",
             "k2": b"secret-two-01234567890123456789"}, "k2")
        # Old token still valid during the overlap window …
        assert rotated.verify(issued_before_rotation)["sub"] == "subject-a"
        # … and new tokens carry the new kid.
        new_token, claims = rotated.mint("subject-a")
        assert claims["kid"] == "k2"
        assert rotated.verify(new_token)["kid"] == "k2"

    def test_retiring_key_invalidates_its_tokens(self):
        old = TokenSigner({"k1": b"secret-one-01234567890123456789"}, "k1")
        token, _ = old.mint("s")
        retired = TokenSigner({"k2": b"secret-two-01234567890123456789"}, "k2")
        with pytest.raises(TokenError):
            retired.verify(token)


# ── App Attest verification ──────────────────────────────────────────────────

class TestAppAttest:
    def test_garbage_attestation_rejected(self):
        with pytest.raises(appattest.AttestationError):
            appattest.verify_attestation(b"not-cbor", b"chal", b"k", TEST_APP_ID)

    def test_wrong_format_rejected(self):
        blob = cbor2.dumps({"fmt": "packed", "attStmt": {}, "authData": b"\x00" * 60})
        with pytest.raises(appattest.AttestationError, match="format"):
            appattest.verify_attestation(blob, b"chal", b"k", TEST_APP_ID)

    def test_missing_certificate_chain_rejected(self):
        blob = cbor2.dumps({"fmt": "apple-appattest", "attStmt": {},
                            "authData": b"\x00" * 60})
        with pytest.raises(appattest.AttestationError, match="missing required"):
            appattest.verify_attestation(blob, b"chal", b"k", TEST_APP_ID)

    def test_self_signed_chain_rejected(self):
        """A chain that parses but is not Apple's must fail.

        This is the check that makes attestation meaningful — without it an
        attacker could mint their own certificate and pass.
        """
        from cryptography import x509
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import ec
        from cryptography.x509.oid import NameOID
        import datetime as dt

        key = ec.generate_private_key(ec.SECP256R1())
        name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "fake")])
        now = dt.datetime.now(dt.timezone.utc)
        cert = (x509.CertificateBuilder()
                .subject_name(name).issuer_name(name).public_key(key.public_key())
                .serial_number(x509.random_serial_number())
                .not_valid_before(now - dt.timedelta(days=1))
                .not_valid_after(now + dt.timedelta(days=30))
                .sign(key, hashes.SHA256()))
        der = cert.public_bytes(serialization.Encoding.DER)
        blob = cbor2.dumps({"fmt": "apple-appattest",
                            "attStmt": {"x5c": [der, der], "receipt": b""},
                            "authData": b"\x00" * 60})
        with pytest.raises(appattest.AttestationError, match="not signed by Apple"):
            appattest.verify_attestation(blob, b"chal", b"k", TEST_APP_ID)

    # CBOR decodes to any type the sender chose. Each of these used to escape
    # as an AttributeError or TypeError — a 500 and a traceback — because
    # `/auth/attest` catches only AttestationError.
    @pytest.mark.parametrize("obj", [
        [1, 2],
        7,
        "apple-appattest",
        {"fmt": "apple-appattest", "attStmt": [1], "authData": b"\x00" * 60},
        {"fmt": "apple-appattest", "attStmt": "x", "authData": b"\x00" * 60},
        {"fmt": "apple-appattest", "attStmt": {"x5c": 5}, "authData": b"\x00" * 60},
        {"fmt": "apple-appattest", "attStmt": {"x5c": ["not-der"]}, "authData": b"\x00" * 60},
    ], ids=["list", "int", "string", "attStmt-list", "attStmt-string", "x5c-int",
            "x5c-text"])
    def test_a_malformed_body_is_an_attestation_error(self, obj):
        with pytest.raises(appattest.AttestationError, match="malformed"):
            appattest.verify_attestation(cbor2.dumps(obj), b"chal", b"k", TEST_APP_ID)

    @staticmethod
    def _chain_signed_by_a_test_root():
        """A leaf and intermediate under a root this test controls, patched in
        for Apple's: what an attacker replaying a genuine chain would send."""
        from cryptography import x509
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import ec
        from cryptography.x509.oid import NameOID
        import datetime as dt

        now = dt.datetime.now(dt.timezone.utc)

        def issue(subject, issuer, issuer_key, public_key):
            return (x509.CertificateBuilder()
                    .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, subject)]))
                    .issuer_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, issuer)]))
                    .public_key(public_key).serial_number(x509.random_serial_number())
                    .not_valid_before(now - dt.timedelta(days=1))
                    .not_valid_after(now + dt.timedelta(days=30))
                    .sign(issuer_key, hashes.SHA256()))

        root_key, inter_key, leaf_key = (ec.generate_private_key(ec.SECP256R1())
                                         for _ in range(3))
        root = issue("root", "root", root_key, root_key.public_key())
        inter = issue("inter", "root", root_key, inter_key.public_key())
        leaf = issue("leaf", "inter", inter_key, leaf_key.public_key())
        der = [c.public_bytes(serialization.Encoding.DER) for c in (leaf, inter)]
        return root, der

    @pytest.mark.parametrize("field, value", [
        ("authData", "abc"), ("authData", 12345), ("receipt", 5)])
    def test_a_malformed_field_behind_a_valid_chain_is_an_attestation_error(
            self, monkeypatch, field, value):
        root, x5c = self._chain_signed_by_a_test_root()
        monkeypatch.setattr(appattest, "_load_root", lambda: root)
        stmt = {"x5c": x5c}
        obj = {"fmt": "apple-appattest", "attStmt": stmt, "authData": b"\x00" * 60}
        (stmt if field == "receipt" else obj)[field] = value
        with pytest.raises(appattest.AttestationError, match="malformed"):
            appattest.verify_attestation(cbor2.dumps(obj), b"chal", b"k", TEST_APP_ID)

    def test_the_endpoint_answers_a_malformed_body_with_401_not_500(self):
        challenge = client.post("/auth/challenge").json()["challenge"]
        r = client.post("/auth/attest", json={
            "key_id": base64.b64encode(b"k").decode(),
            "attestation": base64.b64encode(cbor2.dumps([1, 2])).decode(),
            "challenge": challenge})
        assert r.status_code == 401
        assert r.json()["detail"] == "Attestation object is malformed."

    # ecdsa-with-SHA256 → an unassigned sibling arc, in the leaf's signature
    # algorithm (twice); id-ecPublicKey → the same, in the intermediate's key.
    _UNKNOWN_ALGORITHMS = {
        "leaf signature": (0, "06082a8648ce3d040302", "06082a8648ce3d040309"),
        "intermediate key": (1, "06072a8648ce3d0201", "06072a8648ce3d0209"),
    }

    @pytest.mark.parametrize("case", sorted(_UNKNOWN_ALGORITHMS))
    def test_a_certificate_with_an_unknown_algorithm_is_an_attestation_error(
            self, monkeypatch, case):
        """cryptography raises UnsupportedAlgorithm for an OID it does not
        know, which `except InvalidSignature` let through as a 500, before
        any Apple signature had been checked."""
        index, known, unknown = self._UNKNOWN_ALGORITHMS[case]
        root, x5c = self._chain_signed_by_a_test_root()
        monkeypatch.setattr(appattest, "_load_root", lambda: root)
        patched = x5c[index].replace(bytes.fromhex(known), bytes.fromhex(unknown))
        assert patched != x5c[index]
        x5c[index] = patched
        obj = {"fmt": "apple-appattest", "attStmt": {"x5c": x5c}, "authData": b"\x00" * 60}
        with pytest.raises(appattest.AttestationError, match="not signed by Apple"):
            appattest.verify_attestation(cbor2.dumps(obj), b"chal", b"k", TEST_APP_ID)

    def test_the_endpoint_answers_an_unknown_signature_algorithm_with_401(self):
        _, x5c = self._chain_signed_by_a_test_root()
        x5c[0] = x5c[0].replace(bytes.fromhex("06082a8648ce3d040302"),
                                bytes.fromhex("06082a8648ce3d040309"))
        obj = {"fmt": "apple-appattest", "attStmt": {"x5c": x5c}, "authData": b"\x00" * 60}
        challenge = client.post("/auth/challenge").json()["challenge"]
        r = client.post("/auth/attest", json={
            "key_id": base64.b64encode(b"k").decode(),
            "attestation": base64.b64encode(cbor2.dumps(obj)).decode(),
            "challenge": challenge})
        assert r.status_code == 401

    def test_assertion_replay_rejected(self):
        """Counter must strictly advance — this is the anti-replay control."""
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import ec
        import hashlib
        import struct

        key = ec.generate_private_key(ec.SECP256R1())
        pem = key.public_key().public_bytes(
            serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
        rp = hashlib.sha256(TEST_APP_ID.encode()).digest()
        auth_data = rp + b"\x00" + struct.pack(">I", 5)
        challenge = b"challenge-value"
        nonce = hashlib.sha256(auth_data + hashlib.sha256(challenge).digest()).digest()
        from cryptography.hazmat.primitives import hashes as _h
        sig = key.sign(nonce, ec.ECDSA(_h.SHA256()))
        assertion = cbor2.dumps({"signature": sig, "authenticatorData": auth_data})

        # Fresh counter (5 > 4) is accepted …
        assert appattest.verify_assertion(assertion, challenge, pem, TEST_APP_ID, 4) == 5
        # … the identical assertion replayed at the same counter is not.
        with pytest.raises(appattest.AttestationError, match="counter did not advance"):
            appattest.verify_assertion(assertion, challenge, pem, TEST_APP_ID, 5)

    def test_assertion_for_other_app_rejected(self):
        import hashlib
        import struct
        auth_data = hashlib.sha256(b"OTHER.app").digest() + b"\x00" + struct.pack(">I", 1)
        assertion = cbor2.dumps({"signature": b"x", "authenticatorData": auth_data})
        with pytest.raises(appattest.AttestationError, match="different app"):
            appattest.verify_assertion(assertion, b"c", b"", TEST_APP_ID, 0)


# ── Challenge endpoint & single use ──────────────────────────────────────────

class TestChallenge:
    def test_issues_challenge(self):
        r = client.post("/auth/challenge")
        assert r.status_code == 200
        assert len(r.json()["challenge"]) >= 32

    def test_challenges_are_unique(self):
        a = client.post("/auth/challenge").json()["challenge"]
        b = client.post("/auth/challenge").json()["challenge"]
        assert a != b

    def test_unknown_challenge_rejected_on_attest(self):
        r = client.post("/auth/attest", json={
            "key_id": base64.b64encode(b"k").decode(),
            "attestation": base64.b64encode(b"a").decode(),
            "challenge": "never-issued",
        })
        assert r.status_code == 400

    def test_challenge_is_single_use(self):
        challenge = client.post("/auth/challenge").json()["challenge"]
        body = {"key_id": base64.b64encode(b"k").decode(),
                "attestation": base64.b64encode(b"not-valid").decode(),
                "challenge": challenge}
        first = client.post("/auth/attest", json=body)
        second = client.post("/auth/attest", json=body)
        # First consumes the nonce (and then fails on the bad attestation);
        # the second must fail specifically because the nonce is gone.
        assert first.status_code in (400, 401)
        assert second.status_code == 400

    def test_two_requests_racing_on_one_challenge_admit_one(self):
        """A read and then a delete let both racers find the nonce before
        either removed it. One atomic take admits exactly one."""
        class _SlowReads(InMemoryCache):
            async def get(self, key):
                value = await super().get(key)
                await asyncio.sleep(0)          # the gap a network round trip leaves
                return value

        build_deps()
        try:
            auth.deps.cache = ResilientCache(_SlowReads(), InMemoryCache())

            async def race():
                await auth.deps.cache.set(auth._challenge_key("c"), "1", 60)
                return await asyncio.gather(auth._consume_challenge("c"),
                                            auth._consume_challenge("c"),
                                            return_exceptions=True)

            outcomes = asyncio.run(race())
            assert outcomes.count(None) == 1
            refused = [o for o in outcomes if o is not None]
            assert len(refused) == 1 and getattr(refused[0], "status_code", None) == 400
        finally:
            build_deps()


class _AttestStateDown(InMemoryCache):
    """Redis that fails only on attestation state, so the challenge works."""

    async def get(self, key):
        if key.startswith("attest:"):
            raise ConnectionError("redis GET timed out")
        return await super().get(key)


class TestRefreshWhenTheStoreCannotBeRead:
    """A 401 on refresh makes the client discard its key and attest a new one.
    It used to answer that when a failing Redis fell back to memory, so one
    failed GET minted a new subject — and on hardware DeviceCheck marked this
    month, that subject starts with today's scan spent."""

    def teardown_method(self):
        build_deps()

    @staticmethod
    def _refresh():
        challenge = client.post("/auth/challenge").json()["challenge"]
        return client.post("/auth/refresh", json={
            "key_id": base64.b64encode(b"known-key").decode(),
            "assertion": base64.b64encode(b"assertion").decode(),
            "challenge": challenge,
        })

    def test_an_unreadable_store_is_a_503_not_a_reattestation(self):
        build_deps()
        auth.deps.cache = ResilientCache(
            _AttestStateDown(), InMemoryCache(), configured=True)
        r = self._refresh()
        assert r.status_code == 503, (
            "an unreadable store told the client to throw its key away")

    def test_a_key_the_server_does_not_know_is_still_a_401(self):
        build_deps()
        assert self._refresh().status_code == 401


# ── Enforcement on protected routes ──────────────────────────────────────────

class TestEnforcement:
    def teardown_method(self):
        build_deps()

    def test_anonymous_request_allowed_when_not_enforcing(self):
        build_deps(enforce=False)
        assert _scan().status_code == 200

    def test_anonymous_request_rejected_when_enforcing(self):
        build_deps(enforce=True)
        r = _scan()
        assert r.status_code == 401
        assert r.headers.get("WWW-Authenticate") == "Bearer"

    def test_valid_token_accepted_when_enforcing(self):
        build_deps(enforce=True)
        assert auth.deps.signer is not None   # set by the build_deps/conftest fixture
        token, _ = auth.deps.signer.mint("subject-x")
        r = _scan(headers={"Authorization": f"Bearer {token}"})
        assert r.status_code == 200

    def test_expired_token_rejected(self):
        build_deps(enforce=True)
        assert auth.deps.signer is not None   # set by the build_deps/conftest fixture
        token, _ = auth.deps.signer.mint("subject-x", ttl=-3600)
        r = _scan(headers={"Authorization": f"Bearer {token}"})
        assert r.status_code == 401

    def test_tampered_token_rejected(self):
        build_deps(enforce=True)
        assert auth.deps.signer is not None   # set by the build_deps/conftest fixture
        token, _ = auth.deps.signer.mint("subject-x")
        payload, sig = token.split(".")
        r = _scan(headers={"Authorization": f"Bearer {payload}.{'A' * len(sig)}"})
        assert r.status_code == 401

    def test_listing_also_enforced(self):
        build_deps(enforce=True)
        r = client.post("/listing", json={
            "item_name": "Jacket", "price_low_usd": 10, "price_likely_usd": 20,
            "price_high_usd": 30, "marketplace": "ebay",
        })
        assert r.status_code == 401

    def test_error_does_not_leak_internals(self):
        build_deps(enforce=True)
        r = _scan(headers={"Authorization": "Bearer garbage"})
        assert r.status_code == 401
        assert "Traceback" not in r.text


# ── Free-scan quota ──────────────────────────────────────────────────────────

def test_exhausted_message_reads_correctly_at_every_limit():
    """The client echoes this string verbatim, so it must be grammatical.

    At limit=1 the old hardcoded plural read "You've used all 1 free scans
    today." — which is what production served once the free tier moved to one
    scan a day.
    """
    from billing.quota import _exhausted_message
    assert _exhausted_message(1) == "You've used your free scan for today."
    assert _exhausted_message(3) == "You've used all 3 free scans today."
    assert "1 free scans" not in _exhausted_message(1)


def _quota(limit=3, device_check=None, cache=None):
    return ScanQuota(cache or ResilientCache(None, InMemoryCache()),
                     device_check, limit=limit)


class TestQuota:
    def test_allows_up_to_limit(self):
        q = _quota(3)

        async def run():
            for _ in range(3):
                await q.check("s", False)
                await q.consume("s", False)
            with pytest.raises(QuotaExceeded):
                await q.check("s", False)
        asyncio.run(run())

    def test_pro_is_unlimited(self):
        q = _quota(3)

        async def run():
            for _ in range(50):
                await q.check("s", True)
                await q.consume("s", True)
        asyncio.run(run())

    def test_subjects_are_independent(self):
        q = _quota(1)

        async def run():
            await q.consume("a", False)
            await q.check("b", False)          # must not raise
        asyncio.run(run())

    def test_concurrent_consumption_is_atomic(self):
        """Ten parallel scans must not all observe an unused counter."""
        q = _quota(3)

        async def run():
            await asyncio.gather(*(q.consume("s", False) for _ in range(10)))
            status = await q.status("s", False)
            assert status.used == 10           # every increment landed
        asyncio.run(run())

    def test_reserve_is_a_single_atomic_claim(self):
        """The bug this replaces: `check` was a plain GET and the INCR came
        afterwards, so N concurrent scans all read the same pre-scan count.
        Five parallel reservations against a limit of 1 must yield one winner.
        """
        q = _quota(1)

        async def run():
            results = await asyncio.gather(
                *(q.reserve("s", False) for _ in range(5)),
                return_exceptions=True,
            )
            granted = [r for r in results if not isinstance(r, BaseException)]
            refused = [r for r in results if isinstance(r, QuotaExceeded)]
            assert len(granted) == 1, f"expected one winner, got {len(granted)}"
            assert len(refused) == 4
            # And the four refusals must not have left the counter raised.
            assert (await q.status("s", False)).used == 1
        asyncio.run(run())

    def test_refund_returns_the_allowance(self):
        q = _quota(1)

        async def run():
            await q.reserve("s", False)
            await q.refund("s", False)
            assert (await q.status("s", False)).used == 0
            await q.reserve("s", False)          # usable again, must not raise
        asyncio.run(run())

    def test_refund_never_drives_the_counter_negative(self):
        """Reachable if the counter resets under a live reservation."""
        q = _quota(1)

        async def run():
            await q.refund("s", False)
            assert (await q.status("s", False)).used == 0
        asyncio.run(run())

    def test_a_refund_across_midnight_returns_the_day_it_took_from(self):
        """The reservation's day travels on the QuotaStatus, not on the clock.

        A scan reserved at 23:59:59 and refunded a second later used to
        decrement the *new* day's counter, because the key was recomputed from
        "now" inside `_release`. Two things went wrong at once: the day the
        reservation was actually taken from kept the use, so the user was
        charged for a scan that produced nothing; and if another scan had
        already reserved on the new day, its live reservation was handed back
        instead — two scans out of one allowance.

        A scan takes seconds and the window is one second wide per day, so
        this was rare and permanent rather than loud. It is asserted directly
        against the counter keys rather than through a faked clock, because
        what is being tested is which key the decrement lands on.
        """
        from billing import quota as quota_module
        q = _quota(1)
        current = {"day": "2026-09-12"}

        def fake_day():
            return current["day"]

        async def run():
            # Reserved just before midnight.
            reserved = await q.reserve("s", False)
            assert reserved.day == "2026-09-12"
            # Midnight passes, and another scan claims the new day's allowance.
            current["day"] = "2026-09-13"
            await q.reserve("s", False)
            # Now the first scan fails and is refunded.
            await q.refund("s", False, day=reserved.day)

            # The new day's live reservation is untouched: still spent.
            assert (await q.status("s", False)).used == 1
            with pytest.raises(QuotaExceeded):
                await q.check("s", False)
            # And yesterday got its allowance back.
            current["day"] = "2026-09-12"
            assert (await q.status("s", False)).used == 0

        import unittest.mock
        with unittest.mock.patch.object(quota_module, "_utc_day", fake_day):
            asyncio.run(run())

    def test_pro_reservations_are_free_and_unlimited(self):
        q = _quota(1)

        async def run():
            for _ in range(50):
                await q.reserve("s", True)
            await q.refund("s", True)
            assert (await q.status("s", True)).unlimited
        asyncio.run(run())

    def test_exceeded_carries_reset_time(self):
        q = _quota(1)

        async def run():
            await q.consume("s", False)
            with pytest.raises(QuotaExceeded) as exc:
                await q.check("s", False)
            assert exc.value.resets_at > time.time()
        asyncio.run(run())

    def test_fails_closed_when_durable_cache_is_down(self):
        """A configured-but-failing backend must not grant free scans."""
        class _Broken:
            async def get(self, *a, **k): raise ConnectionError("down")
            async def set(self, *a, **k): raise ConnectionError("down")
            async def add(self, *a, **k): raise ConnectionError("down")
            async def incr(self, *a, **k): raise ConnectionError("down")
            async def delete(self, *a, **k): raise ConnectionError("down")
            async def ping(self): raise ConnectionError("down")

        q = _quota(3, cache=ResilientCache(_Broken(), InMemoryCache()))
        with pytest.raises(QuotaUnavailable):
            asyncio.run(q.check("s", False))

    def test_quota_enforced_end_to_end(self):
        build_deps(enforce=True, free_scans=2)
        assert auth.deps.signer is not None   # set by the build_deps/conftest fixture
        token, _ = auth.deps.signer.mint("quota-subject")
        h = {"Authorization": f"Bearer {token}"}
        from ops import metrics
        refused_before = metrics.quota_exhausted.value()
        assert _scan(headers=h).status_code == 200
        assert _scan(headers=h).status_code == 200
        third = _scan(headers=h)
        assert third.status_code == 402
        assert "X-Quota-Resets-At" in third.headers
        # RUNBOOK §5.8 reads this counter; nothing used to increment it.
        assert metrics.quota_exhausted.value() == refused_before + 1
        build_deps()

    def test_failed_scan_does_not_consume_quota(self):
        build_deps(enforce=True, free_scans=1)
        assert auth.deps.signer is not None   # set by the build_deps/conftest fixture
        token, _ = auth.deps.signer.mint("nocharge-subject")
        h = {"Authorization": f"Bearer {token}"}
        # Upstream failure → 502, and the allowance must survive it.
        with patch("main._model") as m:
            m.generate_content_async = AsyncMock(side_effect=RuntimeError("boom"))
            failed = client.post("/scan", files={"file": ("s.jpg", io.BytesIO(VALID_JPEG),
                                 "image/jpeg")}, headers=h)
        assert failed.status_code == 502
        assert _scan(headers=h).status_code == 200      # allowance intact
        build_deps()


def _this_month() -> str:
    from datetime import datetime, timezone
    return datetime.now(timezone.utc).strftime("%Y-%m")


class _FakeDeviceCheck:
    """Stands in for Apple's DeviceCheck, which we cannot call from tests."""

    def __init__(self, bit0=False, last_update_time=None):
        self.is_configured = True
        # `last_update_time` is part of Apple's real answer — a "YYYY-MM"
        # stamp, the only period a two-bit store can carry. The stub used to
        # omit it, which is why bit0 read as permanent in every test that used
        # this class: there was nothing to say which month it belonged to.
        self.bits = {"bit0": bit0, "bit1": False,
                     "last_update_time": last_update_time or _this_month()}
        self.updated = False

    async def query_bits(self, device_token):
        return dict(self.bits)

    async def update_bits(self, device_token, bit0, bit1):
        self.updated = True
        # A write re-stamps the month, same as Apple's.
        self.bits = {"bit0": bit0, "bit1": bit1,
                     "last_update_time": _this_month()}


class TestReinstallResistance:
    def test_fresh_device_gets_full_allowance(self):
        q = _quota(3, device_check=_FakeDeviceCheck(bit0=False))
        assert asyncio.run(q.starting_balance("brand-new-subject", "device-token")) == 3

    def test_reinstall_gets_no_fresh_allowance(self):
        """A new App Attest key id on hardware that already spent its scans."""
        q = _quota(3, device_check=_FakeDeviceCheck(bit0=True))

        async def run():
            balance = await q.starting_balance("new-subject-after-reinstall", "device-token")
            assert balance == 0
            # And the counter is pre-filled, so a scan is refused immediately.
            with pytest.raises(QuotaExceeded):
                await q.check("new-subject-after-reinstall", False)
        asyncio.run(run())

    def test_known_subject_is_not_rechecked(self):
        dc = _FakeDeviceCheck(bit0=True)
        q = _quota(3, device_check=dc)

        async def run():
            await q.starting_balance("subject-1", "device-token")   # first sight
            # Second call must not re-consult DeviceCheck or zero the balance.
            assert await q.starting_balance("subject-1", "device-token") == 3
        asyncio.run(run())

    def test_exhaustion_sets_device_bit(self):
        dc = _FakeDeviceCheck()
        q = _quota(1, device_check=dc)
        asyncio.run(q.note_exhausted("device-token"))
        assert dc.updated and dc.bits["bit0"] is True

    def test_devicecheck_outage_does_not_block_users(self):
        class _Broken(_FakeDeviceCheck):
            async def query_bits(self, device_token):
                raise RuntimeError("apple is down")

        q = _quota(3, device_check=_Broken())
        # Availability of Apple's API must not gate our own service.
        assert asyncio.run(q.starting_balance("s", "device-token")) == 3


# ── Cache: configured vs connected ───────────────────────────────────────────
# A durable backend that was *intended* but is unreachable is not the same as
# one that was never configured. Conflating them made every `required` call
# silently fall back to per-process memory — a fail-open quota.

class TestEntitlementOutageIsNotADowngrade:
    """B-3: `current()` read an outage as a miss, so every Pro subscriber
    silently became free for its duration and `/listing` 402'd people who
    had paid."""

    class _Broken:
        async def get(self, *a, **k): raise ConnectionError("down")
        async def set(self, *a, **k): raise ConnectionError("down")
        async def add(self, *a, **k): raise ConnectionError("down")
        async def incr(self, *a, **k): raise ConnectionError("down")
        async def delete(self, *a, **k): raise ConnectionError("down")
        async def ping(self): raise ConnectionError("down")

    def _down(self):
        from billing.entitlements import EntitlementService
        return EntitlementService(
            ResilientCache(self._Broken(), InMemoryCache()), "eu.snapworth.app")

    def test_outage_raises_rather_than_reporting_free(self):
        from billing.entitlements import EntitlementsUnavailable
        with pytest.raises(EntitlementsUnavailable):
            asyncio.run(self._down().current("subj"))

    def test_a_genuine_miss_is_still_free(self):
        from billing.entitlements import EntitlementService
        svc = EntitlementService(
            ResilientCache(None, InMemoryCache()), "eu.snapworth.app")
        assert asyncio.run(svc.current("nobody")).tier == "free"

    def test_authenticated_pro_keeps_pro_through_an_outage(self):
        """The token was minted with a tier this service verified, and it
        expires — so honouring it is bounded, and better than guessing."""
        build_deps(enforce=True)
        assert auth.deps.signer is not None
        token, _ = auth.deps.signer.mint("pro-subject", tier="pro")
        auth.deps.entitlements = self._down()
        try:
            request = Request({"type": "http", "method": "POST", "path": "/scan",
                               "headers": [], "client": ("1.2.3.4", 0)})
            principal = asyncio.run(auth.require_auth(
                request, authorization=f"Bearer {token}", x_device_id="d"))
            assert principal.tier == "pro"
            assert principal.is_pro
        finally:
            build_deps()

    def test_minting_refuses_rather_than_baking_in_a_wrong_tier(self):
        """No prior token to fall back on here — this call creates one."""
        build_deps(enforce=True)
        auth.deps.entitlements = self._down()
        try:
            with pytest.raises(HTTPException) as exc:
                asyncio.run(auth._issue_token("subj", None))
            assert exc.value.status_code == 503
        finally:
            build_deps()


class TestPaywallDefaultPlan:
    """`paywall_default_plan` on the token response (#220): absent while the
    lever is unset, so the response is what it was before the field."""

    def test_unset_lever_leaves_the_field_out(self, monkeypatch):
        async def unset(subject=None, build=None):
            return None
        monkeypatch.setattr(levers, "paywall_default_plan", unset)
        build_deps(enforce=True)
        try:
            response = asyncio.run(auth._issue_token("subj", None))
        finally:
            build_deps()
        assert response.paywall_default_plan is None
        assert "paywall_default_plan" not in response.model_dump(exclude_none=True)

    def test_a_set_lever_is_sent(self, monkeypatch):
        async def monthly(subject=None, build=None):
            return "monthly"
        monkeypatch.setattr(levers, "paywall_default_plan", monthly)
        build_deps(enforce=True)
        try:
            response = asyncio.run(auth._issue_token("subj", None))
        finally:
            build_deps()
        assert response.paywall_default_plan == "monthly"

    def test_both_mint_routes_drop_nulls(self):
        """Excluding None is what keeps an unset lever off the wire."""
        from fastapi.routing import APIRoute
        routes = {r.path: r for r in auth.router.routes if isinstance(r, APIRoute)}
        attest = [r for p, r in routes.items() if p.endswith("/attest")]
        refresh = [r for p, r in routes.items() if p.endswith("/refresh")]
        assert attest and refresh
        for route in attest + refresh:
            assert route.response_model_exclude_none, route.path


class TestSupportID:
    """`/user <id>` on Telegram is documented as being for answering a support
    email, and took an id the support email had no way to contain: the
    pseudonym is salted server-side so the client cannot derive it. The mint
    response now carries it."""

    def test_mint_returns_the_same_pseudonym_the_indexes_are_keyed_on(self):
        build_deps(enforce=True)
        try:
            response = asyncio.run(auth._issue_token("some-attest-key-id", None))
            assert response.support_id == auditlog.pseudonymise("some-attest-key-id")
        finally:
            build_deps()

    def test_support_id_is_stable_across_mints(self):
        """Two tokens for one device must quote one id, or the operator is
        looking up a different device than the one that wrote in."""
        build_deps(enforce=True)
        try:
            first = asyncio.run(auth._issue_token("subj", None))
            second = asyncio.run(auth._issue_token("subj", None))
            assert first.support_id == second.support_id
        finally:
            build_deps()

    def test_support_id_does_not_leak_the_subject(self):
        """It rides in a support email, so it must not carry the App Attest
        key id it is derived from."""
        subject = "0123456789abcdef0123456789abcdef"
        build_deps(enforce=True)
        try:
            response = asyncio.run(auth._issue_token(subject, None))
        finally:
            build_deps()
        assert subject not in response.support_id
        assert len(response.support_id) == 16
        assert all(c in "0123456789abcdef" for c in response.support_id)

    def test_different_devices_get_different_ids(self):
        build_deps(enforce=True)
        try:
            a = asyncio.run(auth._issue_token("device-a", None))
            b = asyncio.run(auth._issue_token("device-b", None))
        finally:
            build_deps()
        assert a.support_id != b.support_id


class TestCacheFailurePolicy:
    def test_unconfigured_cache_serves_required_calls_from_memory(self):
        """Single-instance deployment: memory IS the source of truth."""
        cache = ResilientCache(None, InMemoryCache())
        assert not cache.is_configured

        async def run():
            await cache.set("k", "1", 60, required=True)
            assert await cache.get("k", required=True) == "1"
        asyncio.run(run())

    def test_configured_but_unconnected_cache_fails_closed(self):
        """Redis was configured and never connected — memory is NOT authoritative."""
        cache = ResilientCache(None, InMemoryCache(), configured=True)
        assert cache.is_configured
        assert cache.backend == "redis-unavailable"

        async def run():
            with pytest.raises(CacheUnavailable):
                await cache.incr("quota:x", 60, required=True)
        asyncio.run(run())

    def test_configured_but_unconnected_still_serves_optional_calls(self):
        """Non-required state (rate limits) may still degrade to memory."""
        cache = ResilientCache(None, InMemoryCache(), configured=True)
        asyncio.run(cache.set("k", "1", 60))
        assert asyncio.run(cache.get("k")) == "1"

    def test_quota_fails_closed_when_cache_configured_but_down(self):
        """The end-to-end consequence: no free scans are granted on faith."""
        cache = ResilientCache(None, InMemoryCache(), configured=True)
        q = _quota(3, cache=cache)
        with pytest.raises(QuotaUnavailable):
            asyncio.run(q.check("subject", False))

    def test_primary_implies_configured(self):
        cache = ResilientCache(InMemoryCache(), InMemoryCache())
        assert cache.is_configured

    def test_health_reports_configured_flag(self):
        unconfigured = ResilientCache(None, InMemoryCache())
        assert asyncio.run(unconfigured.health())["healthy"] is True
        broken = ResilientCache(None, InMemoryCache(), configured=True)
        health = asyncio.run(broken.health())
        assert health["healthy"] is False
        assert health["configured"] is True

    def test_state_changes_are_reported_once_per_transition(self):
        """The ops bot's only view of a Redis outage. Per transition, not per
        call: an outage is hundreds of failing calls and one event."""
        primary = _Switchable()
        cache = ResilientCache(primary, InMemoryCache())
        seen: list[bool] = []
        cache.on_change = seen.append

        async def run():
            await cache.get("k")
            primary.down = True
            await cache.get("k")
            await cache.set("k", "v")
            await cache.health()
            primary.down = False
            await cache.get("k")
            await cache.get("k")
        asyncio.run(run())
        assert seen == [True, False]

    def test_a_broken_listener_cannot_fail_a_cache_call(self):
        primary = _Switchable()
        primary.down = True
        cache = ResilientCache(primary, InMemoryCache())

        def explode(_degraded: bool) -> None:
            raise RuntimeError("listener bug")
        cache.on_change = explode
        with pytest.raises(CacheUnavailable):     # the real failure, not the bug
            asyncio.run(cache.get("k", required=True))
        assert asyncio.run(cache.get("k")) is None


class _Full(InMemoryCache):
    """`noeviction` at maxmemory: GET and PING answer, SET and INCR are OOM."""

    async def set(self, *a, **k):
        raise ConnectionError("OOM command not allowed when used memory > 'maxmemory'")
    incr = add = set


class _Down(InMemoryCache):
    async def get(self, *a, **k):
        raise ConnectionError("down")
    set = delete = add = incr = take = get


def _anonymous_request():
    from starlette.requests import Request
    return Request({"type": "http", "method": "POST", "path": "/auth",
                    "headers": [], "client": ("203.0.113.9", 1)})


class TestRedisRefusingWrites:
    """The audit's simulated full Redis: scans 503'd, the attest write was
    silently lost to process memory, and health still said healthy."""

    def test_readiness_sees_it(self):
        health = asyncio.run(ResilientCache(_Full(), InMemoryCache()).health())
        assert health["healthy"] is False

    def test_a_healthy_primary_is_still_healthy(self):
        cache = ResilientCache(InMemoryCache(), InMemoryCache())
        assert asyncio.run(cache.health())["healthy"] is True

    def test_attest_fails_closed_instead_of_losing_the_key(self, monkeypatch):
        primary = _Full()
        asyncio.run(InMemoryCache.set(primary, auth._challenge_key("c"), "1", 60))
        build_deps(enforce=True)
        try:
            auth.deps.cache = ResilientCache(primary, InMemoryCache())
            monkeypatch.setattr(auth.deps, "ip_limiter", None)
            monkeypatch.setattr(auth.appattest, "verify_attestation",
                                lambda **kw: type("R", (), {
                                    "public_key_pem": b"pem", "counter": 0,
                                    "environment": "production"})())
            with pytest.raises(HTTPException) as exc:
                asyncio.run(auth.attest(auth.AttestRequest(
                    challenge="c", key_id="AAAA", attestation="AAAA"),
                    _anonymous_request(), Response()))
            assert exc.value.status_code == 503
            assert getattr(exc.value, "code", None) == "sign_in_unavailable"
        finally:
            build_deps()

    def test_refresh_during_an_outage_is_503_not_unknown_key(self, monkeypatch):
        """A 401 here tells the client to discard its key and come back as a
        new subject with a fresh allowance (AttestationService.post)."""
        fallback = InMemoryCache()
        asyncio.run(fallback.set(auth._challenge_key("c"), "1", 60))
        build_deps(enforce=True)
        try:
            auth.deps.cache = ResilientCache(_Down(), fallback)
            monkeypatch.setattr(auth.deps, "ip_limiter", None)
            with pytest.raises(HTTPException) as exc:
                asyncio.run(auth.refresh(auth.AssertRequest(
                    challenge="c", key_id="AAAA", assertion="AAAA"),
                    _anonymous_request(), Response()))
            assert exc.value.status_code == 503
            assert getattr(exc.value, "code", None) == "sign_in_unavailable"
        finally:
            build_deps()


class _Switchable(InMemoryCache):
    """A primary that can be taken down and brought back."""

    down = False

    def _live(self, key: str) -> str | None:
        if self.down:
            raise ConnectionError("down")
        return super()._live(key)

    async def set(self, key: str, value: str, ttl: int | None = None) -> None:
        if self.down:
            raise ConnectionError("down")
        await super().set(key, value, ttl)

    async def ping(self) -> bool:
        if self.down:
            raise ConnectionError("down")
        return True


# ── DeviceCheck reinstall defence is actually armed ──────────────────────────
# `note_exhausted` previously had no production caller, so `starting_balance`
# read a bit nothing ever set and reinstalling reset the free allowance forever.

class TestReinstallDefenceWiring:
    def test_quota_exhaustion_sets_the_device_bit(self):
        dc = _FakeDeviceCheck()
        cache = ResilientCache(None, InMemoryCache())
        build_deps()
        auth.deps.cache = cache
        auth.deps.quota = ScanQuota(cache, dc, limit=1)

        principal = auth.Principal(subject="subj", tier="free", authenticated=True,
                                   device_token="device-token")

        async def run():
            await auth.reserve_quota(principal)           # 1st: allowed
            with pytest.raises(Exception):                # 2nd: 402
                await auth.reserve_quota(principal)
        asyncio.run(run())
        assert dc.updated and dc.bits["bit0"] is True

    def test_device_token_recovered_from_cache_when_absent_on_principal(self):
        """Tokens are stored at attest time and looked up only on exhaustion,
        so the hot path pays nothing for this."""
        dc = _FakeDeviceCheck()
        cache = ResilientCache(None, InMemoryCache())
        build_deps()
        auth.deps.cache = cache
        auth.deps.quota = ScanQuota(cache, dc, limit=1)
        asyncio.run(cache.set(auth._device_token_key("subj"), "stored-token", 600))

        principal = auth.Principal(subject="subj", tier="free", authenticated=True)

        async def run():
            await auth.reserve_quota(principal)
            with pytest.raises(Exception):
                await auth.reserve_quota(principal)
        asyncio.run(run())
        assert dc.updated and dc.bits["bit0"] is True

    def test_taking_the_last_scan_marks_the_device(self):
        """The client stops at zero using the server's own count, so the
        refused request that used to be the only thing setting the bit is
        never sent. The reservation that spends the last scan has to set it."""
        dc = _FakeDeviceCheck()
        cache = ResilientCache(None, InMemoryCache())
        build_deps()
        auth.deps.cache = cache
        auth.deps.quota = ScanQuota(cache, dc, limit=1)
        principal = auth.Principal(subject="subj", tier="free", authenticated=True,
                                   device_token="device-token")

        async def run():
            await auth.reserve_quota(principal)          # the one and only scan
            await asyncio.gather(*auth._background)
        asyncio.run(run())
        assert dc.updated and dc.bits["bit0"] is True

    def test_a_scan_with_allowance_left_does_not_mark(self):
        dc = _FakeDeviceCheck()
        cache = ResilientCache(None, InMemoryCache())
        build_deps()
        auth.deps.cache = cache
        auth.deps.quota = ScanQuota(cache, dc, limit=3)
        principal = auth.Principal(subject="subj", tier="free", authenticated=True,
                                   device_token="device-token")

        async def run():
            await auth.reserve_quota(principal)
            await asyncio.gather(*auth._background)
        asyncio.run(run())
        assert not dc.updated

    def test_pro_users_never_touch_devicecheck(self):
        dc = _FakeDeviceCheck()
        build_deps()
        auth.deps.quota = ScanQuota(ResilientCache(None, InMemoryCache()), dc, limit=1)
        principal = auth.Principal(subject="pro", tier="pro", authenticated=True)
        asyncio.run(auth.reserve_quota(principal))
        assert not dc.updated
