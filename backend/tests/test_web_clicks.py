"""Website App Store taps (`POST /events/web-click`) and the bot's `/web`.

Pinned here: the body is the button's campaign as plain text, it is counted
per surface and never per campaign, nothing the body says can become a
counter name, every answer is a 204, and the tallies reach `/web`.
"""

from __future__ import annotations

import asyncio
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from core.cache import InMemoryCache, ResilientCache  # noqa: E402
from ops import notify, opsreport, opsstats  # noqa: E402
import main  # noqa: E402

client = TestClient(main.app)


@pytest.fixture
def cache(monkeypatch):
    cache = ResilientCache(None, InMemoryCache())
    monkeypatch.setattr(notify, "_cache", cache)
    opsstats.bind(cache)
    # A fresh per-IP window for every test.
    monkeypatch.setattr(main, "_ip_limiter", None)
    monkeypatch.setattr(main, "_ip_memory", type(main._ip_memory)())
    yield cache
    opsstats.bind(None)


def tally(surface: str) -> int:
    return asyncio.run(opsstats.read_stat(opsstats.day(), opsstats.web_clicks_counter(surface)))


def tap(body: bytes | str):
    return client.post("/events/web-click", content=body,
                       headers={"Content-Type": "text/plain;charset=UTF-8"})


class TestSurface:
    @pytest.mark.parametrize("ct,surface", [
        ("site_hero", "home"),
        ("site_mobile_cta", "home"),
        ("worth_hub", "worth_en"),
        ("worth_levis-501-vintage", "worth_en"),
        ("worth_de_hub", "worth_de"),
        ("worth_fr_coach-leather-handbag", "worth_fr"),
        ("worth_it_hub", "worth_it"),
        ("fees_ebay", "fees"),
        ("topic_flip_calculator", "topic"),
        ("guess_web", "guess"),
        ("invite_page", "invite"),
        ("site_llms", "home"),
        ("something_new", "other"),
    ])
    def test_campaigns_map_to_surfaces(self, ct, surface):
        assert opsstats.web_click_surface(ct) == surface
        assert surface in opsstats.WEB_CLICK_SURFACES

    @pytest.mark.parametrize("ct", ["", "Site_Hero", "site hero", "x" * 65, "a:b", "ü"])
    def test_a_value_no_page_carries_is_refused(self, ct):
        assert opsstats.web_click_surface(ct) is None


class TestRoute:
    def test_counts_a_tap_on_its_surface(self, cache):
        assert tap("worth_de_levis-501-vintage").status_code == 204
        assert tap("worth_de_hub").status_code == 204
        assert tally("worth_de") == 2

    def test_never_a_counter_per_campaign(self, cache):
        tap("site_hero")
        assert asyncio.run(opsstats.read_stat(
            opsstats.day(), opsstats.web_clicks_counter("site_hero"))) == 0
        assert tally("home") == 1

    @pytest.mark.parametrize("body", [b"", b"NOT A CAMPAIGN", b"site_" + b"x" * 200, b"\xff\xfe"])
    def test_garbage_is_a_quiet_204(self, cache, body):
        assert tap(body).status_code == 204
        assert sum(asyncio.run(opsstats.web_click_tallies([opsstats.day()])).values()) == 0

    def test_one_ip_is_capped(self, cache, monkeypatch):
        monkeypatch.setattr(main, "WEB_CLICK_RATE_MAX_REQUESTS", 3)
        for _ in range(5):
            assert tap("fees_ebay").status_code == 204
        assert tally("fees") == 3


class TestReport:
    def test_web_lists_surfaces_with_taps(self, cache):
        tap("site_hero")
        tap("worth_fr_hub")
        tap("worth_fr_hub")
        text = asyncio.run(notify._web_clicks_text())
        assert "    2  /fr/worth" in text
        assert "    1  Homepage" in text
        assert "/guess" not in text
        assert "3 taps." in text

    def test_web_before_any_tap(self, cache):
        assert "None yet." in asyncio.run(notify._web_clicks_text())

    def test_web_is_a_read_only_report(self):
        assert opsreport.requested("web") == ["web"]
