"""
SnapWorth backend tests.

Run with:
    cd backend
    pip install -r requirements-dev.txt
    pytest tests/ -v
"""

import asyncio
import json
import re
import io
import time
import pytest
from unittest.mock import AsyncMock, MagicMock, patch
from fastapi.testclient import TestClient

import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))

from billing import appstorenotify
from security import auth
from billing.entitlements import Entitlement
import main
from ops import opsindex
from ops import opsstats
from insights import trends
from main import app, _extract_json, _check_rate_limit, _rate_store, _ip_rate_store
from tests.images import VALID_PNG, padded_image_bytes

client = TestClient(app)


# ── _extract_json ─────────────────────────────────────────────────────────────

class TestExtractJson:
    def test_plain_json(self):
        raw = '{"item_name": "Nike Shoes", "brand": "Nike"}'
        result = _extract_json(raw)
        assert result["item_name"] == "Nike Shoes"

    def test_markdown_json_fence(self):
        raw = '```json\n{"item_name": "Levi\'s Jeans"}\n```'
        result = _extract_json(raw)
        assert result["item_name"] == "Levi's Jeans"

    def test_markdown_plain_fence(self):
        raw = '```\n{"brand": "Patagonia"}\n```'
        result = _extract_json(raw)
        assert result["brand"] == "Patagonia"

    def test_json_embedded_in_text(self):
        raw = 'Here is the analysis:\n{"confidence": "High"}\nHope that helps!'
        result = _extract_json(raw)
        assert result["confidence"] == "High"

    def test_whitespace_trimmed(self):
        raw = '   \n  {"est_value_low_usd": 12.0}  \n  '
        result = _extract_json(raw)
        assert result["est_value_low_usd"] == 12.0

    def test_invalid_json_raises(self):
        with pytest.raises(json.JSONDecodeError):
            _extract_json("not json at all")

    def test_empty_string_raises(self):
        with pytest.raises((json.JSONDecodeError, ValueError)):
            _extract_json("")


# ── Rate limiting ─────────────────────────────────────────────────────────────

class TestRateLimit:
    def setup_method(self):
        _rate_store.clear()
        _ip_rate_store.clear()

    def test_allows_requests_under_limit(self):
        for _ in range(5):
            _check_rate_limit("test-device-001")

    def test_blocks_at_limit(self):
        from fastapi import HTTPException
        device = "test-device-002"
        for _ in range(20):
            _check_rate_limit(device)
        with pytest.raises(HTTPException) as exc_info:
            _check_rate_limit(device)
        assert exc_info.value.status_code == 429

    def test_different_devices_independent(self):
        for _ in range(20):
            _check_rate_limit("device-a")
        # device-b should still be allowed
        _check_rate_limit("device-b")

    def test_device_id_truncated_to_64_chars(self):
        long_id = "x" * 128
        _check_rate_limit(long_id)
        assert long_id[:64] in _rate_store
        assert long_id not in _rate_store


# ── GET /health ───────────────────────────────────────────────────────────────

class TestHealthEndpoint:
    def test_returns_200(self):
        response = client.get("/health")
        assert response.status_code == 200

    def test_response_shape(self):
        data = client.get("/health").json()
        assert "status" in data
        assert "version" in data
        assert "commit" in data
        assert "ai_key_set" in data

    def test_status_ok(self):
        assert client.get("/health").json()["status"] == "ok"

    def test_version_present(self):
        """Asserts a version is reported, not which one.

        This used to pin the literal "1.2.0", which meant the test had to be
        edited on every release and quietly enforced that the value stay
        hardcoded — the exact property that made /health useless for telling
        which build was live.
        """
        version = client.get("/health").json()["version"]
        assert isinstance(version, str) and version, "no version reported"


class TestBuildIdentity:
    """Precedence rules for the version and commit reported by /health.

    Exercised as pure functions over an env mapping. The obvious alternative —
    monkeypatching os.environ and reloading `main` — rebuilds the FastAPI app
    object and invalidates every TestClient already bound to the old one, which
    fails ~40 unrelated tests in other modules.
    """

    def test_version_defaults_when_unset(self):
        assert main.resolve_api_version({}) == main.DEFAULT_API_VERSION

    def test_release_version_overrides_the_default(self):
        assert main.resolve_api_version({"RELEASE_VERSION": "9.9.9"}) == "9.9.9"

    def test_blank_release_version_falls_back(self):
        """An env var set to empty string is the same as unset — Railway makes
        it easy to create a variable and leave the value blank."""
        assert main.resolve_api_version({"RELEASE_VERSION": "   "}) == main.DEFAULT_API_VERSION

    def test_explicit_git_commit_wins(self):
        env = {"GIT_COMMIT": "1111111111111111", "RAILWAY_GIT_COMMIT_SHA": "2222222222222222"}
        assert main.resolve_git_commit(env) == "111111111111"

    def test_falls_back_to_railway_injected_sha(self):
        """Only Railway's GitHub integration sets this — never `railway up`,
        which is how this project deploys. Kept because the variable is still
        the right second choice if the deploy method ever changes."""
        assert main.resolve_git_commit(
            {"RAILWAY_GIT_COMMIT_SHA": "abcdef0123456789deadbeef"}) == "abcdef012345"

    def test_truncated_to_twelve_characters(self):
        assert len(main.resolve_git_commit({"GIT_COMMIT": "a" * 40})) == 12

    def test_build_commit_file_used_when_env_is_empty(self):
        """The path that actually matters in production.

        Both env vars are empty under `railway up`: GIT_COMMIT is not set, and
        RAILWAY_GIT_COMMIT_SHA is only populated by Railway's GitHub
        integration. Before the file fallback existed, /health therefore
        reported commit "unknown" in production for the entire time this
        feature was believed to be working.
        """
        assert main.resolve_git_commit({}, "abcdef0123456789") == "abcdef012345"

    def test_env_takes_precedence_over_the_file(self):
        assert main.resolve_git_commit(
            {"GIT_COMMIT": "1" * 40}, "abcdef0123456789") == "1" * 12

    def test_blank_build_commit_file_is_not_a_commit(self):
        """A file that exists but is empty — a truncated write, or a CI step
        that ran but produced nothing — must read as unknown, not as ""."""
        assert main.resolve_git_commit({}, "   \n") == "unknown"

    def test_missing_build_commit_file_is_not_fatal(self, tmp_path):
        """Reporting build identity must never be able to stop the service."""
        assert main.read_build_commit_file(tmp_path / "absent") == ""

    def test_build_commit_file_is_read_and_stripped(self, tmp_path):
        f = tmp_path / "BUILD_COMMIT"
        f.write_text("  deadbeefcafe0123  \n", encoding="utf-8")
        assert main.read_build_commit_file(f) == "deadbeefcafe0123"

    def test_unknown_rather_than_blank_when_unset(self):
        """Never an empty string — blank reads as a rendering bug at exactly the
        moment someone is trying to trust this endpoint."""
        # Empty string for the file, not None: None would read the real
        # filesystem, so this test would break on any machine that had run a
        # deploy and left a BUILD_COMMIT behind.
        assert main.resolve_git_commit({}, "") == "unknown"
        assert main.resolve_git_commit(
            {"GIT_COMMIT": "", "RAILWAY_GIT_COMMIT_SHA": ""}, "") == "unknown"


# ── GET /privacy and /terms ───────────────────────────────────────────────────

def _prose(html_text: str) -> str:
    """Collapse whitespace so an assertion reads the sentence, not the wrapping.

    The policy bodies are hard-wrapped at about 78 columns, so any phrase that
    happens to straddle a line break is not a substring of the raw response —
    which makes a substring assertion pass or fail on where the author pressed
    return.
    """
    return " ".join(html_text.split())

class TestLegalEndpoints:
    def test_privacy_returns_html(self):
        r = client.get("/privacy")
        assert r.status_code == 200
        assert "text/html" in r.headers["content-type"]
        assert "Privacy Policy" in r.text

    def test_privacy_names_every_processor_that_receives_data(self):
        """I-18. A policy that omits a processor is not a lesser policy, it is
        a false one — this page is linked from the paywall and is what App
        Review and an EU user read."""
        body = client.get("/privacy").text
        for processor in ("Railway", "Google", "Gemini", "TypeSafe", "TelemetryDeck",
                          "RevenueCat", "Telegram", "DeviceCheck", "Vercel"):
            assert processor in body, f"{processor} receives data but is not disclosed"

    def test_privacy_does_not_claim_data_is_unshared(self):
        """The pre-2026-09-03 wording said outright that nothing was shared
        with third parties, while photos were going to Google on every scan."""
        body = client.get("/privacy").text
        assert "except for the service providers below" in body

    def test_privacy_describes_what_telegram_actually_receives(self):
        """The paragraph said "never a device identifier, never anything that
        links a scan to a device or a person" — and five bot surfaces send a
        stable salted hash of the device's attestation key plus that device's
        scan count, activity dates and subscription state. A one-way hash is
        still a pseudonymous identifier, so the sentence was false.

        Pinned here because the claim and the code are in different files and
        nothing else connects them.
        """
        # The policy body is hard-wrapped, so a phrase that spans a line break
        # is not a substring of it. Every assertion here reads the prose, not
        # the layout.
        body = _prose(client.get("/privacy").text)
        assert "never a device identifier" not in body, (
            "the claim the bot contradicts is back")
        assert "one-way salted hash of your device's attestation key" in body
        for detail in ("scan count", "first and last activity dates",
                       "subscription state", "400 days"):
            assert detail in body, f"the policy no longer mentions {detail}"

    def test_the_stated_retention_is_the_retention_the_code_applies(self):
        """A number in a policy that nothing checks is a number that drifts."""
        from ops import notify
        body = _prose(client.get("/privacy").text)
        days = opsindex.INDEX_TTL // 86_400
        assert f"{days} days" in body, (
            f"the operator index keeps rows for {days} days; the policy says "
            f"something else")

    def test_privacy_states_what_a_scan_leaves_on_the_server(self):
        """It said "Photos and scan results are processed in real time and are
        not retained on our servers" while every scan was tallied for 35 days
        and each day's best finds, item name included, were shown to Pro
        subscribers as notable finds. The photo claim was true; the rest was
        not."""
        from ops import notify
        body = _prose(client.get("/privacy").text)
        assert "scan results are processed in real time" not in body
        assert f"{opsstats.STATS_TTL // 86_400} days after the day of the scan" in body
        assert "never the item name, the photo, or who scanned it" in body
        # "Keeps only what running the service needs" was not the whole story:
        # /post and /calendar hand the week's top finds, item names included,
        # to the model as grounding for social-media drafts (notify._post_text,
        # ideas.build_prompt).
        assert "only what running the service needs" not in body
        assert ("uses the week's highest-value scans, through Google's Gemini "
                "API, to draft ideas for SnapWorth's social-media posts") in body

    def test_privacy_discloses_the_device_tag_beside_each_tally(self):
        """/trends counts devices, not scans, so every category, brand and
        find in a day's tallies carries a tag per device for as long as the
        day does. "Without your device identifier" stayed literally true and
        told the reader nothing about it; the tag is disclosed on its own."""
        from security import auditlog
        from ops import notify
        body = _prose(client.get("/privacy").text)
        assert ("Beside each category, brand and highest-value scan we also keep "
                "a short tag for each device that scanned it") in body
        assert ("neither the device identifier itself nor the hash described "
                "under Telegram") in body
        # What the sentence says the tag is, and is not.
        tag = trends._trend_device("key-id")
        assert tag == auditlog.keyed_tag("trends", "key-id")
        assert tag not in auditlog.pseudonymise("key-id")

    def test_privacy_does_not_call_a_subscribers_device_id_unlinked(self):
        """The device id is stored with the signed purchase record, whose
        originalTransactionId follows the Apple ID; PrivacyInfo.xcprivacy
        declares that record linked. "Not linked to your identity", flat, sat
        four paragraphs above saying so."""
        body = _prose(client.get("/privacy").text)
        assert ("not linked to your identity, except that if you subscribe it "
                "is kept with Apple's record of your purchase") in body

    def test_the_operator_record_retention_counts_from_apples_last_word(self):
        """App Store notifications and status lookups rewrite the /subs row with
        a fresh `seen` and keep its device pseudonym (opsindex.index_subscription),
        and `_write_index` prunes on `seen`. So a subscriber who deleted the app
        but keeps renewing keeps that row: 400 days from the app's last visit is
        not what the code does."""
        from ops import notify
        body = _prose(client.get("/privacy").text)
        assert (f"for up to {opsindex.INDEX_TTL // 86_400} days after the device "
                "last uses the service or, for a subscription, after the app or "
                "Apple last tells us about it") in body

    def test_privacy_discloses_the_purchase_record_and_its_retention(self):
        """The app uploads Apple's signed transaction with the device id on
        every status refresh, and the server keeps it; neither policy said so."""
        from billing import entitlements
        body = _prose(client.get("/privacy").text)
        assert "Apple's signed record of your subscription purchase" in body
        days = entitlements.ENTITLEMENT_PROOF_TTL // 86_400
        assert days == entitlements.DEVICE_BINDING_TTL // 86_400
        assert f"for up to {days} days after the app last sends it" in body

    def test_privacy_discloses_referral_records(self):
        """A claimed invite links two devices for a year and more."""
        from billing import referral
        body = _prose(client.get("/privacy").text)
        assert "Once Invite a friend is available in the app" in body
        assert "whether or not you open it" in body
        assert f"up to {referral.RECORD_TTL // 86_400} days, so that each invite" in body

    def test_privacy_discloses_shared_sales(self):
        """Opt-in sale sharing (#224) keeps a record per sold flip for as long
        as RECORD_TTL says, and says what never leaves the phone."""
        from insights import outcomes
        body = _prose(client.get("/privacy").text)
        assert "If you turn on Share sale prices to improve estimates" in body
        assert f"Records are kept for up to {outcomes.RECORD_TTL // 86_400} days." in body
        assert ("It never sends the photo, the item's name, your notes, the price "
                "you paid, or your device identifier.") in body

    def test_privacy_describes_shared_sales_as_the_app_sends_and_deletes_them(self):
        """It said a shared sale carried "the marketplace", which no build has
        sent, and that un-marking deletes a record, which the app did only
        while sharing was on. The app now deletes on un-marking, on deleting
        the find, and on clearing history, with sharing on or off, and
        "Delete my shared sales" turns sharing off. The in-app copy pins the
        same sentences (`PrivacyPolicyDisclosureTests`)."""
        body = _prose(client.get("/privacy").text)
        assert "the price it sold for and its currency;" in body
        assert "marketplace" not in body
        assert ("Un-marking a sale, or deleting the item or your scan history from "
                "the app, deletes its record, even after you turn sharing off.") in body
        assert ("Delete my shared sales in Settings deletes every record your "
                "install sent and turns sharing off.") in body

    def test_web_and_in_app_policies_carry_the_same_date(self):
        """Two copies of one document. When the text changes, both dates move,
        or a reader of either copy cannot tell it changed.

        backend.yml runs this suite on a pull request that changes
        LegalView.swift, so moving the date in one copy and not the other is
        caught before merge. Only the date: a body edit that leaves both dates
        alone passes, and the phrase tests pin only the sentences they name.
        """
        import pathlib
        import re
        swift = (pathlib.Path(__file__).resolve().parents[2]
                 / "ios" / "SnapWorth" / "Views" / "Settings" / "LegalView.swift").read_text()
        match = re.search(r'enum PrivacyPolicy \{\s*static let updated = "([^"]+)"', swift)
        assert match, "PrivacyPolicy.updated moved; update this test"
        assert f"Last updated: {match.group(1)}" in client.get("/privacy").text

    def test_privacy_names_the_analytics_sdks_own_payload(self):
        """The enumeration stopped short of what the SDK actually attaches.

        Every signal also carries seven accessibility settings, six retention
        counters, the time zone, the screen resolution and scale, the CPU
        architecture and the orientation — none of it gated by anything the app
        sets. An enumeration that stops short of what is sent is a false
        statement, and this page and the in-app copy are two files that only a
        test connects.
        """
        body = _prose(client.get("/privacy").text)
        for detail in ("time zone", "screen size", "device orientation",
                       "Reduce Motion", "Bold Text", "preferred text size",
                       "how many separate days"):
            assert detail in body, (
                f"the analytics paragraph no longer names {detail}")

    def test_privacy_still_refuses_the_things_it_should(self):
        # Widening the disclosure must not have widened it past the truth.
        body = _prose(client.get("/privacy").text)
        assert "Never the photo" in body
        assert "never your name, email address or location" in body
        assert "not an advertising identifier" in body

    def test_terms_returns_html(self):
        r = client.get("/terms")
        assert r.status_code == 200
        assert "text/html" in r.headers["content-type"]
        assert "Terms of Service" in r.text

    def test_terms_do_not_name_an_offer_only_apple_controls(self):
        """These Terms promised "a 3-day free trial" as a flat fact. Nothing in
        this repository controls that — App Store Connect does. Change the
        offer there to a paid one, or remove it, and this page is a promise
        the app does not keep, with no deploy in between to catch it."""
        body = client.get("/terms").text
        assert "free trial" not in body.lower()
        # No "3-day", "3 days", "1 month" — any concrete offer length.
        assert re.search(r"\d+[\s-](day|week|month|year)", body, re.I) is None

    def test_terms_point_at_the_surface_that_knows_the_real_offer(self):
        """Dropping the claim is only safe if the page says where the truth
        is: the paywall reads the live offer from StoreKit, and the App Store
        confirms it before charging."""
        body = client.get("/terms").text
        assert "shown on the subscription screen" in body
        assert "before you are charged" in body
        assert "auto-renewing" in body


# ── POST /scan ────────────────────────────────────────────────────────────────

MOCK_RESPONSE_JSON = {
    "item_name": "Patagonia Better Sweater",
    "brand": "Patagonia",
    "category": "clothing",
    "condition_notes": "Good — light pilling",
    "est_value_low_usd": 45.0,
    "est_value_high_usd": 90.0,
    "confidence": "High",
    "sold_listings_count": 38,
    "listing_title": "Patagonia Better Sweater Fleece",
    "listing_description": "Great used condition.",
}

def _make_scan_request(content_type="image/jpeg", size=1024, device_id="test-device"):
    image_data = padded_image_bytes("JPEG", size)
    return client.post(
        "/scan",
        files={"file": ("scan.jpg", io.BytesIO(image_data), content_type)},
        headers={"x-device-id": device_id},
    )

class TestScanEndpoint:
    def setup_method(self):
        _rate_store.clear()
        _ip_rate_store.clear()

    def test_rejects_unsupported_file_type(self):
        r = client.post(
            "/scan",
            files={"file": ("doc.pdf", io.BytesIO(b"%PDF"), "application/pdf")},
            headers={"x-device-id": "test-device"},
        )
        assert r.status_code == 400
        assert "Unsupported" in r.json()["detail"]

    def test_rejects_empty_file(self):
        r = client.post(
            "/scan",
            files={"file": ("empty.jpg", io.BytesIO(b""), "image/jpeg")},
            headers={"x-device-id": "test-device"},
        )
        assert r.status_code == 400
        assert "Empty" in r.json()["detail"]

    def test_rejects_oversized_file(self):
        """11 MB is over the route's limit and under the request ceiling.

        So it reaches the route and gets copy the client actually renders.
        `AppError.from` maps 400 and 422 and has no 413 case at all, which is
        why `_read_capped` answers 400 — and why `MAX_REQUEST_BYTES` sits well
        above this rather than duplicating it.
        """
        big = io.BytesIO(b"\xff\xd8\xff" + b"\x00" * (11 * 1024 * 1024))
        r = client.post(
            "/scan",
            files={"file": ("big.jpg", big, "image/jpeg")},
            headers={"x-device-id": "test-device"},
        )
        assert r.status_code == 400
        assert "10 MB" in r.json()["detail"]

    def test_an_implausible_body_is_refused_before_it_is_read(self):
        """The gap `_read_capped` could not close.

        `_read_capped` bounds what the process will *hold*, but a route's
        parameters are resolved before its first statement runs — so Starlette
        had already received the whole multipart part and spooled it to a temp
        file by then. Auth, the rate limiter and the quota all sat behind an
        unbounded receive, on a single worker with no proxy body cap in front
        of it.

        Asserted from the declared `content-length` rather than by sending the
        bytes: the property is that nothing is read, so pushing 21 MB through
        the test client would measure the opposite of the point.
        """
        r = client.post(
            "/scan",
            headers={"x-device-id": "huge", "content-type": "image/jpeg",
                     "content-length": str(21 * 1024 * 1024)},
            content=b"",
        )
        assert r.status_code == 413
        assert "too large" in r.json()["detail"]
        # The middleware sits inside `security_headers`, so a refusal is still
        # a properly headed response.
        assert r.headers["X-Content-Type-Options"] == "nosniff"

    def test_a_malformed_content_length_is_refused_not_crashed(self):
        r = client.post(
            "/scan",
            headers={"x-device-id": "bad-len", "content-type": "image/jpeg",
                     "content-length": "not-a-number"},
            content=b"",
        )
        assert r.status_code in (400, 422), r.status_code

    def test_rate_limited_after_20_requests(self):
        mock_response = MagicMock()
        mock_response.text = json.dumps(MOCK_RESPONSE_JSON)
        with patch("main._model") as mock_model:
            mock_model.generate_content_async = AsyncMock(return_value=mock_response)
            for _ in range(20):
                _make_scan_request(device_id="rate-limit-test")
        r = _make_scan_request(device_id="rate-limit-test")
        assert r.status_code == 429

    def test_successful_scan_returns_correct_shape(self):
        mock_response = MagicMock()
        mock_response.text = json.dumps(MOCK_RESPONSE_JSON)
        with patch("main._model") as mock_model:
            mock_model.generate_content_async = AsyncMock(return_value=mock_response)
            r = _make_scan_request(device_id="shape-test")
        assert r.status_code == 200
        data = r.json()
        for field in ["item_name", "brand", "category", "condition_notes",
                      "est_value_low_usd", "est_value_high_usd",
                      "confidence", "listing_title", "listing_description"]:
            assert field in data, f"missing field: {field}"
        # Retired with #49: never real, never to return under this name.
        assert "sold_listings_count" not in data

    def test_inverted_values_are_swapped(self):
        inverted = {**MOCK_RESPONSE_JSON, "est_value_low_usd": 90.0, "est_value_high_usd": 45.0}
        mock_response = MagicMock()
        mock_response.text = json.dumps(inverted)
        with patch("main._model") as mock_model:
            mock_model.generate_content_async = AsyncMock(return_value=mock_response)
            r = _make_scan_request(device_id="swap-test")
        data = r.json()
        assert data["est_value_low_usd"] < data["est_value_high_usd"]
        assert data["est_value_low_usd"] == 45.0
        assert data["est_value_high_usd"] == 90.0

    def test_equal_values_are_spread(self):
        equal = {**MOCK_RESPONSE_JSON, "est_value_low_usd": 50.0, "est_value_high_usd": 50.0}
        mock_response = MagicMock()
        mock_response.text = json.dumps(equal)
        with patch("main._model") as mock_model:
            mock_model.generate_content_async = AsyncMock(return_value=mock_response)
            r = _make_scan_request(device_id="spread-test")
        data = r.json()
        assert data["est_value_low_usd"] < data["est_value_high_usd"]

    def test_gemini_failure_returns_502(self):
        with patch("main._model") as mock_model:
            mock_model.generate_content_async = AsyncMock(side_effect=Exception("API error"))
            r = _make_scan_request(device_id="fail-test")
        assert r.status_code == 502

    def test_malformed_json_from_gemini_returns_502(self):
        # An unparseable upstream reply is an upstream failure, not a bug in this
        # service, so it surfaces as 502. One reformat retry runs first.
        mock_response = MagicMock()
        mock_response.text = "I cannot identify this item."
        with patch("main._model") as mock_model:
            mock_model.generate_content_async = AsyncMock(return_value=mock_response)
            r = _make_scan_request(device_id="malformed-test")
        assert r.status_code == 502

    def test_accepts_png(self):
        mock_response = MagicMock()
        mock_response.text = json.dumps(MOCK_RESPONSE_JSON)
        with patch("main._model") as mock_model:
            mock_model.generate_content_async = AsyncMock(return_value=mock_response)
            r = client.post(
                "/scan",
                files={"file": ("scan.png", io.BytesIO(VALID_PNG), "image/png")},
                headers={"x-device-id": "png-test"},
            )
        assert r.status_code == 200

    def test_scan_logs_say_how_it_went_never_what_it_found(self, caplog):
        """"scan ok" logged the item name and the estimate beside the device's
        pseudonym on every scan, and the declined and no-price lines logged the
        name under a request id that "scan start" ties to the device. /privacy
        says scan content is kept in the day's tallies, without the device."""
        found = {**MOCK_RESPONSE_JSON, "item_name": "Signed Jordan card to Maria"}
        declined = {**MOCK_RESPONSE_JSON, "item_name": "Maria's birthday cake",
                    "category": "other", "est_value_low_usd": 0,
                    "est_value_high_usd": 0, "worst_case_price_usd": 0,
                    "quick_sale_price_usd": 0, "expected_price_usd": 0,
                    "best_case_price_usd": 0}
        unpriced = {k: v for k, v in found.items() if not k.endswith("_usd")}
        statuses = []
        with caplog.at_level("INFO", logger="snapworth"):
            for i, reply in enumerate((found, declined, unpriced)):
                mock_response = MagicMock()
                mock_response.text = json.dumps(reply)
                with patch("main._model") as mock_model:
                    mock_model.generate_content_async = AsyncMock(return_value=mock_response)
                    statuses.append(_make_scan_request(device_id=f"log-test-{i}").status_code)
        assert statuses == [200, 422, 502], "each path must actually run"

        messages = {r.getMessage() for r in caplog.records}
        assert {"scan ok", "scan declined: not a resalable object",
                "scan produced no usable price"} <= messages
        for record in caplog.records:
            for field in ("item", "value_low", "value_high", "expected"):
                assert not hasattr(record, field), (
                    f"{record.getMessage()!r} logs {field}")
            assert "Maria" not in str(record.__dict__), (
                f"{record.getMessage()!r} logs what was scanned")

    def test_an_unreadable_scan_logs_the_reply_shape_not_its_content(self, caplog):
        """The unparseable-after-reformat line logged the first 200 characters
        of the reply, which under v2 open with the item name, under the
        request id "scan start" ties to the device's pseudonym."""
        truncated = MagicMock()
        truncated.text = '{"item_name": "Signed Jordan card to Maria", "brand": "Nik'
        garbled = MagicMock()
        garbled.text = "I cannot reformat that."
        with caplog.at_level("INFO", logger="snapworth"):
            with patch("main._model") as mock_model:
                mock_model.generate_content_async = AsyncMock(side_effect=[truncated, garbled])
                r = _make_scan_request(device_id="log-test-unreadable")
        assert r.status_code == 502
        unreadable = [rec for rec in caplog.records
                      if rec.getMessage() == "scan unparseable after reformat"]
        assert unreadable, "the path must actually run"
        assert not hasattr(unreadable[0], "raw_prefix")
        assert getattr(unreadable[0], "keys_seen") == ["item_name", "brand"]
        for record in caplog.records:
            assert "Maria" not in str(record.__dict__), (
                f"{record.getMessage()!r} logs what was scanned")


# ── POST /listing (Snap → Sell) ───────────────────────────────────────────────

MOCK_LISTING_JSON = {
    "title": "Patagonia Better Sweater Fleece 1/4-Zip Medium",
    "description": "Classic Patagonia in good used condition. Light pilling, no stains.",
    "listing_price": 75.0,
    "negotiation_floor": 55.0,
    "category": "Men's Clothing",
}


def _listing_body(**overrides):
    body = {
        "item_name": "Patagonia Better Sweater",
        "brand": "Patagonia",
        "category": "clothing",
        "condition": "good",
        "price_low_usd": 45.0,
        "price_likely_usd": 68.0,
        "price_high_usd": 90.0,
        "marketplace": "ebay",
        "currency": "USD",
    }
    body.update(overrides)
    return body


def _pro_headers(subject: str) -> dict:
    """Auth header for a subject the entitlement cache reports as Pro.

    `/listing` is a Pro-only endpoint, and `require_auth` re-reads the tier from
    the entitlement cache rather than trusting the token claim, so the cache has
    to be seeded — minting a `tier="pro"` token alone is not enough.
    """
    ent = Entitlement(
        tier="pro",
        product_id="com.snapworth.yearly",
        expires_at=int(time.time()) + 86_400,
        original_transaction_id=f"txn-{subject}",
        environment="Production",
    )
    asyncio.run(auth.deps.cache.set(f"ent:{subject}", ent.to_json(), 3600))
    assert auth.deps.signer is not None   # set by the build_deps/conftest fixture
    token, _ = auth.deps.signer.mint(subject, tier="pro")
    return {"Authorization": f"Bearer {token}"}


def _post_listing(device_id="listing-test", *, pro=True, **overrides):
    headers = {"x-device-id": device_id}
    if pro:
        # Rate limits key on `principal.subject`, so the subject must track the
        # device id for the per-caller rate-limit test to still isolate.
        headers |= _pro_headers(f"pro-{device_id}")
    return client.post("/listing", json=_listing_body(**overrides), headers=headers)


class TestListingEndpoint:
    def setup_method(self):
        _rate_store.clear()
        _ip_rate_store.clear()

    @staticmethod
    def _mock(text):
        m = MagicMock()
        m.text = text
        return m

    def test_successful_listing_shape(self):
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
            r = _post_listing()
        assert r.status_code == 200
        data = r.json()
        for f in ["title", "description", "listing_price", "negotiation_floor", "category"]:
            assert f in data, f"missing field: {f}"

    def test_a_flagged_claim_is_replaced_before_the_listing_leaves(self, monkeypatch):
        """#353: the claim check runs on the endpoint's own draft, after the
        validator, and its swap is what the client receives."""
        import httpx
        from scan import listingclaims
        from scan import typesafe

        monkeypatch.setenv(listingclaims.FLAG_ENV, "true")
        monkeypatch.setenv("TYPESAFE_API_KEY", "test-key")
        monkeypatch.setattr(typesafe, "_client", httpx.AsyncClient(
            base_url="https://api.typesafe.test",
            transport=httpx.MockTransport(lambda request: httpx.Response(200, json={
                "answers": {"authenticity": {"type": "noul", "noul": 0.1},
                            "condition": {"type": "noul", "noul": 0.9}}}))))
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
            r = _post_listing()
        assert r.status_code == 200
        fallback = main._fallback_listing(main.ListingRequest(**_listing_body()))
        assert (r.json()["title"], r.json()["description"]) == \
            (fallback.title, fallback.description)
        assert r.json()["listing_price"] == MOCK_LISTING_JSON["listing_price"]

    def test_all_supported_marketplaces_accepted(self):
        # Every key the app's `Marketplace` sends, named, so a dropped entry
        # fails here rather than as a 400 on a phone.
        app_keys = {"ebay", "poshmark", "mercari", "depop", "vinted", "facebook", "olx",
                    "xianyu", "kleinanzeigen", "leboncoin", "wallapop", "subito",
                    "marktplaats", "mercari_jp"}
        assert main.SUPPORTED_MARKETPLACES == app_keys
        for mkt in sorted(app_keys):
            _rate_store.clear()
            _ip_rate_store.clear()
            with patch("main._model") as mm:
                mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
                r = _post_listing(marketplace=mkt)
            assert r.status_code == 200, mkt

    def test_outcomes_know_every_listing_marketplace(self):
        """A sale recorded against a marketplace the listing endpoint writes for
        must not be refused as unknown."""
        from insights import outcomes
        assert outcomes.MARKETPLACES == main.SUPPORTED_MARKETPLACES

    def test_single_country_marketplaces_name_their_language(self):
        for mkt, language in [("leboncoin", "FRENCH"), ("wallapop", "SPANISH"),
                              ("subito", "ITALIAN"), ("marktplaats", "DUTCH"),
                              ("mercari_jp", "JAPANESE")]:
            prompt = main._listing_prompt(main.ListingRequest(**_listing_body(marketplace=mkt)))
            assert f"IN {language}" in prompt, mkt

    def test_mercari_japan_titles_are_capped_at_forty(self):
        long_title = "ヴィンテージ " * 20
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(
                {**MOCK_LISTING_JSON, "title": long_title})))
            r = _post_listing(marketplace="mercari_jp")
        assert r.status_code == 200
        assert 0 < len(r.json()["title"]) <= 40
        req = main.ListingRequest(**_listing_body(marketplace="mercari_jp", item_name="x" * 120))
        assert len(main._fallback_listing(req).title) <= 40
        assert "under 40 chars" in main._listing_prompt(req)

    def test_mercari_us_titles_keep_eighty(self):
        req = main.ListingRequest(**_listing_body(marketplace="mercari", item_name="x" * 120))
        assert len(main._fallback_listing(req).title) == 80

    def test_unsupported_marketplace_rejected(self):
        r = _post_listing(marketplace="craigslist")
        assert r.status_code == 400
        assert "Unsupported" in r.json()["detail"]

    # ── Entitlement gate ─────────────────────────────────────────────────────
    # Snap → Sell is a Pro feature. Before this gate existed the endpoint was
    # reachable by any caller who could attest, making the paywall client-side
    # only and leaving an unmetered path to the AI provider.

    def test_free_tier_denied_with_402(self):
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(
                return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
            r = _post_listing(pro=False)
        assert r.status_code == 402
        assert "Pro" in r.json()["detail"]

    def test_free_tier_never_reaches_the_model(self):
        """The gate must run *before* the paid dependency, not after."""
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(
                return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
            _post_listing(pro=False)
            mm.generate_content_async.assert_not_awaited()

    def test_validation_errors_still_precede_the_gate(self):
        """A malformed request is a 400 regardless of tier — don't leak the
        paywall as the answer to every bad request."""
        r = _post_listing(pro=False, marketplace="craigslist")
        assert r.status_code == 400

    def test_marketplace_case_insensitive(self):
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
            r = _post_listing(marketplace="eBay")
        assert r.status_code == 200

    def test_gemini_failure_returns_502(self):
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(side_effect=Exception("API down"))
            r = _post_listing()
        assert r.status_code == 502

    def test_malformed_json_falls_back_not_errors(self):
        # A garbled model reply must yield a usable listing, never a blank or 500.
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock("sorry, I can't do that"))
            r = _post_listing()
        assert r.status_code == 200
        data = r.json()
        assert data["title"]
        assert data["listing_price"] > 0
        assert "Patagonia" in data["title"]

    def test_a_prompt_level_block_from_the_real_sdk_falls_back(self):
        """Read as an empty reply, the SDK's no-candidates block answered 502
        after a retry instead of the deterministic listing a block gets."""
        from google.genai import types
        blocked = types.GenerateContentResponse.model_validate(
            {"promptFeedback": {"blockReason": "PROHIBITED_CONTENT"}})
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=blocked)
            r = _post_listing()
        assert r.status_code == 200
        assert "Patagonia" in r.json()["title"]
        assert mm.generate_content_async.await_count == 1

    def test_listing_logs_never_carry_the_reply_or_the_prices(self, caplog):
        """The parse-error line printed 200 characters of the model's title and
        description, and "listing ok" logged the ask and floor beside the
        device's pseudonym: a per-device record of what someone is selling."""
        garbled = 'Sure! {"title": "Signed Jordan card to Maria", "description": '
        with caplog.at_level("INFO", logger="snapworth"):
            with patch("main._model") as mm:
                mm.generate_content_async = AsyncMock(return_value=self._mock(garbled))
                assert _post_listing(device_id="listing-log-1").status_code == 200
                mm.generate_content_async = AsyncMock(
                    return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
                assert _post_listing(device_id="listing-log-2").status_code == 200
        messages = [r.getMessage() for r in caplog.records]
        assert any(m.startswith("listing json parse error") for m in messages)
        assert "listing ok" in messages
        for record in caplog.records:
            assert "Maria" not in record.getMessage()
            assert "Maria" not in str(record.__dict__)
            if record.getMessage() == "listing ok":
                assert not hasattr(record, "ask") and not hasattr(record, "floor")

    def test_floor_never_exceeds_ask(self):
        bad = {**MOCK_LISTING_JSON, "listing_price": 40.0, "negotiation_floor": 80.0}
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(bad)))
            r = _post_listing()
        data = r.json()
        assert data["negotiation_floor"] <= data["listing_price"]

    def _listed(self, reply: dict, **req):
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(reply)))
            r = _post_listing(**req)
        assert r.status_code == 200
        return r.json()

    def test_an_ask_far_above_the_valuation_is_not_served(self):
        """Reproduced: an ask of 450 over a floor of 300 on a $4–$14 item went
        through, because only floor <= ask was checked. The deterministic
        listing's prices are used instead of the model's."""
        data = self._listed({**MOCK_LISTING_JSON, "listing_price": 450.0,
                             "negotiation_floor": 300.0},
                            price_low_usd=4.0, price_likely_usd=9.0, price_high_usd=14.0)
        assert data["listing_price"] == 9.0
        assert data["negotiation_floor"] == 4.0

    def test_an_ask_below_the_valuation_is_not_served(self):
        data = self._listed({**MOCK_LISTING_JSON, "listing_price": 20.0,
                             "negotiation_floor": 15.0})
        assert data["listing_price"] == 68.0      # the request's typical price
        assert data["negotiation_floor"] == 45.0  # the request's low end

    def test_negotiating_room_inside_the_bounds_is_kept(self):
        # Ask up to 1.25× the high end, floor down to 0.8× the low end.
        data = self._listed({**MOCK_LISTING_JSON, "listing_price": 110.0,
                             "negotiation_floor": 37.0})
        assert (data["listing_price"], data["negotiation_floor"]) == (110.0, 37.0)

    def test_a_floor_far_below_the_valuation_is_not_served(self):
        data = self._listed({**MOCK_LISTING_JSON, "negotiation_floor": 5.0})
        assert data["listing_price"] == 75.0
        assert data["negotiation_floor"] == 45.0

    def test_missing_prices_repaired_from_request(self):
        partial = {"title": "Nice item", "description": "Good stuff", "category": "x",
                   "listing_price": 0, "negotiation_floor": 0}
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(partial)))
            r = _post_listing()
        data = r.json()
        assert data["listing_price"] > 0
        assert data["negotiation_floor"] > 0

    def test_invalid_condition_defaults_to_good(self):
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
            r = _post_listing(condition="pristine")
        assert r.status_code == 200

    def test_missing_required_field_is_422(self):
        body = _listing_body()
        del body["item_name"]
        r = client.post("/listing", json=body, headers={"x-device-id": "listing-422"})
        assert r.status_code == 422

    def test_rate_limited_after_its_cap(self):
        # 60 since /listing got a bucket of its own, the size of the address
        # cap (test_rate_buckets.TestADraftIsRefusedOnlyWithScanning).
        with patch("main._model") as mm:
            mm.generate_content_async = AsyncMock(return_value=self._mock(json.dumps(MOCK_LISTING_JSON)))
            for _ in range(main.LISTING_RATE_MAX_REQUESTS):
                _post_listing(device_id="listing-rate")
            r = _post_listing(device_id="listing-rate")
        assert r.status_code == 429


class TestProbeDoesNotTouchModelHealth:
    """A synthetic probe (the bot's /checkup) must never page about an outage.

    `_ModelHealth` is derived from real traffic by design. The first probe
    asked a thinking model for "OK" in 16 tokens, got an empty reply, and was
    one more tap away from flipping /health to degraded and sending a 🔴
    alert while every real scan succeeded.
    """

    def test_probe_failure_leaves_health_alone(self):
        import asyncio
        from unittest.mock import AsyncMock, patch

        from scan import aiconfig
        import main
        health = main._ModelHealth()
        with patch.object(main, "_model_health", health), patch("main._model") as model:
            model.generate_content_async = AsyncMock(side_effect=Exception("empty text"))
            with pytest.raises(aiconfig.ModelUnavailable):
                asyncio.run(main._generate_with_retry("probe", label="probe", record_health=False))
            assert health.consecutive_failures == 0 and health.healthy
            # The default path still records, so a real failure is still seen.
            with pytest.raises(aiconfig.ModelUnavailable):
                asyncio.run(main._generate_with_retry("scan", label="scan"))
            assert health.consecutive_failures == 1

    def test_bot_generate_passes_probe_through(self):
        import asyncio
        from unittest.mock import AsyncMock, patch

        import main
        seen = {}

        async def fake(contents, *, label, max_tokens=None, record_health=True):
            seen.update(label=label, record_health=record_health, max_tokens=max_tokens)
            return '{"ok": true}', {}
        with patch.object(main, "_generate_with_retry", AsyncMock(side_effect=fake)):
            assert asyncio.run(main._bot_generate("p", 1024, probe=True)) == '{"ok": true}'
            assert seen == {"label": "probe", "record_health": False, "max_tokens": 1024}
            asyncio.run(main._bot_generate("p", 2048))
            assert seen["label"] == "ideas" and seen["record_health"] is True


class TestScanAccounting:
    """What the operator's per-scan numbers are divided by, and labelled with.

    Both defects here were invisible by construction: neither changes a
    response, and both only show up as a rate that drifts for no visible
    reason.
    """

    @staticmethod
    def _priceless_response():
        """A model reply the parser accepts and that carries no price."""
        from unittest.mock import MagicMock
        body = {k: v for k, v in MOCK_RESPONSE_JSON.items()
                if k not in {"est_value_low_usd", "est_value_high_usd"}}
        response = MagicMock()
        response.text = json.dumps(body)
        return response

    def test_a_bot_test_photo_is_not_filed_as_a_user_scan_failure(self, monkeypatch):
        """`operation` was the literal "scan" on the no-price path.

        Every sibling on that path is gated on `count` — the safety-block
        counter, the Telegram failure tally — because `count=False` means the
        operator is testing the service through the bot. This one metric was
        not, so an operator's own test photo was recorded as a user's scan
        failing: the number that decides whether the AI provider looks broken.
        """
        import asyncio

        import main
        from fastapi import HTTPException
        calls: list[dict] = []
        monkeypatch.setattr(main.metrics.model_calls, "inc",
                            lambda **kw: calls.append(kw))

        with patch("main._model") as model:
            model.generate_content_async = AsyncMock(
                return_value=self._priceless_response())
            for count in (True, False):
                calls.clear()
                with pytest.raises(HTTPException):
                    asyncio.run(main._analyse(
                        padded_image_bytes("JPEG", 1024), "image/jpeg",
                        subject="op", device_short="op", count=count))
                no_price = [c for c in calls if c.get("outcome") == "no_price"]
                assert len(no_price) == 1
                assert no_price[0]["operation"] == ("scan" if count else "bot_scan"), \
                    "the bot's own test photo must not be labelled a user scan"

    def test_a_bot_test_photo_of_a_non_item_is_labelled_as_the_bot(self, monkeypatch):
        """The same hardcoded "scan", on the not-resalable path beside it."""
        import asyncio

        import main
        from fastapi import HTTPException
        calls: list[dict] = []
        monkeypatch.setattr(main.metrics.model_calls, "inc",
                            lambda **kw: calls.append(kw))
        declined = MagicMock()
        declined.text = json.dumps({
            **MOCK_RESPONSE_JSON, "category": "other",
            "est_value_low_usd": 0, "est_value_high_usd": 0,
            "worst_case_price_usd": 0, "quick_sale_price_usd": 0,
            "expected_price_usd": 0, "best_case_price_usd": 0,
            "uncertainty_factors": ["This is a photograph of food"]})

        with patch("main._model") as model:
            model.generate_content_async = AsyncMock(return_value=declined)
            with pytest.raises(HTTPException) as refused:
                asyncio.run(main._analyse(
                    padded_image_bytes("JPEG", 1024), "image/jpeg",
                    subject="op", device_short="op", count=False))
        assert refused.value.status_code == 422
        outcome = [c for c in calls if c.get("outcome") == "not_resalable"]
        assert [c["operation"] for c in outcome] == ["bot_scan"]

    def test_a_scan_the_client_abandoned_still_counts_as_a_scan(self, monkeypatch):
        """It is billed, so it belongs in the denominator of $/scan.

        The allowance is handed back — the user never saw a result — but the
        model call happened and was paid for. It used to land in no column at
        all: not a completion, not a failure, so the cost stayed in the
        numerator and vanished from the divisor, and $/scan drifted up with
        nothing to point at.

        `count_scan`, not `scan_completed`: the latter would also post the find
        to the operator feed and tally it into the day's top categories, for a
        find nobody ever saw.
        """
        import main
        from ops import notify
        counted: list[str] = []
        completed: list[dict] = []
        monkeypatch.setattr(opsstats, "count_scan", lambda tier: counted.append(tier))
        monkeypatch.setattr(notify, "scan_completed", lambda **kw: completed.append(kw))

        mock_response = MagicMock()
        mock_response.text = json.dumps(MOCK_RESPONSE_JSON)
        _rate_store.clear()
        _ip_rate_store.clear()
        with patch("main._model") as model:
            model.generate_content_async = AsyncMock(return_value=mock_response)
            with patch("starlette.requests.Request.is_disconnected",
                       new=AsyncMock(return_value=True)):
                r = _make_scan_request(device_id="gone-before-the-result")

        assert r.status_code == 200, "the response is still returned"
        assert counted == ["free"], "the billed call is in the denominator"
        assert completed == [], "and not announced as a find the user saw"


class TestRepeatedSafetyBlocks:
    """Blocked photos are counted per device; past the threshold the device is
    refused for the day before the model is even called."""

    @staticmethod
    def _blocked_response():
        from unittest.mock import MagicMock, PropertyMock
        response = MagicMock()
        type(response).text = PropertyMock(side_effect=ValueError("no candidates"))
        finish = MagicMock()
        finish.name = "SAFETY"
        response.candidates = [MagicMock(finish_reason=finish)]
        return response

    def test_pause_after_threshold(self, monkeypatch):
        from unittest.mock import AsyncMock, patch

        import main
        from core.cache import InMemoryCache, ResilientCache
        monkeypatch.setattr(main, "_cache", ResilientCache(None, InMemoryCache()))
        monkeypatch.setattr(main, "SAFETY_BLOCKS_BEFORE_PAUSE", 2)
        _rate_store.clear()
        _ip_rate_store.clear()
        with patch("main._model") as model:
            model.generate_content_async = AsyncMock(return_value=self._blocked_response())
            first = _make_scan_request(device_id="abuser")
            second = _make_scan_request(device_id="abuser")
            third = _make_scan_request(device_id="abuser")
            other = _make_scan_request(device_id="bystander")
        # Two blocks: each a neutral 422, each a model call.
        assert (first.status_code, second.status_code) == (422, 422)
        assert "couldn't be analysed" in first.json()["detail"]
        # Third: refused before the model, with a reason the user can act on —
        # and carried on a status the client actually renders.
        assert third.status_code == 422
        assert "paused for 24 hours" in third.json()["detail"]
        assert model.generate_content_async.await_count == 3, "the paused scan never reached the model"
        # Another device is unaffected.
        assert other.status_code == 422

    def test_the_pause_carries_a_status_the_client_renders(self, monkeypatch):
        """A refusal the user cannot read is the same as no refusal.

        The copy here is the whole point of the pause: it says how long, and
        why, so the user stops retrying. `AppError.from` maps 422 to
        `.unusablePhoto(detail)` and shows the backend's words verbatim; it has
        no 403 case at all, so a 403 fell through to `.unknown`, whose fixed
        copy is "Something went wrong. Please try again." — an invitation to do
        the exact thing the pause exists to stop, for a day.

        Asserted as an equality against the single blocked photo rather than as
        a bare `== 422`: what matters is that both refusals travel on the one
        client mapping for "the server looked at it and could not use it", not
        which number that mapping happens to be.
        """
        from unittest.mock import AsyncMock, patch

        import main
        from core.cache import InMemoryCache, ResilientCache
        monkeypatch.setattr(main, "_cache", ResilientCache(None, InMemoryCache()))
        monkeypatch.setattr(main, "SAFETY_BLOCKS_BEFORE_PAUSE", 1)
        _rate_store.clear()
        _ip_rate_store.clear()
        with patch("main._model") as model:
            model.generate_content_async = AsyncMock(return_value=self._blocked_response())
            blocked = _make_scan_request(device_id="paused-copy")
            paused = _make_scan_request(device_id="paused-copy")
        assert paused.status_code == blocked.status_code
        assert "paused for 24 hours" in paused.json()["detail"]
        assert model.generate_content_async.await_count == 1, \
            "the paused scan never reached the model"

    def test_disabled_by_zero(self, monkeypatch):
        from unittest.mock import AsyncMock, patch

        import main
        from core.cache import InMemoryCache, ResilientCache
        monkeypatch.setattr(main, "_cache", ResilientCache(None, InMemoryCache()))
        monkeypatch.setattr(main, "SAFETY_BLOCKS_BEFORE_PAUSE", 0)
        _rate_store.clear()
        _ip_rate_store.clear()
        with patch("main._model") as model:
            model.generate_content_async = AsyncMock(return_value=self._blocked_response())
            codes = [_make_scan_request(device_id="off").status_code for _ in range(4)]
        assert codes == [422, 422, 422, 422]

    def test_a_prompt_level_block_from_the_real_sdk_counts_toward_the_pause(self, monkeypatch):
        """google-genai answers an input-level block with no candidates and a
        `.text` of None, never an exception. Read as an empty reply, it was
        retried, answered 502 "try again", marked the model unhealthy (paging
        the operator about an outage that was not one) and never counted
        toward this pause — the case the pause exists for."""
        from unittest.mock import AsyncMock, patch

        from google.genai import types

        import main
        from core.cache import InMemoryCache, ResilientCache
        monkeypatch.setattr(main, "_cache", ResilientCache(None, InMemoryCache()))
        monkeypatch.setattr(main, "_model_health", main._ModelHealth())
        monkeypatch.setattr(main, "SAFETY_BLOCKS_BEFORE_PAUSE", 2)
        _rate_store.clear()
        _ip_rate_store.clear()
        blocked = types.GenerateContentResponse.model_validate(
            {"promptFeedback": {"blockReason": "PROHIBITED_CONTENT"}})
        with patch("main._model") as model:
            model.generate_content_async = AsyncMock(return_value=blocked)
            first = _make_scan_request(device_id="sdk-block")
            second = _make_scan_request(device_id="sdk-block")
            third = _make_scan_request(device_id="sdk-block")
        assert (first.status_code, second.status_code) == (422, 422)
        assert first.json()["code"] == "photo_unusable"
        assert "paused for 24 hours" in third.json()["detail"]
        assert model.generate_content_async.await_count == 2, "a block is never retried"
        assert main._model_health.healthy, "a block is not an outage"


class TestTrendsEndpoint:
    """The tier split is decided from the verified principal, not the client."""

    def _seed(self):
        import asyncio
        import json as _json
        from datetime import datetime, timedelta, timezone

        from ops import notify
        from core.cache import InMemoryCache, ResilientCache
        # Only notify's cache is involved; main._cache is deliberately left
        # alone, since assigning a memory-backed one there makes /health report
        # "degraded" for every later test in the process.
        cache = ResilientCache(None, InMemoryCache())
        notify.configure(cache)
        # Yesterday: `trends()` windows end yesterday, because comparing a
        # partial today against seven whole days leaned every category down.
        day = (datetime.now(timezone.utc) - timedelta(days=1)).strftime("%Y%m%d")
        asyncio.run(cache.set(
            opsstats.stat_key(day, "top"),
            _json.dumps({"cats": {"clothing": 9}, "brands": {"Nike": 6},
                         "finds": [{"n": "Carhartt Detroit Jacket", "c": "clothing",
                                    "lo": 60, "hi": 100, "d": ["d1", "d2", "d3"]}] * 3,
                         # Three devices behind each row: the floor counts
                         # devices as well as scans.
                         "cat_devices": {"clothing": ["d1", "d2", "d3"]},
                         "brand_devices": {"Nike": ["d1", "d2", "d3"]}}), 600))
        return cache

    def test_free_caller_gets_counts_without_finds(self):
        self._seed()
        r = client.get("/trends", headers={"x-device-id": "trends-free"})
        assert r.status_code == 200
        body = r.json()
        assert body["categories"][0]["name"] == "clothing"
        assert body["notable_finds"] == []
        assert body["categories"][0]["average_estimate"] is None

    def test_response_never_carries_a_device_or_a_photo(self):
        self._seed()
        body = client.get("/trends", headers={"x-device-id": "trends-shape"}).json()
        assert set(body) == {"days", "scans", "categories", "brands", "notable_finds"}
        for row in body["categories"] + body["brands"]:
            assert set(row) <= {"name", "count", "change_pct", "average_estimate"}


# ── POST /apple/notifications ────────────────────────────────────────────────
#
# Unauthenticated by necessity — Apple has no bearer token to present. What
# makes that safe is that the body is a JWS verified against Apple's pinned
# root and our bundle ID, so the rejection paths below are the security of this
# endpoint, not an edge case of it.

_HERE = os.path.dirname(os.path.abspath(__file__))
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)

from billing import entitlements as _entitlements  # noqa: E402
from core.cache import InMemoryCache, ResilientCache  # noqa: E402
from test_appstorenotify import make_notification  # noqa: E402
from test_entitlements import build_chain  # noqa: E402


class TestAppleNotifications:

    @pytest.fixture
    def pinned(self, monkeypatch):
        from cryptography.hazmat.primitives import serialization
        leaf_key, chain = build_chain()
        monkeypatch.setattr(_entitlements, "APPLE_ROOT_CA_G3_PEM",
                            chain[-1].public_bytes(serialization.Encoding.PEM))
        monkeypatch.setattr(main, "_cache", ResilientCache(None, InMemoryCache()))
        return leaf_key, chain

    # ── A refund has to actually take the access away ───────────────────────
    #
    # This endpoint verified the REFUND, pushed the operator a Telegram
    # message, and touched no entitlement state. With a proof store in place,
    # not revoking *is* granting: the pre-refund JWS keeps verifying, a refund
    # does not move `expiresDate`, and `_rederive` re-cached Pro from it on
    # every miss for the rest of the paid term.

    @pytest.fixture
    def entitlement_store(self, monkeypatch):
        """A real service on an in-memory cache, wired where the app looks."""
        from security import auth as _auth
        store = _entitlements.EntitlementService(
            ResilientCache(None, InMemoryCache()),
            "eu.snapworth.app", ["com.snapworth.yearly", "com.snapworth.monthly"])
        monkeypatch.setattr(_auth.deps, "entitlements", store)
        return store

    def test_a_refund_withdraws_pro_from_the_access_path(
            self, pinned, entitlement_store):
        from test_entitlements import make_jws, valid_payload
        leaf_key, chain = pinned
        payload = valid_payload()

        # A subscriber checked in, so the server holds a proof for them.
        assert (asyncio.run(entitlement_store.record(
            "refunded-subject", make_jws(payload, leaf_key, chain)))).tier == "pro"

        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(
                leaf_key, chain, notification_type="REFUND",
                uuid="aaaaaaaa-1111-2222-3333-444444444444",
                revocationDate=int(time.time() * 1000),
                originalTransactionId=payload["originalTransactionId"])})
        assert r.status_code == 200

        # The short entry lapses, as it does every 24h in production.
        asyncio.run(entitlement_store._cache.delete("ent:refunded-subject"))

        assert (asyncio.run(entitlement_store.current(
            "refunded-subject"))).tier == "free", (
            "the refunded subscriber is still being re-derived as Pro")

    def test_a_refund_during_a_redis_outage_is_refused_so_apple_retries(
            self, pinned, monkeypatch):
        """The tombstone write is `required`, so an outage is a 503, not a 200.

        Every other test here runs on a cache where memory is authoritative,
        which is exactly the one configuration where writing the tombstone to
        memory is right. Production has `REDIS_URL` set: there, the unflagged
        write degraded to this replica's memory, the handler answered 200, and
        Apple — which does not redeliver a 2xx — never sent it again. The
        tombstone was invisible to `_is_revoked` after recovery and gone at the
        next deploy.
        """
        from security import auth as _auth
        from test_entitlements import make_jws, valid_payload

        class _Flaky(InMemoryCache):
            """Redis that can be unplugged: every call raises while `down`."""
            down = False

            async def _guard(self):
                if self.down:
                    raise ConnectionError("redis is down")

            async def get(self, *a, **k):
                await self._guard()
                return await super().get(*a, **k)

            async def set(self, *a, **k):
                await self._guard()
                return await super().set(*a, **k)

            async def add(self, *a, **k):
                await self._guard()
                return await super().add(*a, **k)

            async def delete(self, *a, **k):
                await self._guard()
                return await super().delete(*a, **k)

        redis = _Flaky()
        durable = ResilientCache(redis, InMemoryCache(), configured=True)
        store = _entitlements.EntitlementService(
            durable, "eu.snapworth.app",
            {"com.snapworth.yearly", "com.snapworth.monthly"})
        monkeypatch.setattr(_auth.deps, "entitlements", store)
        monkeypatch.setattr(main, "_cache", durable)

        leaf_key, chain = pinned
        payload = valid_payload()
        assert asyncio.run(store.record(
            "outage-subject", make_jws(payload, leaf_key, chain))).tier == "pro"

        refund = make_notification(
            leaf_key, chain, notification_type="REFUND",
            uuid="dddddddd-1111-2222-3333-444444444444",
            revocationDate=int(time.time() * 1000),
            originalTransactionId=payload["originalTransactionId"])

        redis.down = True
        r = client.post("/apple/notifications", json={"signedPayload": refund})
        assert r.status_code == 503, (
            "a refund whose tombstone was not stored durably must not be "
            "acknowledged — Apple does not redeliver a 200")

        # Redis comes back and Apple redelivers. The retry must do the work,
        # not land on the idempotency marker the failed attempt claimed.
        redis.down = False
        r = client.post("/apple/notifications", json={"signedPayload": refund})
        assert r.status_code == 200
        assert r.json()["status"] != "duplicate"

        asyncio.run(durable.delete("ent:outage-subject"))
        assert asyncio.run(store.current("outage-subject")).tier == "free"

    class _Partial(InMemoryCache):
        """Redis whose reads and `add`s land while its writes fail — the
        failure between two calls of one request that the all-or-nothing
        outage above cannot show."""
        down = False

        async def set(self, *a, **k):
            if self.down:
                raise ConnectionError("redis timed out")
            return await super().set(*a, **k)

        async def delete(self, *a, **k):
            if self.down:
                raise ConnectionError("redis timed out")
            return await super().delete(*a, **k)

    @staticmethod
    def _lapse_tombstone_locks(redis) -> None:
        """What the lock's TTL does before Apple's retry. A write that failed
        mid-request cannot release the lock either, and Apple's first retry
        comes long after `TOMBSTONE_LOCK_TTL`; these tests retry at once."""
        for key in [k for k in redis._data if k.endswith(":lock")]:
            redis._data.pop(key, None)

    def _partial_store(self, monkeypatch):
        from security import auth as _auth
        redis = self._Partial()
        durable = ResilientCache(redis, InMemoryCache(), configured=True)
        store = _entitlements.EntitlementService(
            durable, "eu.snapworth.app",
            {"com.snapworth.yearly", "com.snapworth.monthly"})
        monkeypatch.setattr(_auth.deps, "entitlements", store)
        monkeypatch.setattr(main, "_cache", durable)
        return redis, durable, store

    def test_a_refund_whose_tombstone_write_fails_mid_request_is_retried(
            self, pinned, monkeypatch):
        """The idempotency marker used to be claimed first and handed back
        with a plain `delete` on failure. On a Redis failing between calls,
        that `delete` went to process memory without raising, the marker
        stayed in Redis, and Apple's retry of the 503 was answered 200
        "duplicate" — the refund never applied. The marker is now claimed only
        once the tombstone is stored."""
        from test_entitlements import make_jws, valid_payload
        redis, durable, store = self._partial_store(monkeypatch)
        leaf_key, chain = pinned
        payload = valid_payload()
        assert asyncio.run(store.record(
            "partial-subject", make_jws(payload, leaf_key, chain))).tier == "pro"
        uuid = "dddddddd-1111-2222-3333-555555555555"
        refund = make_notification(
            leaf_key, chain, notification_type="REFUND", uuid=uuid,
            revocationDate=int(time.time() * 1000),
            originalTransactionId=payload["originalTransactionId"])

        redis.down = True
        r = client.post("/apple/notifications", json={"signedPayload": refund})
        assert r.status_code == 503
        assert asyncio.run(redis.get(f"apns2:{uuid}")) is None, (
            "a notification that changed nothing was marked handled")

        redis.down = False
        self._lapse_tombstone_locks(redis)
        r = client.post("/apple/notifications", json={"signedPayload": refund})
        assert r.status_code == 200
        assert r.json()["status"] == "ok", "Apple's retry landed on the duplicate branch"

        asyncio.run(durable.delete("ent:partial-subject"))
        assert asyncio.run(store.current("partial-subject")).tier == "free"

    # The refund/reversal tests below pin every notification's expiresDate to
    # the purchase's. `reinstate` matches a reversal to its refund by exact
    # expiry, as Apple's payloads for one term carry; left to the fixture,
    # each notification took its own `time.time()`, and a run that crossed a
    # second between the two saw two terms and kept the refund (seen on CI).
    def test_a_reversal_whose_delete_fails_mid_request_is_retried(
            self, pinned, monkeypatch):
        from test_entitlements import make_jws, valid_payload
        redis, durable, store = self._partial_store(monkeypatch)
        leaf_key, chain = pinned
        payload = valid_payload()
        jws = make_jws(payload, leaf_key, chain)
        otid = payload["originalTransactionId"]
        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(
                leaf_key, chain, notification_type="REFUND",
                uuid="dddddddd-1111-2222-3333-666666666666",
                revocationDate=int(time.time() * 1000),
                originalTransactionId=otid,
                expiresDate=payload["expiresDate"])})
        assert r.status_code == 200
        reversal = make_notification(
            leaf_key, chain, notification_type="REFUND_REVERSED",
            uuid="dddddddd-1111-2222-3333-777777777777",
            originalTransactionId=otid,
                expiresDate=payload["expiresDate"])

        redis.down = True
        r = client.post("/apple/notifications", json={"signedPayload": reversal})
        assert r.status_code == 503

        redis.down = False
        self._lapse_tombstone_locks(redis)
        r = client.post("/apple/notifications", json={"signedPayload": reversal})
        assert r.json() == {"status": "ok", "type": "REFUND_REVERSED"}
        assert asyncio.run(store.record("partial-subject", jws)).tier == "pro", (
            "the reversal's retry did not lift the block")

    def test_a_refund_redelivered_after_its_reversal_does_not_block_again(
            self, pinned, entitlement_store):
        """Apple redelivers a notification whose 2xx it did not receive. The
        marker is written only after the change landed, so finding it means
        the REFUND was applied once already — re-applying it after the
        REFUND_REVERSED would deny a term that is paid for again."""
        from test_entitlements import make_jws, valid_payload
        leaf_key, chain = pinned
        payload = valid_payload()
        jws = make_jws(payload, leaf_key, chain)
        otid = payload["originalTransactionId"]
        refund = make_notification(
            leaf_key, chain, notification_type="REFUND",
            uuid="dddddddd-1111-2222-3333-888888888888",
            revocationDate=int(time.time() * 1000),
            originalTransactionId=otid,
                expiresDate=payload["expiresDate"])
        assert client.post("/apple/notifications",
                           json={"signedPayload": refund}).status_code == 200
        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(
                leaf_key, chain, notification_type="REFUND_REVERSED",
                uuid="dddddddd-1111-2222-3333-999999999999",
                originalTransactionId=otid,
                expiresDate=payload["expiresDate"])})
        assert r.status_code == 200

        again = client.post("/apple/notifications", json={"signedPayload": refund})
        assert again.json()["status"] == "duplicate"
        assert asyncio.run(entitlement_store.record("redelivered", jws)).tier == "pro"

    def test_a_reversed_refund_gives_the_access_back(
            self, pinned, entitlement_store):
        """REFUND_REVERSED used to be acknowledged and ignored, and the
        REFUND's tombstone went on denying the term for up to 400 days: every
        sync cached the customer as free and deleted their proof, while Apple
        was collecting for that term again."""
        from test_entitlements import make_jws, valid_payload
        leaf_key, chain = pinned
        payload = valid_payload()
        jws = make_jws(payload, leaf_key, chain)
        otid = payload["originalTransactionId"]

        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(
                leaf_key, chain, notification_type="REFUND",
                uuid="eeeeeeee-1111-2222-3333-444444444444",
                revocationDate=int(time.time() * 1000),
                originalTransactionId=otid,
                expiresDate=payload["expiresDate"])})
        assert r.status_code == 200
        # The device syncs while the refund stands.
        assert asyncio.run(entitlement_store.record("reversed-subject", jws)).tier == "free"

        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(
                leaf_key, chain, notification_type="REFUND_REVERSED",
                uuid="ffffffff-1111-2222-3333-444444444444",
                originalTransactionId=otid,
                expiresDate=payload["expiresDate"])})
        assert r.status_code == 200
        assert r.json() == {"status": "ok", "type": "REFUND_REVERSED"}

        assert asyncio.run(entitlement_store.record("reversed-subject", jws)).tier == "pro", (
            "Apple reversed the refund and the server still denies the term")

    def test_a_renewal_does_not_revoke_anything(self, pinned, entitlement_store):
        from test_entitlements import make_jws, valid_payload
        leaf_key, chain = pinned
        payload = valid_payload()
        asyncio.run(entitlement_store.record(
            "renewing-subject", make_jws(payload, leaf_key, chain)))

        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(
                leaf_key, chain, notification_type="DID_RENEW",
                uuid="bbbbbbbb-1111-2222-3333-444444444444",
                originalTransactionId=payload["originalTransactionId"])})
        assert r.status_code == 200

        asyncio.run(entitlement_store._cache.delete("ent:renewing-subject"))
        assert (asyncio.run(entitlement_store.current(
            "renewing-subject"))).tier == "pro", (
            "a renewal took away the access it was confirming")

    def test_a_genuine_notification_is_accepted(self, pinned):
        leaf_key, chain = pinned
        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(leaf_key, chain)})
        assert r.status_code == 200
        assert r.json()["type"] == "DID_RENEW"

    def test_arrival_is_recorded_for_checkup_and_only_once_verified(
            self, pinned, monkeypatch):
        """/checkup's "last verified App Store notification" line. A forged
        body must not be able to make a silent webhook look alive."""
        from ops import notify
        seen: list[tuple[str, str]] = []
        monkeypatch.setattr(notify, "appstore_notification_verified",
                            lambda env, kind: seen.append((env, kind)))
        leaf_key, chain = pinned

        client.post("/apple/notifications", json={"signedPayload": "not-a-jws"})
        other_key, other_chain = build_chain()
        client.post("/apple/notifications", json={
            "signedPayload": make_notification(other_key, other_chain)})
        assert seen == []

        payload = make_notification(leaf_key, chain, uuid="arrival-1")
        client.post("/apple/notifications", json={"signedPayload": payload})
        client.post("/apple/notifications", json={"signedPayload": payload})
        # A redelivery is Apple reaching us too.
        assert seen == [("Production", "DID_RENEW")] * 2

    def test_the_endpoint_is_rate_limited_like_every_other_open_route(self, pinned):
        """Unauthenticated, and every accepted body runs a full JWS verify.

        This was the only unauthenticated route with no limiter, while /scan
        and /listing both have one — so an anonymous caller could make the
        server walk a certificate chain and check a signature as fast as it
        could send. Apple's own volume is a few notifications a day, so the
        standard IP bucket is orders of magnitude above anything genuine,
        including a three-day retry burst, which arrives spread over days.

        The limiter runs *before* the JWS work, which is the point: the
        rejections below are cheap, and this makes the expensive path cheap to
        refuse too. An unsigned body is used here so the test measures the
        limiter and not the crypto.
        """
        from security.ratelimit import IP_RATE_MAX_REQUESTS
        _ip_rate_store.clear()
        _rate_store.clear()
        codes = [client.post("/apple/notifications",
                             json={"signedPayload": "not-a-jws"}).status_code
                 for _ in range(IP_RATE_MAX_REQUESTS + 2)]
        assert 429 in codes, "the open endpoint must be throttled"
        # And it throttles rather than failing closed on the first call: a
        # genuine notification is not the thing being refused here.
        assert codes[0] == 400
        _ip_rate_store.clear()
        _rate_store.clear()

    def test_an_unsigned_body_is_refused(self, pinned):
        r = client.post("/apple/notifications", json={"signedPayload": "not-a-jws"})
        assert r.status_code == 400

    def test_a_payload_signed_by_someone_else_is_refused(self, pinned):
        """Anyone can POST here. Only Apple can sign."""
        other_key, other_chain = build_chain()
        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(other_key, other_chain)})
        assert r.status_code == 400

    def test_a_notification_for_another_app_is_refused(self, pinned):
        leaf_key, chain = pinned
        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(leaf_key, chain,
                                               bundle_id="com.someone.else")})
        assert r.status_code == 400

    def test_apples_retry_is_not_counted_twice(self, pinned):
        """Apple redelivers until it gets a 2xx. Without the UUID guard one
        conversion would push the operator two 'trial converted' alerts."""
        leaf_key, chain = pinned
        payload = make_notification(leaf_key, chain, uuid="repeat-me")
        first = client.post("/apple/notifications", json={"signedPayload": payload})
        again = client.post("/apple/notifications", json={"signedPayload": payload})
        assert first.json()["status"] == "ok"
        assert again.json()["status"] == "duplicate"
        assert again.status_code == 200, "a non-2xx would make Apple retry forever"

    def test_a_type_we_do_not_act_on_is_acknowledged_not_rejected(self, pinned):
        """Verified, answered 200 so Apple stops, and never allowed to write a
        guessed row."""
        leaf_key, chain = pinned
        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(
                leaf_key, chain, notification_type="CONSUMPTION_REQUEST")})
        assert r.status_code == 200
        assert r.json()["status"] == "ignored"

    def test_an_oversized_body_is_rejected_by_the_schema(self, pinned):
        r = client.post("/apple/notifications", json={
            "signedPayload": "x" * (appstorenotify.MAX_SIGNED_PAYLOAD + 1)})
        assert r.status_code == 422

    def test_an_empty_body_is_rejected(self, pinned):
        assert client.post("/apple/notifications", json={}).status_code == 400

    def test_a_version_1_configuration_is_named_rather_than_guessed_at(
            self, pinned, caplog):
        """The version is chosen once in App Store Connect's 'Set Up URL' flow
        and is invisible afterwards — the Edit dialog shows only the URL. A V1
        body carries no signedPayload at all, so the misconfiguration has to
        announce itself or it reads as an integration that silently does not
        work while Apple retries for days."""
        r = client.post("/apple/notifications", json={
            "notification_type": "DID_RENEW",
            "password": "shared-secret",
            "unified_receipt": {"status": 0},
        })
        assert r.status_code == 400
        assert "Version 2" in r.json()["detail"]
        assert any("Version 1" in m and "Set Up URL" in m
                   for m in caplog.messages), "must say which knob to turn"

    def test_apples_test_notification_gets_a_200(self, pinned):
        """`POST /inApps/v1/notifications/test` is how the integration is
        proven. Apple reports back whatever status we returned, so a 4xx here
        reads as a broken endpoint."""
        leaf_key, chain = pinned
        from test_entitlements import make_jws
        envelope = make_jws({
            "notificationType": "TEST",
            "notificationUUID": "apple-test-1",
            "version": "2.0",
            "data": {"bundleId": "eu.snapworth.app", "environment": "Production"},
        }, leaf_key, chain)
        r = client.post("/apple/notifications", json={"signedPayload": envelope})
        assert r.status_code == 200
        assert r.json()["status"] == "test"

    def test_a_dead_cache_does_not_drop_a_real_notification(self, pinned, monkeypatch):
        """Dedup fails open: a duplicate alert is cheaper than losing a
        conversion."""
        leaf_key, chain = pinned
        monkeypatch.setattr(main, "_cache", None)
        r = client.post("/apple/notifications", json={
            "signedPayload": make_notification(leaf_key, chain, uuid="no-cache")})
        assert r.status_code == 200
        assert r.json()["status"] == "ok"
