"""The free allowance on the user's own day (1.13).

A build that sends `X-Time-Zone` is counted on that zone's calendar days; a
request without it, from a subject that never sent one, is counted exactly as
before — which is every request 1.12.1 makes against this backend. Most of this
file is about the second half of that sentence and about the switch between
the two, which is where a scan could be handed out twice.
"""

from __future__ import annotations

import asyncio
import io
import itertools
import json
import time
from datetime import date, datetime, timedelta, timezone
from unittest.mock import AsyncMock, MagicMock, patch
from zoneinfo import ZoneInfo

import pytest
from fastapi import Response
from starlette.requests import Request

from billing import quota as quota_module
from billing.quota import QuotaExceeded, ScanQuota, parse_time_zone
from core.cache import InMemoryCache, ResilientCache
from security import auth
from tests.conftest import build_deps
from tests.images import padded_image_bytes
from tests.test_ai_pipeline import V2_PAYLOAD, _client, _ip_rate_store, _pro_headers, _rate_store

BUCHAREST = "Europe/Bucharest"
NEW_YORK = "America/New_York"


def utc(y, mo, d, h=0, mi=0) -> datetime:
    return datetime(y, mo, d, h, mi, tzinfo=timezone.utc)


class _NoDeviceCheck:
    is_configured = False


def make(limit: int = 1, first_day: int = 0) -> tuple[ScanQuota, InMemoryCache]:
    memory = InMemoryCache()
    q = ScanQuota(ResilientCache(None, memory), _NoDeviceCheck(), limit=limit,
                  first_day_limit=first_day)
    return q, memory


def keys(memory: InMemoryCache) -> set[str]:
    return set(memory._data)


def ttl_left(memory: InMemoryCache, key: str) -> float:
    expires = memory._data[key][1]
    assert expires is not None
    return expires - time.time()


@pytest.fixture
def clock(monkeypatch):
    """Set the quota's notion of now. Only the zoned paths read it for their
    day and reset; the legacy reset keeps its own `time.time()`."""
    current = {"now": utc(2026, 12, 30, 12)}
    monkeypatch.setattr(quota_module, "_now", lambda: current["now"])

    def set_(when: datetime) -> None:
        current["now"] = when
    return set_


def run(coro):
    return asyncio.run(coro)


# ── Without the header: what 1.12.1 gets ─────────────────────────────────────

class TestHeaderAbsentIsUnchanged:
    def test_reserve_counts_the_utc_day_on_the_old_key_and_nothing_else(self):
        q, memory = make()
        day = quota_module._utc_day()

        status = run(q.reserve("s", False))

        assert keys(memory) == {f"quota:s:{day}"}
        assert status.day == day and status.zone == ""
        assert memory._data[f"quota:s:{day}"][0] == "1"
        # The 30-hour TTL it always had.
        assert ttl_left(memory, f"quota:s:{day}") == pytest.approx(
            quota_module._COUNTER_TTL, abs=5)

    def test_the_refusal_carries_the_utc_reset_and_no_zone(self):
        q, memory = make()
        run(q.reserve("s", False))
        with pytest.raises(QuotaExceeded) as exc:
            run(q.reserve("s", False))
        expected = int(time.time()) + quota_module._seconds_until_utc_midnight()
        assert abs(exc.value.resets_at - expected) <= 1
        assert exc.value.zone is None
        # Handed back, as before: the key holds one use, not two.
        assert memory._data[f"quota:s:{quota_module._utc_day()}"][0] == "1"
        assert not any(":tz" in k for k in keys(memory))

    def test_a_refund_goes_to_the_old_key(self):
        q, memory = make()
        status = run(q.reserve("s", False))
        run(q.refund("s", False, day=status.day, zone=status.zone or None))
        assert memory._data[f"quota:s:{status.day}"][0] == "0"

    def test_mint_and_welcome_use_the_utc_day(self):
        q, memory = make(first_day=3)
        assert run(q.starting_balance("s", None)) == 3
        assert run(q._cache.get(q._welcome_key("s"))) == quota_module._utc_day()
        assert (run(q.status("s", False))).limit == 3
        assert not any(":tz" in k for k in keys(memory))

    def test_an_unknown_zone_is_the_same_as_none(self):
        """Not an error, and not a pin: a zone the server cannot resolve
        leaves the request on the legacy day and keys."""
        q, memory = make()
        status = run(q.reserve("s", False, "Mars/Olympus_Mons"))
        assert status.zone == ""
        assert keys(memory) == {f"quota:s:{quota_module._utc_day()}"}


class TestParseTimeZone:
    @pytest.mark.parametrize("raw", [BUCHAREST, NEW_YORK, "UTC", "Asia/Kolkata",
                                     " Europe/Bucharest "])
    def test_known_zones(self, raw):
        assert parse_time_zone(raw) == raw.strip()

    @pytest.mark.parametrize("raw", [None, "", "   ", "Mars/Olympus_Mons",
                                     "../../etc/passwd", "/etc/localtime",
                                     "Europe/" + "x" * 60, "europe/bucharest",
                                     "+02:00", "GMT+2"])
    def test_anything_else_is_absent(self, raw):
        assert parse_time_zone(raw) is None


# ── With the header: the user's own day ──────────────────────────────────────

class TestLocalDay:
    def test_east_of_utc_the_day_has_already_turned(self, clock):
        # 23:30 UTC is 01:30 on the 31st in Bucharest.
        clock(utc(2026, 12, 30, 23, 30))
        q, memory = make()
        status = run(q.reserve("s", False, BUCHAREST))
        assert status.day == "2026-12-31" and status.zone == BUCHAREST
        assert "quota:s:2026-12-31@Europe/Bucharest" in keys(memory)
        # Back at midnight in Bucharest, 22:00 UTC on the 31st.
        assert status.resets_at == int(utc(2026, 12, 31, 22).timestamp())

    def test_west_of_utc_the_day_has_not(self, clock):
        # 03:00 UTC on the 31st is 22:00 on the 30th in New York.
        clock(utc(2026, 12, 31, 3))
        q, _ = make()
        run(q.reserve("s", False, NEW_YORK))
        with pytest.raises(QuotaExceeded) as exc:
            run(q.reserve("s", False, NEW_YORK))
        assert exc.value.zone == NEW_YORK
        # Midnight in New York, not 19:00 the evening before.
        assert exc.value.resets_at == int(utc(2026, 12, 31, 5).timestamp())
        # And it does come back then.
        clock(utc(2026, 12, 31, 5))
        assert run(q.reserve("s", False, NEW_YORK)).day == "2026-12-31"

    def test_status_reports_the_zone_and_reset(self, clock):
        clock(utc(2026, 12, 31, 3))
        q, _ = make()
        status = run(q.status("s", False, NEW_YORK))
        assert status.zone == NEW_YORK and status.used == 0
        assert status.resets_at == int(utc(2026, 12, 31, 5).timestamp())

    def test_zoned_keys_outlive_a_long_local_day(self, clock):
        q, memory = make()
        status = run(q.reserve("s", False, NEW_YORK))
        key = f"quota:s:{status.day}@{NEW_YORK}"
        assert ttl_left(memory, key) == pytest.approx(
            quota_module._ZONED_COUNTER_TTL, abs=5)

    @pytest.mark.parametrize("zone", ["America/Santiago", "America/Havana",
                                      "Asia/Beirut", "America/Asuncion", NEW_YORK,
                                      "Australia/Lord_Howe", "Pacific/Chatham"])
    def test_midnight_is_the_first_instant_of_the_day_even_when_dst_skips_it(self, zone):
        tz = ZoneInfo(zone)
        day = date(2026, 1, 1)
        for _ in range(366 * 2):
            start = quota_module._local_midnight(day, zone)
            assert start.astimezone(tz).date() == day, (zone, day)
            assert (start - timedelta(seconds=1)).astimezone(tz).date() == day - timedelta(days=1), \
                (zone, day)
            day += timedelta(days=1)

    def test_the_welcome_is_for_the_local_day(self, clock):
        # 22:00 on the 30th in New York, already the 31st in UTC.
        clock(utc(2026, 12, 31, 3))
        q, _ = make(first_day=3)
        assert run(q.starting_balance("s", None, NEW_YORK)) == 3
        assert run(q._cache.get(q._welcome_key("s"))) == "2026-12-30"
        assert run(q.status("s", False, NEW_YORK)).limit == 3
        # 01:00 on the 31st in New York: the daily limit again.
        clock(utc(2026, 12, 31, 6))
        assert run(q.status("s", False, NEW_YORK)).limit == 1
        assert run(q.starting_balance("s", None, NEW_YORK)) == 1, "not welcomed twice"


# ── The pin ──────────────────────────────────────────────────────────────────

class TestPinning:
    def test_the_first_zoned_request_pins(self, clock):
        q, memory = make()
        run(q.reserve("s", False, BUCHAREST))
        assert run(q._cache.get(q._zone_key("s"))) == BUCHAREST
        assert ttl_left(memory, q._zone_key("s")) == pytest.approx(
            quota_module._ZONE_TTL, abs=5)

    def test_leaving_the_header_out_after_pinning_does_not_reopen_the_utc_day(self, clock):
        """Alternating with and without the header would otherwise count one
        day on two sets of keys."""
        q, memory = make()
        run(q.reserve("s", False, BUCHAREST))
        with pytest.raises(QuotaExceeded) as exc:
            run(q.reserve("s", False))
        assert exc.value.zone == BUCHAREST
        assert not any(k == f"quota:s:{quota_module._utc_day()}" for k in keys(memory))
        with pytest.raises(QuotaExceeded):
            run(q.reserve("s", False, "Not/AZone"))

    def test_a_second_zone_within_seven_days_is_ignored(self, clock):
        clock(utc(2026, 12, 30, 12))
        q, memory = make()
        run(q.reserve("s", False, BUCHAREST))
        assert ttl_left(memory, q._move_key("s")) == pytest.approx(
            quota_module._ZONE_MOVE_WINDOW, abs=5)
        clock(utc(2026, 12, 31, 23))       # Bucharest 01:00 on Jan 1, a new day there
        status = run(q.reserve("s", False, NEW_YORK))
        assert status.zone == BUCHAREST and status.day == "2027-01-01"
        assert run(q._cache.get(q._zone_key("s"))) == BUCHAREST
        with pytest.raises(QuotaExceeded) as exc:
            run(q.reserve("s", False, NEW_YORK))
        assert exc.value.zone == BUCHAREST

    def test_a_move_is_accepted_once_the_window_has_passed(self, clock):
        clock(utc(2026, 12, 20, 12))
        q, memory = make()
        run(q.reserve("s", False, BUCHAREST))
        # Seven days on, the marker has expired. The in-memory cache expires
        # on the real clock, so stand in for that.
        run(q._cache.delete(q._move_key("s")))
        clock(utc(2026, 12, 27, 18))
        status = run(q.reserve("s", False, NEW_YORK))
        assert status.zone == NEW_YORK and status.day == "2026-12-27"
        assert run(q._cache.get(q._zone_key("s"))) == NEW_YORK
        # And that move starts a new window.
        assert q._move_key("s") in keys(memory)

    def test_racing_first_requests_move_once(self, clock):
        """Two concurrent first requests: one wins the marker; the other
        re-reads the pin and counts on the same key. One scan, not two."""
        q, _ = make()

        async def both():
            return await asyncio.gather(q.reserve("s", False, BUCHAREST),
                                        q.reserve("s", False, BUCHAREST),
                                        return_exceptions=True)
        results = run(both())
        assert sum(isinstance(r, QuotaExceeded) for r in results) == 1


# ── The switch: no scan for free ─────────────────────────────────────────────

class TestSwitchCarriesTheCount:
    def test_east_of_utc_a_scan_before_utc_midnight_holds_the_new_local_day(self, clock):
        """The case that would hand out a scan: 23:00 UTC is already the 31st
        in Bucharest, and its local key is empty."""
        q, _ = make()
        clock(utc(2026, 12, 30, 23))               # 01:00 on the 31st in Bucharest
        run(q.reserve("s", False))                 # 1.12.1, on the UTC 30th
        clock(utc(2026, 12, 30, 23, 10))
        with pytest.raises(QuotaExceeded) as exc:  # 1.13, on the Bucharest 31st
            run(q.reserve("s", False, BUCHAREST))
        assert exc.value.zone == BUCHAREST
        assert exc.value.resets_at == int(utc(2026, 12, 31, 22).timestamp())

    def test_west_of_utc_an_evening_scan_holds_the_next_local_day(self, clock):
        """The cost of carrying: 20:00 in New York is already the next UTC
        day, so that use holds the whole of the next New York day too —
        until midnight, where 1.12.1 would have waited until 19:00. Once."""
        q, _ = make()
        clock(utc(2026, 12, 30, 1))                # 20:00 on the 29th in New York
        run(q.reserve("s", False))
        clock(utc(2026, 12, 30, 15))               # 10:00 on the 30th
        with pytest.raises(QuotaExceeded) as exc:
            run(q.reserve("s", False, NEW_YORK))
        assert exc.value.resets_at == int(utc(2026, 12, 31, 5).timestamp())

    def test_a_scan_on_a_day_that_does_not_overlap_carries_nothing(self, clock):
        q, _ = make()
        clock(utc(2026, 12, 29, 12))               # 07:00 on the 29th in New York
        run(q.reserve("s", False))
        clock(utc(2026, 12, 30, 15))               # 10:00 on the 30th
        assert run(q.reserve("s", False, NEW_YORK)).used == 1

    def test_the_carry_adds_to_what_the_new_key_already_holds(self, clock):
        q, memory = make(limit=5)
        clock(utc(2026, 12, 30, 12))
        for _ in range(2):
            run(q.reserve("s", False))
        new_key = f"quota:s:2026-12-30@{BUCHAREST}"
        run(q._cache.incr(new_key, 60, amount=1))   # a reservation racing the move
        status = run(q.reserve("s", False, BUCHAREST))
        assert status.used == 4

    def test_a_move_between_zones_carries_too(self, clock):
        q, _ = make()
        clock(utc(2026, 12, 20, 10))               # 12:00 in Bucharest
        run(q.reserve("s", False, BUCHAREST))
        run(q._cache.delete(q._move_key("s")))
        clock(utc(2026, 12, 20, 15))               # 17:00 Bucharest, 10:00 New York
        with pytest.raises(QuotaExceeded) as exc:
            run(q.reserve("s", False, NEW_YORK))
        assert exc.value.zone == NEW_YORK

    ZONES = [None, "Pacific/Kiritimati", "Pacific/Pago_Pago", NEW_YORK, BUCHAREST,
             "Asia/Kolkata", "Australia/Sydney", "UTC"]

    @pytest.mark.parametrize("old,new", [
        (a, b) for a, b in itertools.product(ZONES, ZONES) if b is not None and a != b])
    def test_no_move_ends_a_block_early(self, monkeypatch, old, new):
        """Exhaustively, over a day of scan times and two days of move times:
        a use that still blocks in the old zone still blocks after the move,
        and the reset it is told is never earlier than the old zone's."""
        base = utc(2026, 12, 30, 0)
        old_tz = ZoneInfo(old) if old else timezone.utc
        for scan_hour, after in itertools.product(range(0, 24, 3), range(0, 48, 2)):
            scanned = base + timedelta(hours=scan_hour, minutes=17)
            moved = scanned + timedelta(hours=after, minutes=1)
            now = {"t": scanned}
            monkeypatch.setattr(quota_module, "_now", lambda: now["t"])
            q, _ = make()
            run(q.reserve("s", False, old))
            old_reset = datetime.combine(scanned.astimezone(old_tz).date() + timedelta(days=1),
                                         datetime.min.time(), tzinfo=old_tz)
            run(q._cache.delete(q._move_key("s")))
            now["t"] = moved
            still_blocked = moved < old_reset
            try:
                run(q.reserve("s", False, new))
                allowed = True
            except QuotaExceeded as exc:
                allowed = False
                assert exc.resets_at >= int(old_reset.timestamp()), (old, new, scanned, moved)
            assert not (still_blocked and allowed), (old, new, scanned, moved)
            if allowed:
                continue
            # Nor at any later new-zone midnight before the old block ends:
            # a westward move overlaps the old day with two new days.
            new_tz = ZoneInfo(new)
            day = moved.astimezone(new_tz).date() + timedelta(days=1)
            while True:
                midnight = quota_module._local_midnight(day, new)
                if midnight >= old_reset:
                    break
                now["t"] = midnight
                with pytest.raises(QuotaExceeded):
                    run(q.reserve("s", False, new))
                day += timedelta(days=1)


class TestTheLastScanMakesTheSwitchGentle:
    """With `X-Last-Scan` the server holds only the new-zone day the last use
    fell in, instead of every day the old day overlaps."""

    def test_a_bucharest_afternoon_does_not_cost_the_next_day(self, clock):
        q, _ = make()
        scanned = utc(2026, 12, 30, 13)            # 15:00 in Bucharest, 1.12.1
        clock(scanned)
        run(q.reserve("s", False))
        clock(utc(2026, 12, 31, 8))                # 10:00 on the 31st, 1.13
        # Without the hint, the UTC 30th (to 02:00 on the 31st) holds the 31st.
        q2, _ = make()
        clock(scanned)
        run(q2.reserve("s", False))
        clock(utc(2026, 12, 31, 8))
        with pytest.raises(QuotaExceeded):
            run(q2.reserve("s", False, BUCHAREST))
        # With it, the last use was on the 30th in Bucharest: the 31st is free.
        hint = str(int(scanned.timestamp()))
        assert run(q.reserve("s", False, BUCHAREST, hint)).used == 1

    def test_a_scan_after_local_midnight_still_holds_the_day(self, clock):
        """The case that matters: 23:00 UTC is 01:00 in Bucharest, already
        the new day, so that use is that day's."""
        q, _ = make()
        scanned = utc(2026, 12, 30, 23)
        clock(scanned)
        run(q.reserve("s", False))
        clock(utc(2026, 12, 31, 8))
        with pytest.raises(QuotaExceeded):
            run(q.reserve("s", False, BUCHAREST, str(int(scanned.timestamp()))))

    @pytest.mark.parametrize("raw", ["", "soon", "-5", "99999999999999"])
    def test_an_unreadable_hint_is_no_hint(self, clock, raw):
        q, _ = make()
        clock(utc(2026, 12, 30, 13))
        run(q.reserve("s", False))
        clock(utc(2026, 12, 31, 8))
        with pytest.raises(QuotaExceeded):
            run(q.reserve("s", False, BUCHAREST, raw))

    def test_a_hint_from_the_future_is_no_hint(self, clock):
        q, _ = make()
        clock(utc(2026, 12, 30, 13))
        run(q.reserve("s", False))
        clock(utc(2026, 12, 31, 8))
        ahead = str(int(utc(2027, 1, 5).timestamp()))
        with pytest.raises(QuotaExceeded):
            run(q.reserve("s", False, BUCHAREST, ahead))

    def test_a_lie_buys_one_scan_and_then_the_zone_is_stuck_for_a_week(self, clock):
        q, _ = make()
        clock(utc(2026, 12, 30, 23))               # 01:00 on the 31st in Bucharest
        run(q.reserve("s", False))
        clock(utc(2026, 12, 30, 23, 30))
        # "My last scan was in 2001": the hold is skipped. This is the bound.
        assert run(q.reserve("s", False, BUCHAREST, "1000000000")).used == 1
        with pytest.raises(QuotaExceeded):
            run(q.reserve("s", False, BUCHAREST, "1000000000"))
        # Another zone, another lie: ignored for seven days.
        with pytest.raises(QuotaExceeded) as exc:
            run(q.reserve("s", False, NEW_YORK, "1000000000"))
        assert exc.value.zone == BUCHAREST

    ZONES = TestSwitchCarriesTheCount.ZONES

    @pytest.mark.parametrize("old,new", [
        (a, b) for a, b in itertools.product(ZONES, ZONES) if b is not None and a != b])
    def test_with_the_last_scan_no_new_day_gets_two_uses(self, monkeypatch, old, new):
        """Exhaustively: with a truthful hint, the move is refused exactly
        when the last use fell in the new zone's current day."""
        base = utc(2026, 12, 30, 0)
        new_tz = ZoneInfo(new)
        for scan_hour, after in itertools.product(range(0, 24, 3), range(0, 48, 2)):
            scanned = base + timedelta(hours=scan_hour, minutes=17)
            moved = scanned + timedelta(hours=after, minutes=1)
            now = {"t": scanned}
            monkeypatch.setattr(quota_module, "_now", lambda: now["t"])
            q, _ = make()
            run(q.reserve("s", False, old))
            run(q._cache.delete(q._move_key("s")))
            now["t"] = moved
            same_day = scanned.astimezone(new_tz).date() == moved.astimezone(new_tz).date()
            try:
                run(q.reserve("s", False, new, str(int(scanned.timestamp()))))
                allowed = True
            except QuotaExceeded:
                allowed = False
            assert allowed != same_day, (old, new, scanned, moved)


class TestRefundGoesToTheRightKey:
    def test_after_the_pin_moves(self, clock):
        q, memory = make()
        clock(utc(2026, 12, 20, 10))
        status = run(q.reserve("s", False, BUCHAREST))
        # The pin moves while the scan is in flight (another request).
        run(q._cache.delete(q._move_key("s")))
        run(q.status("s", False, NEW_YORK))
        assert run(q._cache.get(q._zone_key("s"))) == NEW_YORK
        run(q.refund("s", False, day=status.day, zone=status.zone))
        assert memory._data[f"quota:s:2026-12-20@{BUCHAREST}"][0] == "0"

    def test_auth_hands_the_zone_back(self, clock):
        cache = build_deps(free_scans=1)
        principal = auth.Principal(subject="s", tier="free", authenticated=True,
                                   time_zone=NEW_YORK)
        status = run(auth.reserve_quota(principal))
        assert status is not None and status.zone == NEW_YORK
        run(auth.refund_quota(principal, status))
        assert run(cache.get(f"quota:s:{status.day}@{NEW_YORK}")) == "0"


# ── On the wire ──────────────────────────────────────────────────────────────

def _scan(headers: dict):
    _rate_store.clear()
    _ip_rate_store.clear()
    reply = MagicMock()
    reply.text = json.dumps(V2_PAYLOAD)
    with patch("main._model") as model:
        model.generate_content_async = AsyncMock(return_value=reply)
        return _client.post(
            "/scan", headers=headers,
            files={"file": ("s.jpg", io.BytesIO(padded_image_bytes("JPEG", 1024)),
                            "image/jpeg")})


def _scan_text(headers: dict):
    _rate_store.clear()
    _ip_rate_store.clear()
    reply = MagicMock()
    reply.text = json.dumps(V2_PAYLOAD)
    with patch("main._model") as model:
        model.generate_content_async = AsyncMock(return_value=reply)
        return _client.post("/scan/text", headers=headers,
                            json={"description": "Patagonia fleece"})


class TestHeaders:
    def test_1_12_1_sees_exactly_what_it_saw(self):
        build_deps(free_scans=1)
        first = _scan({"x-device-id": "old-build"})
        assert first.status_code == 200
        assert "x-quota-time-zone" not in first.headers
        assert "x-quota-resets-at" not in first.headers
        refused = _scan({"x-device-id": "old-build"})
        assert refused.status_code == 402
        assert refused.headers["x-quota-resets-at"].isdigit()
        assert "x-quota-time-zone" not in refused.headers
        assert refused.json()["code"] == "quota_exhausted"

    def test_1_13_is_told_its_zone_and_reset(self):
        build_deps(free_scans=1)
        headers = {"x-device-id": "new-build", "X-Time-Zone": BUCHAREST}
        first = _scan(headers)
        assert first.status_code == 200
        assert first.headers["x-quota-time-zone"] == BUCHAREST
        assert first.headers["x-quota-resets-at"].isdigit()
        assert first.json()["free_scans_remaining"] == 0
        refused = _scan_text(headers)
        assert refused.status_code == 402
        assert refused.headers["x-quota-time-zone"] == BUCHAREST
        assert refused.headers["x-quota-resets-at"] == first.headers["x-quota-resets-at"]

    def test_an_unknown_zone_is_answered_with_utc(self):
        """So the app knows it is still on UTC days, rather than assuming the
        zone it asked for."""
        build_deps(free_scans=1)
        r = _scan({"x-device-id": "odd-zone", "X-Time-Zone": "Mars/Olympus_Mons"})
        assert r.status_code == 200
        assert r.headers["x-quota-time-zone"] == "UTC"

    def test_pro_gets_none(self):
        headers = {"x-device-id": "pro-dev", "X-Time-Zone": BUCHAREST}
        headers |= _pro_headers("pro-zone")
        r = _scan(headers)
        assert r.status_code == 200
        assert "x-quota-time-zone" not in r.headers

    def _mint(self, time_zone):
        build_deps(enforce=True)
        reply = Response()
        token = run(auth._issue_token("mint-subject", None, None, time_zone, reply))
        return token, reply

    def test_the_mint_names_the_zone_when_asked(self):
        token, reply = self._mint(NEW_YORK)
        assert reply.headers["x-quota-time-zone"] == NEW_YORK
        assert reply.headers["x-quota-resets-at"].isdigit()
        assert token.free_scans_remaining >= 0

    def test_the_mint_says_nothing_new_to_an_old_build(self):
        _, reply = self._mint(None)
        assert "x-quota-time-zone" not in reply.headers
        assert "x-quota-resets-at" not in reply.headers

    def test_require_auth_reads_the_header(self):
        build_deps()
        request = Request({"type": "http", "method": "POST", "path": "/scan",
                           "headers": [(b"x-time-zone", BUCHAREST.encode()),
                                       (b"x-last-scan", b"1798624800")],
                           "client": ("1.2.3.4", 0)})
        principal = run(auth.require_auth(request, authorization="", x_device_id="d"))
        assert principal.time_zone == BUCHAREST
        assert principal.last_scan == "1798624800"
        bare = Request({"type": "http", "method": "POST", "path": "/scan",
                        "headers": [], "client": ("1.2.3.4", 0)})
        assert run(auth.require_auth(bare, authorization="", x_device_id="d")).time_zone is None


# ── A reset read that fails after the use is taken ───────────────────────────

class TestResetReadIsBestEffort:
    def test_a_failed_reset_read_does_not_fail_a_taken_reservation(self, clock, monkeypatch):
        """`reserve` reads the next days after its `INCR` has landed. That
        read failing used to raise `QuotaUnavailable`: a 503 for a scan whose
        use was taken and never refunded. It now falls back to the next local
        midnight."""
        from core.cache import CacheUnavailable
        q, memory = make()
        run(q.reserve("s", False, BUCHAREST))            # pins the zone

        async def down(*_a, **_k):
            raise CacheUnavailable("down")
        monkeypatch.setattr(q._cache, "get_many", down)
        clock(utc(2026, 12, 31, 12))
        status = run(q.reserve("s", False, BUCHAREST))
        assert status.used == 1
        assert status.resets_at == int(datetime(
            2027, 1, 1, tzinfo=ZoneInfo(BUCHAREST)).timestamp())
