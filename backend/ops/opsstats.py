"""The daily counters, in the shared cache: `opsstats:<day>:<name>`.

Split out of notify.py (#230). What is counted here feeds the app as well as
the operator: `/trends` reports the week's scans to users. So nothing in this
module depends on Telegram; it needs a cache and nothing else, bound once at
startup by `notify.configure`. A counter the operator alone reads, and that
deliberately runs only while the bot is configured, stays in notify and bumps
through `bump`.

Every write is best-effort: a counter that fails to increment loses one count,
and never fails the request that caused it.
"""

from __future__ import annotations

import json
import logging
import re
from datetime import datetime, timedelta, timezone
from typing import TYPE_CHECKING

from core.background import spawn

if TYPE_CHECKING:
    from core.cache import ResilientCache

log = logging.getLogger("snapworth.notify")

# Counters live long enough for a 30-day spend view and the weekly report's
# two full weeks, plus slack; they are operational tallies, not records.
STATS_TTL = 60 * 60 * 24 * 35

# A per-device "already counted today" marker is read only on the day it is
# written, so it lives for that day and a margin across the UTC boundary, not
# as long as the counter it guards. Per-device records, however pseudonymous,
# are kept no longer than their job needs (#399).
SEEN_DAY_TTL = 60 * 60 * 24 * 2

# The day counters a subscription's first sighting and its first paid period
# feed (#218). `new_subs` is every first sighting, one per
# originalTransactionId, and is exactly `trial_starts + paid_direct +
# offer_starts`; `trial_conversions` is not a new subscription and is not in
# it. See `_count_new_subscription`.
START_COUNTERS = {"trial": "trial_starts", "paid": "paid_direct"}
OFFER_STARTS = "offer_starts"
TRIAL_CONVERSIONS = "trial_conversions"

# Every place the app can show a paywall: `PaywallTrigger`'s raw values in
# ios/SnapWorth/Services/Telemetry/Analytics.swift, copied exactly. `thrift_flip` is not
# here: it retired with #128, before any build sent a trigger. The set is
# closed because each value becomes a counter key; anything else a client
# sends is ignored, never stored.
PAYWALL_TRIGGERS: tuple[str, ...] = (
    "onboarding", "scan_limit", "upgrade_button", "settings", "ledger_history",
    "ledger_export", "snap_sell", "portfolio_trend", "valuation_detail",
    "trends", "add_tag", "haul", "legit_check", "rack_scan",
    "visual_intelligence", "tag_tips", "store_link", "wrapped", "first_result",
    "extra_photos", "rarity_era",
    "compare_plans", "fix_item", "flip_outcomes", "after_first_result",
)

#: Device-days that opened any paywall, and per trigger `paywall_views:<t>`.
#: Reported by the app from 1.7.2 (`POST /events/paywall`); before that the
#: server saw only the purchases a paywall led to, never the looks.
PAYWALL_VIEWERS = "paywall_viewers"


def paywall_views_counter(trigger: str) -> str:
    return f"paywall_views:{trigger}"


#: My Finds' "What should SnapWorth add next?" (`FeatureVote` in
#: ios/SnapWorth/Views/Flips/HistoryView.swift). The round and the choices are
#: the app's, copied exactly; a new round with new options is a new pair here
#: and in the app. Closed sets, because each becomes a counter key.
# Taps on the website's App Store buttons (`POST /events/web-click`), per
# surface. The button's own campaign (`ct`, website/README.md) names ~250
# pages, and a client must not be able to create counter names, so the server
# counts the closed set of surfaces those campaigns fall into. ASC's campaign
# rows give the downloads per page; these give the taps, so a page's
# view → tap step can be told apart from its tap → download step.
WEB_CLICK_SURFACES: tuple[str, ...] = (
    "home", "worth_en", "worth_de", "worth_es", "worth_fr", "worth_it", "worth_ro",
    "fees", "topic", "guess", "invite", "other",
)
_WORTH_LANGS = ("de", "es", "fr", "it", "ro")
# campaigns.CT_SHAPE on the website, capped at 64 characters.
_WEB_CT = re.compile(r"[a-z0-9][a-z0-9_-]{0,63}")


def web_click_surface(ct: str) -> str | None:
    """The surface a website button's campaign belongs to; None for a value no
    page could carry (wrong shape or too long)."""
    if not _WEB_CT.fullmatch(ct):
        return None
    if ct.startswith("site_"):
        return "home"
    if ct.startswith("worth_"):
        lang = ct[len("worth_"):].split("_", 1)[0]
        return f"worth_{lang}" if lang in _WORTH_LANGS else "worth_en"
    for prefix, surface in (("fees_", "fees"), ("topic_", "topic"),
                            ("guess_", "guess"), ("invite_", "invite")):
        if ct.startswith(prefix):
            return surface
    return "other"


def web_clicks_counter(surface: str) -> str:
    return f"web_clicks:{surface}"


async def web_click_tallies(days: list[str]) -> dict[str, int]:
    """Taps per surface over `days`, every surface present."""
    counts = await read_stats([(d, web_clicks_counter(s)) for s in WEB_CLICK_SURFACES for d in days])
    n = len(days)
    return {s: sum(counts[i * n:(i + 1) * n]) for i, s in enumerate(WEB_CLICK_SURFACES)}


FEATURE_VOTE_ROUND = "2026-11"
FEATURE_VOTE_CHOICES: tuple[str, ...] = (
    "sold_prices", "shipping", "ebay_post", "barcode", "other",
)
#: A vote is a running total, not a day's count: kept for the life of a
#: round, which no round outlasts.
FEATURE_VOTE_TTL = 60 * 60 * 24 * 400


def feature_vote_key(round_: str, choice: str) -> str:
    return f"opsvote:{round_}:{choice}"


async def feature_vote_tallies(round_: str = FEATURE_VOTE_ROUND) -> dict[str, int]:
    """Votes per choice in a round, every choice present."""
    tallies = {choice: 0 for choice in FEATURE_VOTE_CHOICES}
    if _cache is None:
        return tallies
    for choice in FEATURE_VOTE_CHOICES:
        try:
            tallies[choice] = int(await _cache.get(feature_vote_key(round_, choice)) or 0)
        except Exception as exc:
            log.debug("vote tally %s failed: %s", choice, type(exc).__name__)
    return tallies


_cache: ResilientCache | None = None


def bind(cache: ResilientCache | None) -> None:
    """Point the counters at the app's cache. None leaves them all no-ops."""
    global _cache
    _cache = cache


def day(at: datetime | None = None) -> str:
    return (at or datetime.now(timezone.utc)).strftime("%Y%m%d")


def stat_key(day: str, name: str) -> str:
    return f"opsstats:{day}:{name}"


async def bump(name: str) -> None:
    if _cache is None:
        return
    try:
        await _cache.incr(stat_key(day(), name), STATS_TTL)
    except Exception as exc:
        log.debug("ops counter %s failed: %s", name, type(exc).__name__)


def count_scan(tier: str) -> None:
    """Tally one successful scan. Fire-and-forget.

    Runs whenever there is a cache, Telegram or not: `/trends` reports this
    count to users ("N scans this week"), and a feature in the app must not
    depend on whether the operator's bot is configured."""
    if _cache is None:
        return
    spawn(bump("scans_pro" if tier == "pro" else "scans_free"))


def count_rack_scan() -> None:
    """Tally one rack scan (#89), beside the `count_scan` it also is: the
    digest says how many of the day's Pro scans were racks."""
    if _cache is None:
        return
    spawn(bump("scans_rack"))


async def read_stat(day: str, name: str) -> int:
    if _cache is None:
        return 0
    try:
        raw = await _cache.get(stat_key(day, name))
        return int(raw or 0)
    except Exception:
        return 0


async def read_doc_for_update(key: str) -> dict | None:
    """A JSON document read for a caller about to write the whole of it back.

    None means the store could not be read, and the caller must not write.
    A report's read (notify's `_read_index`) answers {} for that, which is
    right for a report and wrong here: a plain `get` on a failing Redis falls
    back to memory and returns None rather than raising, so the writer took
    the document as empty and, once Redis answered again, overwrote it with
    the one row it had just added. A 300-row subscription index became 1, and
    the auto-renew state and history in those rows came back from nowhere.
    `required=True` makes that read raise instead. A document that is present
    but unreadable is still replaced, as before.
    """
    if _cache is None:
        return None
    try:
        raw = await _cache.get(key, required=True)
    except Exception as exc:
        log.warning("index %s unreadable, not rewriting it: %s", key, type(exc).__name__)
        return None
    try:
        doc = json.loads(raw or "{}")
    except Exception:
        return {}
    return doc if isinstance(doc, dict) else {}


async def read_stats(keys: list[tuple[str, str]]) -> list[int]:
    """`read_stat` for each (day, name), in order, in one cache call.

    The reports read hundreds of these, and one awaited GET each was one Redis
    round trip each: /ops/report made 4,577 of them in a row. A value that is
    not a number reads 0, as in `read_stat`; a failed read makes every value 0.
    """
    if _cache is None or not keys:
        return [0] * len(keys)
    try:
        raws = await _cache.get_many([stat_key(day, name) for day, name in keys])
    except Exception:
        return [0] * len(keys)
    values = []
    for raw in raws:
        try:
            values.append(int(raw or 0))
        except (TypeError, ValueError):
            values.append(0)
    return values


async def sum_stat(days: list[str], name: str) -> int:
    return sum(await read_stats([(day, name) for day in days]))


def days_ending_today(n: int, now: datetime | None = None) -> list[str]:
    now = now or datetime.now(timezone.utc)
    return [day(now - timedelta(days=i)) for i in range(n)]


async def sub_counts(days: list[str]) -> tuple[int, int, int]:
    """(trial starts, trial conversions, direct purchases), summed over `days`."""
    names = (START_COUNTERS["trial"], TRIAL_CONVERSIONS, START_COUNTERS["paid"])
    values = await read_stats([(day, name) for day in days for name in names])
    return sum(values[0::3]), sum(values[1::3]), sum(values[2::3])
