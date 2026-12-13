"""POST /barcode and `scan.barcode`: a book, game or DVD barcode into words."""

from __future__ import annotations

import asyncio
from unittest.mock import patch

import httpx
import pytest
from fastapi.testclient import TestClient

import main
from core import apierrors
from scan import barcode

client = TestClient(main.app)

HOBBIT = "9780261102217"
DVD = "0883929304943"   # 12-digit UPC-A 883929304943 with the EAN's leading 0

OPEN_LIBRARY_DOC = {f"ISBN:{HOBBIT}": {
    "title": "The Hobbit",
    "authors": [{"name": "J.R.R. Tolkien"}],
    "publishers": [{"name": "HarperCollins"}],
    "publish_date": "June 1991",
}}
UPC_DOC = {"code": "OK", "items": [{
    "title": "The Dark Knight (Blu-ray)",
    "brand": "Warner Home Video",
    "category": "Media > DVDs & Videos",
}]}


@pytest.fixture(autouse=True)
def _fresh(monkeypatch):
    barcode.reset()
    main._rate_store.clear()
    main._ip_rate_store.clear()
    monkeypatch.delenv("UPCITEMDB_KEY", raising=False)
    yield
    barcode.reset()


def run(coro):
    return asyncio.run(coro)


def fake_fetch(answers: dict):
    """A stand-in for `_get_json`: `answers` maps a URL to a (status, doc)
    or to an exception to raise. Records each call."""
    calls: list[tuple[str, dict, dict | None]] = []

    async def fetch(url, *, params, headers=None):
        calls.append((url, params, headers))
        answer = answers[url]
        if isinstance(answer, Exception):
            raise answer
        return answer

    fetch.calls = calls
    return fetch


class TestNormalise:
    def test_an_isbn_is_kept(self):
        assert barcode.normalise(HOBBIT) == HOBBIT
        assert barcode.is_isbn(HOBBIT)

    def test_a_upc_a_gains_its_leading_zero(self):
        assert barcode.normalise("883929304943") == DVD
        assert not barcode.is_isbn(DVD)

    def test_a_bad_check_digit_is_refused(self):
        with pytest.raises(barcode.BarcodeInvalid):
            barcode.normalise("9780261102218")

    def test_letters_and_odd_lengths_are_refused(self):
        for code in ("", "abc", "97802611022", "12345", "9780261102217 ", "+9780261102217"):
            if code.strip() == HOBBIT:
                continue
            with pytest.raises(barcode.BarcodeInvalid):
                barcode.normalise(code)

    def test_upc_e_expands_only_when_vision_says_it_is_one(self):
        # 04252614 is UPC-E for UPC-A 042100005264.
        assert barcode.normalise("04252614", "upce") == "0042100005264"
        # Read as an EAN-8 its check digit fails, so it is refused, not guessed.
        with pytest.raises(barcode.BarcodeInvalid):
            barcode.normalise("04252614", "ean8")

    def test_an_ean_8_is_kept(self):
        assert barcode.normalise("96385074", "ean8") == "96385074"


class TestDescriptions:
    def test_a_book_reads_like_something_typed(self):
        product = barcode.parse_open_library(OPEN_LIBRARY_DOC, HOBBIT)
        assert product.kind == "book"
        assert product.description == "Book: The Hobbit by J.R.R. Tolkien, HarperCollins, 1991"

    def test_a_product_names_its_brand_and_kind(self):
        product = barcode.parse_upcitemdb(UPC_DOC, DVD)
        assert product.description == \
            "Warner Home Video The Dark Knight (Blu-ray) (DVDs & Videos)"

    def test_the_description_fits_the_text_scan(self):
        long = {"items": [{"title": "word " * 80, "brand": "", "category": ""}]}
        product = barcode.parse_upcitemdb(long, DVD)
        assert len(product.description) <= barcode.MAX_DESCRIPTION
        assert not product.description.endswith(" ")

    def test_control_characters_never_reach_the_field(self):
        doc = {"items": [{"title": "Halo‮ 3\x00\n(Xbox 360)", "brand": "", "category": ""}]}
        assert barcode.parse_upcitemdb(doc, DVD).title == "Halo 3 (Xbox 360)"

    def test_an_empty_answer_is_no_product(self):
        assert barcode.parse_upcitemdb({"items": []}, DVD) is None
        assert barcode.parse_upcitemdb({"items": [{"title": " "}]}, DVD) is None
        assert barcode.parse_open_library({}, HOBBIT) is None
        assert barcode.parse_open_library(["not", "a", "dict"], HOBBIT) is None


class TestLookup:
    def test_a_book_asks_open_library_first(self):
        fetch = fake_fetch({barcode.OPEN_LIBRARY_URL: (200, OPEN_LIBRARY_DOC)})
        product = run(barcode.lookup(HOBBIT, fetch=fetch))
        assert product.source == "open_library"
        assert [c[0] for c in fetch.calls] == [barcode.OPEN_LIBRARY_URL]

    def test_a_book_open_library_lacks_falls_back_to_upcitemdb(self):
        fetch = fake_fetch({barcode.OPEN_LIBRARY_URL: (200, {}),
                            barcode.UPCITEMDB_TRIAL_URL: (200, {"items": [{"title": "The Hobbit"}]})})
        product = run(barcode.lookup(HOBBIT, fetch=fetch))
        assert product.source == "upcitemdb"
        assert product.kind == "book"
        assert product.description == "Book: The Hobbit"

    def test_a_dvd_goes_straight_to_upcitemdb(self):
        fetch = fake_fetch({barcode.UPCITEMDB_TRIAL_URL: (200, UPC_DOC)})
        product = run(barcode.lookup(DVD, fetch=fetch))
        assert product.kind == "product"
        assert fetch.calls == [(barcode.UPCITEMDB_TRIAL_URL, {"upc": DVD}, None)]

    def test_a_key_switches_to_the_paid_endpoint(self, monkeypatch):
        monkeypatch.setenv("UPCITEMDB_KEY", "k")
        fetch = fake_fetch({barcode.UPCITEMDB_PAID_URL: (200, UPC_DOC)})
        run(barcode.lookup(DVD, fetch=fetch))
        assert fetch.calls[0][2] == {"user_key": "k", "key_type": "3scale"}

    def test_results_and_misses_are_cached(self):
        fetch = fake_fetch({barcode.UPCITEMDB_TRIAL_URL: (200, UPC_DOC)})
        run(barcode.lookup(DVD, fetch=fetch, now=lambda: 0.0))
        run(barcode.lookup(DVD, fetch=fetch, now=lambda: 10.0))
        assert len(fetch.calls) == 1

        miss = fake_fetch({barcode.UPCITEMDB_TRIAL_URL: (404, None)})
        assert run(barcode.lookup("0012345678905", fetch=miss, now=lambda: 0.0)) is None
        assert run(barcode.lookup("0012345678905", fetch=miss, now=lambda: 60.0)) is None
        assert len(miss.calls) == 1
        run(barcode.lookup("0012345678905", fetch=miss, now=lambda: barcode.MISSING_TTL + 1.0))
        assert len(miss.calls) == 2

    def test_nobody_answering_is_unavailable_and_not_cached(self):
        down = fake_fetch({barcode.UPCITEMDB_TRIAL_URL: httpx.ConnectError("down")})
        with pytest.raises(barcode.LookupUnavailable):
            run(barcode.lookup(DVD, fetch=down))
        up = fake_fetch({barcode.UPCITEMDB_TRIAL_URL: (200, UPC_DOC)})
        assert run(barcode.lookup(DVD, fetch=up)) is not None

    def test_a_miss_with_one_source_down_is_not_remembered(self):
        # Open Library said no, UPCitemdb was rate-limited: UPCitemdb might
        # know it tomorrow, so the miss must not be cached for a day.
        limited = httpx.HTTPStatusError(
            "429", request=httpx.Request("GET", barcode.UPCITEMDB_TRIAL_URL),
            response=httpx.Response(429))
        fetch = fake_fetch({barcode.OPEN_LIBRARY_URL: (200, {}),
                            barcode.UPCITEMDB_TRIAL_URL: limited})
        assert run(barcode.lookup(HOBBIT, fetch=fetch)) is None
        run(barcode.lookup(HOBBIT, fetch=fetch))
        assert len(fetch.calls) == 4


class TestRoute:
    def _post(self, body, device="barcode-test"):
        return client.post("/barcode", json=body, headers={"x-device-id": device})

    def test_a_match_is_described(self):
        async def found(code):
            return barcode.Product("book", "The Hobbit", "Book: The Hobbit", "open_library")

        with patch("main.barcode_module.lookup", found):
            r = self._post({"code": HOBBIT, "symbology": "ean13"})
        assert r.status_code == 200, r.text
        assert r.json() == {"code": HOBBIT, "kind": "book", "title": "The Hobbit",
                            "description": "Book: The Hobbit", "source": "open_library"}

    def test_an_invalid_code_is_a_400_with_a_code(self):
        r = self._post({"code": "123"})
        assert r.status_code == 400
        assert r.json()["code"] == apierrors.BARCODE_INVALID

    def test_no_match_is_a_404_with_a_code(self):
        async def missing(code):
            return None

        with patch("main.barcode_module.lookup", missing):
            r = self._post({"code": DVD})
        assert r.status_code == 404
        assert r.json()["code"] == apierrors.BARCODE_NOT_FOUND

    def test_no_source_is_a_503_with_a_code(self):
        async def down(code):
            raise barcode.LookupUnavailable("down")

        with patch("main.barcode_module.lookup", down):
            r = self._post({"code": DVD})
        assert r.status_code == 503
        assert r.json()["code"] == apierrors.BARCODE_UNAVAILABLE

    def test_a_lookup_spends_no_scan(self):
        async def found(code):
            return barcode.Product("product", "X", "X game", "upcitemdb")

        with patch("main.barcode_module.lookup", found), \
                patch("main.reserve_quota") as reserve:
            assert self._post({"code": DVD}).status_code == 200
        reserve.assert_not_called()

    def test_the_route_has_its_own_cap(self):
        async def found(code):
            return barcode.Product("product", "X", "X game", "upcitemdb")

        with patch("main.barcode_module.lookup", found):
            codes = [self._post({"code": DVD}, device="barcode-cap").status_code
                     for _ in range(main.BARCODE_RATE_MAX_REQUESTS + 1)]
        assert codes[-1] == 429
        assert set(codes[:-1]) == {200}
