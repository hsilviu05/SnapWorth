"""Server-side free-scan quota.

Closes the second half of SEC-02. The counter previously lived in the app's
`AppStorage`, so it was advisory: deleting and reinstalling reset it, and a
jailbroken device could edit it outright.

Here it is authoritative. Three properties matter:

* **Atomic.** The allowance is *reserved* with a single `INCR` whose return
  value is the limit check, so concurrent requests can't both observe "2 used"
  and both proceed. This docstring used to claim that property while `check`
  was a plain `GET` and the `INCR` happened afterwards in `consume` — five
  concurrent scans against a limit of 1 all reached the model. `reserve` is
  the atomic path; `check`/`consume` remain for callers that genuinely want
  to read without claiming.
* **Fails closed.** If the durable cache is unreachable the request is refused
  rather than granted. A quota that fails open is not a quota.
* **Reinstall-resistant.** A brand-new subject is cross-checked against the
  device's DeviceCheck bit before being handed a fresh allowance.

A reservation is released when the work it was claimed for produces nothing:
charging for a failed scan is both unfair and a support burden.

**Whose midnight.** Until 1.13 every subject's day was the UTC day, which put
the reset at 7 pm in New York and 2 am in Bucharest. From 1.13 the app names
its time zone (`X-Time-Zone`, an IANA id) and the day is that zone's calendar
day; see "Local days" below for how the zone is pinned, why switching to it
cannot hand out a scan, and the one rule that does not move: a request without
the header, from a subject that has never sent one, is counted exactly as
before, on the same keys. That is every request from 1.12.1 and earlier.
"""

from __future__ import annotations

import asyncio
import logging
import time
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from datetime import time as clock_time
from functools import lru_cache
from zoneinfo import ZoneInfo, available_timezones

from core.cache import CacheUnavailable
from security.devicecheck import DeviceCheckError

log = logging.getLogger("snapworth.quota")

# Holds a reference to each background DeviceCheck write until it finishes: an
# un-awaited task is otherwise collectable mid-flight.
_background: set[asyncio.Task] = set()

# One per day, not three. At three, almost nobody exhausted the allowance, so
# the paywall was never reached and download-to-paid sat at 1.43% while the
# free tier ran at a loss (~$0.0060/scan). Override with FREE_SCANS_PER_DAY.
FREE_SCANS_PER_DAY = 1

# Counter lives slightly longer than a day so a user near midnight in any
# timezone can't gain an extra allowance by straddling the boundary.
_COUNTER_TTL = 60 * 60 * 30

# A first-day allowance, larger than the daily one. Off unless FREE_SCANS_FIRST_DAY
# is set above FREE_SCANS_PER_DAY.
#
# At one scan a day, a new user's first scan is also their last free one: the
# paywall arrives before they have felt the value twice. A welcome allowance
# lets the habit form on day one and returns to the daily limit on day two.
# It is an experiment lever, measured through the client's
# free_scan_limit_hit → paywall_viewed → purchase_started funnel, not a
# permanent widening of the free tier. Granted once per subject, ever, and at
# most once a month per device: DeviceCheck's bit1 marks the hardware when it
# is granted, so a reinstall on that device gets the daily limit instead.
#
# Decided 2026-10-06 (#212): production keeps FREE_SCANS_FIRST_DAY=3. The
# 09-10 → 09-24 window could not settle it on data: 100 free scans in 34
# days, 9 device-days with the lever off, and the server cannot count limit
# hits, because the app stops a spent user before /scan
# (docs/experiments/free-scans-2026-09.md). So it was kept on cost (a few
# cents a month at this volume) and product grounds (two looks at the value
# before the paywall). Revisit with TelemetryDeck's funnel once volume allows,
# and never inside another experiment's window (roadmap calendar). The code
# default stays 0, so an unset variable means no welcome.
FREE_SCANS_FIRST_DAY = 0

# The welcome grant outlives any counter, so a subject can never be welcomed
# twice. Matches the attestation-state horizon.
_WELCOME_TTL = 60 * 60 * 24 * 400

# How long "I have seen this subject before" is remembered. Same horizon as the
# welcome marker, because the two answer the same question about the same
# subject and a shorter one here silently re-opens the welcome.
_SEEN_TTL = _WELCOME_TTL

# Written into the welcome key when the welcome was *refused* (a reinstall
# DeviceCheck recognised). Any value that is not a day string works —
# `_limit_for` compares against today's day — but a named constant says so.
_DENIED = "denied"

# 2026-01-01T00:00:00Z. A `quota:seen` value below it is the old "1" marker.
_FIRST_SEEN_FLOOR = 1_767_225_600

# ── Local days ────────────────────────────────────────────────────────────────
#
# A subject that sends `X-Time-Zone` is counted on that zone's calendar days,
# under its own keys (`quota:{subject}:{day}@{zone}`), so a legacy UTC key is
# never reinterpreted. The zone is *pinned* per subject: `quota:tz:{subject}`
# holds the zone the subject is counted in, and once pinned it is used even for
# a request that leaves the header out — otherwise leaving it out on alternate
# requests would count one day on two sets of keys, two scans a day.
#
# Moving the pin is what could be abused, so a move is accepted at most once
# per `_ZONE_MOVE_WINDOW` (`quota:tzmove:{subject}`, written with `add`, which
# also makes the move atomic: of two racing requests only one moves). The first
# pin, from UTC counting, is a move like any other. Within the window a
# different zone is ignored and the pinned one is used — and named back to the
# app in `X-Quota-Time-Zone`, so what it shows is the zone actually counted.
#
# A move carries the old count with it (`_carry`). The app says when it last
# scanned (`X-Last-Scan`), and the new zone's current day starts with the old
# count if that scan fell in it: the subject is counted as if it had always
# been on the new zone's days, which never allows two uses in one of them
# (`test_with_the_last_scan_no_new_day_gets_two_uses`). Without that header —
# or with one that is a clock ahead — every new-zone day that overlaps a used
# old-zone day is held, so a block ends no earlier than the old zone's would
# (`test_no_move_ends_a_block_early`), at the price of a lost day east of UTC.
#
# What can still grant one, which is what the seven-day rule bounds:
#   * an `X-Last-Scan` that lies, which skips the hold on the day in force;
#   * an old key that expired before the move needed it. In practice a legacy
#     UTC key (30-hour TTL), in a zone east of UTC, on a move at least six
#     hours after the UTC midnight that ended the old day: the new day then
#     starts unheld when it should have waited for its next midnight;
#   * a request racing the move itself (it read the pin before the move wrote
#     it and reserved on the old key after the carry read it);
#   * the pin lapsing after `_ZONE_TTL` unrefreshed, which makes the next move
#     carry from UTC keys the subject no longer uses.
# Each is at most one scan, and only on a move: at most one per seven days.
_ZONE_TTL = _SEEN_TTL
_ZONE_MOVE_WINDOW = 60 * 60 * 24 * 7

# A local day is 23 to 25 hours, and a move's carry reads old-zone days that
# began up to two days earlier. The legacy keys keep `_COUNTER_TTL` unchanged.
_ZONED_COUNTER_TTL = 60 * 60 * 50

# What `X-Quota-Time-Zone` says for a subject counted on UTC days.
UTC_ZONE_NAME = "UTC"


def _now() -> datetime:
    """The current instant, in UTC. One seam for the tests."""
    return datetime.now(timezone.utc)


@lru_cache(maxsize=1)
def _known_zones() -> frozenset[str]:
    """The IANA ids this process can resolve, read once.

    A whitelist rather than `ZoneInfo(raw)` on whatever the header said: the
    header is not covered by the attestation, and `ZoneInfo` would go to the
    filesystem for each new name it is handed. Empty when the image has no
    tz database, which makes every zone unknown and every subject UTC — the
    behaviour before 1.13, not an outage.
    """
    return frozenset(available_timezones())


def parse_time_zone(raw: str | None) -> str | None:
    """`X-Time-Zone` as a zone this process knows, or None.

    None for absent, empty, overlong or unknown: each is treated as a request
    that sent no zone, never as an error. A scan must not fail over a header
    the user cannot see.
    """
    if not raw:
        return None
    name = raw.strip()
    if not name or len(name) > 64:
        return None
    return name if name in _known_zones() else None


def parse_last_use(raw: str | None) -> datetime | None:
    """`X-Last-Scan` (Unix seconds) as an instant, or None for absent or
    unreadable. Only `_carry` reads it, and only to hold less."""
    if not raw:
        return None
    try:
        seconds = int(raw.strip())
    except ValueError:
        return None
    if seconds <= 0 or seconds > 2**34:
        return None
    return datetime.fromtimestamp(seconds, timezone.utc)


@lru_cache(maxsize=512)
def _zone(name: str) -> ZoneInfo:
    return ZoneInfo(name)


def _local_today(zone: str, now: datetime | None = None) -> date:
    return (now or _now()).astimezone(_zone(zone)).date()


def _local_midnight(day: date, zone: str) -> datetime:
    """The first instant of `day` in `zone`.

    Where DST skips midnight itself the wall time 00:00 does not exist, and
    `zoneinfo` reads it with the offset from before the jump — which is the
    instant the day actually starts. The app's `Calendar.startOfDay` agrees.
    """
    return datetime.combine(day, clock_time(0), tzinfo=_zone(zone))


def _seconds_until_local_midnight(zone: str) -> int:
    now = _now()
    tomorrow = _local_midnight(_local_today(zone, now) + timedelta(days=1), zone)
    return max(60, int(tomorrow.timestamp() - now.timestamp()))


class QuotaExceeded(Exception):
    def __init__(self, message: str, resets_at: int, zone: str | None = None) -> None:
        super().__init__(message)
        self.message = message
        self.resets_at = resets_at
        # The zone the refusal was counted in; None for UTC days.
        self.zone = zone


class QuotaUnavailable(Exception):
    """Durable state was unreachable; the caller must fail closed."""


@dataclass(frozen=True)
class QuotaStatus:
    used: int
    limit: int
    unlimited: bool
    # The day this status was counted against: a UTC day, or a day in `zone`.
    # A refund has to decrement the day the reservation was *taken from*, not
    # whichever day the failure happened to land in — see `refund`. Empty for
    # a status that is not a reservation, which then means "today".
    day: str = ""
    # The zone the subject is counted in, or empty for UTC days on the legacy
    # keys. Carried for the same reason as `day`: a refund goes back to the
    # key the reservation came from.
    zone: str = ""
    # When this day's allowance comes back, as Unix seconds. 0 when unknown
    # (Pro, which has no day).
    resets_at: int = 0

    @property
    def remaining(self) -> int:
        return 2**31 if self.unlimited else max(0, self.limit - self.used)


@dataclass(frozen=True)
class WelcomeSetting:
    """The first-day welcome as `ScanQuota` resolves it, for whoever has to
    report it or change it.

    The ops bot used to work this out for itself: its own default for
    FREE_SCANS_PER_DAY, its own copy of the cap, and not the rule that a
    first-day allowance no larger than the daily one is no welcome at all.
    The missing rule is the copy that went wrong, twice: `/lever arm`
    confirmed "1 first-day scan" that the quota discarded (fixed in 6cae388),
    and `/experiment` printed `FREE_SCANS_FIRST_DAY=1` — nothing, at a daily
    limit of 1 — as though the lever were armed. The default and the cap
    still matched; each was one quota edit away from not matching. It now
    asks the quota that grants the scans, and `allowance` is the only
    statement of the rule.
    """

    daily: int
    # FREE_SCANS_FIRST_DAY as this process was started with it. 0 when unset.
    environment: int
    # The operator's runtime value, or None to leave it to `environment`. An
    # unreadable override is None too: the quota falls back the same way.
    override: int | None
    cap: int

    @property
    def configured(self) -> int:
        """What was asked for, before the rule: the override if there is one."""
        return self.environment if self.override is None else self.override

    @property
    def scans(self) -> int:
        """First-day scans a new subject gets now. 0 is no welcome."""
        return self.allowance()

    def allowance(self, configured: int | None = None) -> int:
        """What a new subject would get if `configured` were asked for — by
        default, what is asked for now. 0 is no welcome.

        Clamped to `cap`, because a lever reachable from a chat must not be
        able to hand out an unbounded allowance; and then a value no larger
        than the daily limit is not a welcome, so it is 0 rather than itself.
        """
        value = self.configured if configured is None else configured
        value = max(0, min(value, self.cap))
        return value if value > self.daily else 0

    @property
    def smallest(self) -> int | None:
        """The smallest value that is a welcome, or None when the cap leaves
        no room above the daily limit."""
        return self.daily + 1 if self.daily + 1 <= self.cap else None


def _utc_day() -> str:
    return _now().strftime("%Y-%m-%d")


def _utc_month() -> str:
    """"YYYY-MM" — the granularity Apple's DeviceCheck `last_update_time` has.

    Coarse, and the only period signal DeviceCheck gives. It is what lets a
    single bit mean "this month" instead of "forever"; see `starting_balance`.
    """
    return datetime.now(timezone.utc).strftime("%Y-%m")


def _exhausted_message(limit: int) -> str:
    """User-facing copy for a spent allowance.

    The client shows it as written: in every language on a build from before
    the error codes, in English on one that reads them (another language gets
    the app's own sentence for `quota_exhausted`). So it has to read correctly
    at every limit. The old f-string hardcoded the plural and, once the free
    tier moved to one scan a day, told everybody "You've used all 1 free scans
    today."
    """
    if limit == 1:
        return "You've used your free scan for today."
    return f"You've used all {limit} free scans today."


def _seconds_until_utc_midnight() -> int:
    now = _now()
    tomorrow = now.replace(hour=0, minute=0, second=0, microsecond=0).timestamp() + 86400
    return max(60, int(tomorrow - now.timestamp()))


def _today(zone: str | None) -> str:
    """The subject's current day: the UTC day for None, exactly as before."""
    return _utc_day() if not zone else _local_today(zone).isoformat()


def _resets_at(zone: str | None) -> int:
    """Unix seconds of the next midnight the subject's allowance comes back
    at. For None this is the expression every refusal sent before 1.13."""
    if not zone:
        return int(time.time()) + _seconds_until_utc_midnight()
    return int(_now().timestamp()) + _seconds_until_local_midnight(zone)


def _counter_ttl(zone: str | None) -> int:
    return _ZONED_COUNTER_TTL if zone else _COUNTER_TTL


class ScanQuota:
    """Authoritative daily free-scan accounting."""

    def __init__(self, cache, device_check=None, limit: int = FREE_SCANS_PER_DAY,
                 first_day_limit: int = FREE_SCANS_FIRST_DAY,
                 welcome_override=None) -> None:
        self._cache = cache
        self._device_check = device_check
        self._limit = limit
        self._env_first_day = first_day_limit
        # `welcome_override` is an optional async callable returning the
        # operator's runtime value for the welcome allowance, or None to use
        # the environment. It exists so the experiment can be started and
        # stopped from the ops bot instead of a Railway variable and a
        # redeploy — the measurement half of that experiment lives in the bot
        # already, and the control half was in another company's dashboard.
        self._welcome_override = welcome_override

    # A lever reachable from a chat must not be able to hand out an unbounded
    # allowance because of a fat finger. Every scan past the daily limit is
    # real money against the Gemini bill.
    MAX_FIRST_DAY_SCANS = 10

    async def describe_welcome(self) -> WelcomeSetting:
        """The welcome as this quota resolves it, for the ops bot.

        Injected into the bot from main, the way `welcome_override` is
        injected here, so the bot's confirmations and `/experiment` report what
        a new subject is actually granted rather than a re-derivation of it.

        Resolved per call rather than captured at construction, because the
        override is settable at runtime. An unreadable override falls back to
        the environment value: it must never fail the scan, and it must never
        fail *open* to a larger allowance than was configured.
        """
        override: int | None = None
        if self._welcome_override is not None:
            try:
                value = await self._welcome_override()
            except Exception:                       # pragma: no cover - defensive
                value = None
            if value is not None:
                try:
                    override = int(value)
                except (TypeError, ValueError):
                    override = None
        return WelcomeSetting(daily=self._limit, environment=self._env_first_day,
                              override=override, cap=self.MAX_FIRST_DAY_SCANS)

    async def _first_day_limit(self) -> int:
        """Today's welcome allowance, or 0 when the welcome is off.

        This costs one cache read per free scan where the old code short-
        circuited for free when the welcome was off. At a few hundred scans a
        month that is not worth optimising, and the accessor is only consulted
        when one was injected.
        """
        return (await self.describe_welcome()).scans

    @staticmethod
    def _counter_key(subject: str, day: str | None = None,
                     zone: str | None = None) -> str:
        """The counter for one day. `zone` None is a UTC day on the key every
        build before 1.13 was counted on, unchanged; a zone gets its own keys,
        so a legacy key is never read as a local day or the other way round."""
        if zone:
            return f"quota:{subject}:{day or _today(zone)}@{zone}"
        return f"quota:{subject}:{day or _utc_day()}"

    @staticmethod
    def _seen_key(subject: str) -> str:
        return f"quota:seen:{subject}"

    async def first_seen(self, subject: str) -> datetime | None:
        """When this subject was first seen, or None when that is not known.

        Known only for subjects first seen from 1.13's backend on: earlier
        ones carry "1", which is no time. Raises `QuotaUnavailable` when the
        store cannot be read, so a caller granting something on it fails
        closed."""
        try:
            raw = await self._cache.get(self._seen_key(subject), required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc
        try:
            seconds = int(raw or "")
        except ValueError:
            return None
        # Anything before this backend existed is a marker, not a time.
        if seconds < _FIRST_SEEN_FLOOR:
            return None
        return datetime.fromtimestamp(seconds, timezone.utc)

    @staticmethod
    def _welcome_key(subject: str) -> str:
        return f"quota:welcome:{subject}"

    @staticmethod
    def _zone_key(subject: str) -> str:
        return f"quota:tz:{subject}"

    @staticmethod
    def _move_key(subject: str) -> str:
        return f"quota:tzmove:{subject}"

    async def _resolve_zone(self, subject: str, requested: str | None,
                            last_use: str | None = None) -> str | None:
        """The zone this subject's request is counted in, or None for UTC days.

        `requested` is `X-Time-Zone` as sent, `last_use` `X-Last-Scan`; the
        second is read only on a move (see `_carry`). With no pin and no valid zone
        this is None after one read, and the request goes on exactly as it
        did before 1.13 — the path every 1.12.1 request takes. Otherwise see
        "Local days" at the top of the module.
        """
        wanted = parse_time_zone(requested)
        try:
            pinned = parse_time_zone(
                await self._cache.get(self._zone_key(subject), required=True))
            if wanted is None or wanted == pinned:
                return pinned
            moved = await self._cache.add(
                self._move_key(subject), str(int(_now().timestamp())),
                _ZONE_MOVE_WINDOW, required=True)
            if not moved:
                # Moved within the last seven days: stay where the count is.
                # Read again rather than trusting `pinned`: the move that
                # holds the marker may be the one racing this request, and its
                # pin is the one to count on.
                return parse_time_zone(
                    await self._cache.get(self._zone_key(subject), required=True))
            # The pin before the carry, so a racing request that loses the
            # marker and re-reads finds the new zone and its `INCR` adds to
            # the carried count rather than landing on an old key unread.
            await self._cache.set(self._zone_key(subject), wanted, _ZONE_TTL,
                                  required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc
        await self._carry(subject, pinned, wanted, parse_last_use(last_use))
        log.info("quota zone moved", extra={"from": pinned or UTC_ZONE_NAME, "to": wanted})
        return wanted

    async def _carry(self, subject: str, old: str | None, new: str,
                     last_use: datetime | None = None) -> None:
        """Hold every new-zone day that overlaps an old-zone day already used.

        The old days that can hold anything are the ones that intersect
        [the new day's midnight, now]; later ones have no uses yet. A use on
        old day D blocked until D ended, so each new-zone day that overlaps D
        — today's, and the next one or two when the move is westward, where
        D runs on past the new midnight — starts with D's count. The block
        then lasts until the first new-zone midnight at or after D's end,
        never less. Carrying into today's day alone was not enough: moving
        from UTC to New York at 00:18 UTC held New York's evening but left
        its next day, which still overlaps the same UTC day, open at 05:00.

        Without `last_use` that is all the server can do, and it is harsh
        east of UTC: a Bucharest afternoon scan sits in a UTC day that runs
        to 02:00 the next morning, so it holds the whole of the next Bucharest
        day — a lost day for every active Romanian free user on the day they
        update. With it, a new-zone day is held only if the last use fell in
        or after that day began: the subject is counted as though it had
        always been on the new zone's days, which never allows two uses in
        one of them. The day before, already over, is nothing to hold, and a
        westward move holds nothing beyond today.

        `last_use` is the app's own word (`X-Last-Scan`) and could be a lie
        told to skip a hold. That gains at most the one block in force, only
        on a move, so at most one scan per `_ZONE_MOVE_WINDOW` — the same
        bound as the rest of this. An `INCR` by the sum rather than a `SET`,
        so a reservation landing on a new key meanwhile is added to, not
        overwritten.
        """
        now = _now()
        today = _local_today(new, now)
        since = _local_midnight(today, new)
        old_tz = _zone(old) if old else timezone.utc
        first = since.astimezone(old_tz).date()
        last = now.astimezone(old_tz).date()
        old_days = [first + timedelta(days=n) for n in range((last - first).days + 1)]
        try:
            counts = await self._cache.get_many(
                [self._counter_key(subject, d.isoformat(), old) for d in old_days],
                required=True)
            used = [(d, max(0, int(raw or 0))) for d, raw in zip(old_days, counts)]
            used = [(d, c) for d, c in used if c]
            if not used:
                return

            def old_span(d: date) -> tuple[datetime, datetime]:
                begin = datetime.combine(d, clock_time(0), tzinfo=old_tz)
                finish = datetime.combine(d + timedelta(days=1), clock_time(0),
                                          tzinfo=old_tz)
                return begin, finish

            held_until = max(old_span(d)[1] for d, _ in used)
            if last_use is not None and last_use > now:
                last_use = None                     # a clock ahead: no help
            day = today
            while _local_midnight(day, new) < held_until:
                begin = _local_midnight(day, new)
                finish = _local_midnight(day + timedelta(days=1), new)
                if last_use is not None and last_use < begin:
                    # Every use was before this day began.
                    day += timedelta(days=1)
                    continue
                carried = sum(c for d, c in used
                              if old_span(d)[0] < finish and old_span(d)[1] > begin)
                if carried:
                    # Long enough to outlive the day it holds, which for a
                    # day after tomorrow is more than the usual TTL from now.
                    ttl = max(_ZONED_COUNTER_TTL,
                              int(finish.timestamp() - now.timestamp()) + 6 * 3600)
                    await self._cache.incr(
                        self._counter_key(subject, day.isoformat(), new),
                        ttl, amount=carried, required=True)
                day += timedelta(days=1)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc

    async def _zoned_resets_at(self, subject: str, zone: str | None) -> int:
        """When the allowance next comes back: for UTC days, the next UTC
        midnight exactly as before; in a zone, the first local midnight whose
        day is not already held by a move's carry (see `_carry`) — otherwise
        a westward move would tell the app a time at which the next day is
        still spent."""
        if not zone:
            return _resets_at(None)
        today = _local_today(zone)
        upcoming = [today + timedelta(days=n) for n in (1, 2, 3)]
        try:
            counts = await self._cache.get_many(
                [self._counter_key(subject, d.isoformat(), zone) for d in upcoming],
                required=True)
        except CacheUnavailable:
            # Best-effort: `reserve` calls this after its `INCR` has already
            # landed, and raising there would 503 a scan whose use is taken
            # and never refunded. The plain next local midnight is the answer
            # whenever no carry holds a later day, which is nearly always.
            return _resets_at(zone)
        for d, raw in zip(upcoming, counts):
            if int(raw or 0) < self._limit:
                return int(_local_midnight(d, zone).timestamp())
        return int(_local_midnight(upcoming[-1] + timedelta(days=1), zone).timestamp())

    async def _limit_for(self, subject: str, zone: str | None = None) -> int:
        """Today's limit for a free subject: the welcome allowance on the day
        it was granted, the daily limit otherwise. Costs nothing while the
        welcome is off. "Today" is the subject's day, in its zone when it
        has one."""
        first_day = await self._first_day_limit()
        if not first_day:
            return self._limit
        try:
            granted = await self._cache.get(self._welcome_key(subject), required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc
        return first_day if granted == _today(zone) else self._limit

    async def status(self, subject: str, is_pro: bool,
                     requested_zone: str | None = None,
                     last_use: str | None = None) -> QuotaStatus:
        if is_pro:
            return QuotaStatus(used=0, limit=self._limit, unlimited=True)
        zone = await self._resolve_zone(subject, requested_zone, last_use)
        limit = await self._limit_for(subject, zone)
        try:
            raw = await self._cache.get(self._counter_key(subject, zone=zone), required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc
        return QuotaStatus(used=int(raw or 0), limit=limit, unlimited=False,
                           zone=zone or "",
                           resets_at=await self._zoned_resets_at(subject, zone))

    async def check(self, subject: str, is_pro: bool,
                    requested_zone: str | None = None,
                    last_use: str | None = None) -> QuotaStatus:
        """Raise if the subject has no allowance left. Does not consume."""
        status = await self.status(subject, is_pro, requested_zone, last_use)
        if not status.unlimited and status.used >= status.limit:
            raise QuotaExceeded(
                _exhausted_message(status.limit),
                resets_at=status.resets_at,
                zone=status.zone or None,
            )
        return status

    async def reserve(self, subject: str, is_pro: bool,
                      requested_zone: str | None = None,
                      last_use: str | None = None) -> QuotaStatus:
        """Claim one use atomically, *before* the work runs.

        The `INCR`'s return value is the check: if it lands above the limit
        this request was not entitled to it, so the claim is handed straight
        back and `QuotaExceeded` is raised. Two requests cannot both receive
        the same number, which is what separates this from `check` + `consume`.

        The caller must `refund` if the work fails.
        """
        if is_pro:
            return QuotaStatus(used=0, limit=self._limit, unlimited=True)
        zone = await self._resolve_zone(subject, requested_zone, last_use)
        limit = await self._limit_for(subject, zone)
        # Read once and carried, so the refund cannot land on a different key
        # than the increment did.
        day = _today(zone)
        try:
            used = await self._cache.incr(
                self._counter_key(subject, day, zone), _counter_ttl(zone), required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc

        if used > limit:
            # Refused, so it must not leave the counter raised against the
            # next request — otherwise a burst would push the count
            # arbitrarily far past the limit and delay the reset.
            await self._release(subject, day, zone)
            raise QuotaExceeded(
                _exhausted_message(limit),
                resets_at=await self._zoned_resets_at(subject, zone),
                zone=zone,
            )
        return QuotaStatus(used=used, limit=limit, unlimited=False, day=day,
                           zone=zone or "",
                           resets_at=await self._zoned_resets_at(subject, zone))

    async def refund(self, subject: str, is_pro: bool,
                     day: str | None = None, zone: str | None = None) -> None:
        """Return a reservation whose work produced no result.

        `day` and `zone` are the day the reservation was counted against and
        the zone it was counted in — carried on the `QuotaStatus` that
        `reserve` returned. Without the day the key was
        recomputed from "now", so a scan reserved at 23:59:59 and refunded a
        second later decremented the *new* day's counter. The day it was
        actually taken from kept the use, so the user was charged for a scan
        that produced nothing; and if another scan had already reserved on the
        new day, its live reservation was handed back instead — two scans out
        of one allowance. A scan takes seconds and the boundary is one second
        wide per day, so this was rare and permanent rather than loud. The
        zone is carried for the same reason: the pin can move between the
        reservation and the refund, and the refund goes to the key the
        reservation came from, not to the zone in force now.

        Best-effort: a failed refund costs the user one scan, which is the
        same outcome the pre-reservation code had on every failure, so it is
        never worth failing the request over.
        """
        if is_pro:
            return
        await self._release(subject, day, zone or None)

    async def _release(self, subject: str, day: str | None = None,
                       zone: str | None = None) -> None:
        key = self._counter_key(subject, day, zone)
        ttl = _counter_ttl(zone)
        try:
            used = await self._cache.incr(
                key, ttl, amount=-1, required=True)
        except CacheUnavailable as exc:
            log.error("quota refund failed — user charged for nothing: %s", exc)
            return
        if used < 0:
            # Only reachable if the counter was reset underneath a live
            # reservation (an operator clearing it, or a key that expired).
            # No longer reachable by crossing midnight: `key` is the day the
            # reservation was taken from, and that day's counter still holds
            # it. Written back to the same key, not to a freshly computed one.
            try:
                await self._cache.set(key, "0", ttl, required=True)
            except CacheUnavailable:
                pass

    async def consume(self, subject: str, is_pro: bool,
                      requested_zone: str | None = None,
                      last_use: str | None = None) -> QuotaStatus:
        """Atomically record one use. Call only after the work succeeded."""
        if is_pro:
            return QuotaStatus(used=0, limit=self._limit, unlimited=True)
        zone = await self._resolve_zone(subject, requested_zone, last_use)
        limit = await self._limit_for(subject, zone)
        day = _today(zone)
        try:
            used = await self._cache.incr(
                self._counter_key(subject, day, zone), _counter_ttl(zone), required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc
        return QuotaStatus(used=used, limit=limit, unlimited=False, day=day,
                           zone=zone or "",
                           resets_at=await self._zoned_resets_at(subject, zone))

    async def note_exhausted(self, device_token: str | None) -> None:
        """Mark the *physical device* as having spent its allowance.

        Survives reinstall, which the per-install counter cannot. Failures are
        swallowed: this is a hardening signal, not a correctness dependency.

        Apple stamps the write with a month, and `starting_balance` reads that
        stamp — so re-marking an already-marked device is not a no-op, it
        refreshes the month the mark belongs to.

        bit1 is written True, not False. Apple only writes both bits at once,
        and bit1 is the welcome mark: writing False here would wipe it from a
        device that took the welcome and then spent its last scan. A device
        that has spent its allowance has had its welcome anyway.
        """
        if not device_token or self._device_check is None:
            return
        if not self._device_check.is_configured:
            return
        try:
            await self._device_check.update_bits(device_token, bit0=True, bit1=True)
        except Exception as exc:
            log.warning("devicecheck update failed: %s", exc)

    async def starting_balance(self, subject: str, device_token: str | None,
                               requested_zone: str | None = None,
                               last_use: str | None = None) -> int:
        """Free scans a *newly seen* subject should start with.

        `requested_zone` is the mint's `X-Time-Zone`. It is resolved first, so
        that a new subject's welcome is the welcome for its own day and a
        withheld allowance is written to the key its scans will be counted on.

        A fresh App Attest key id normally means a new install. If DeviceCheck
        says this hardware burned its allowance *this month*, the reinstall
        gets nothing back until the next one.

        "This month" is Apple's `last_update_time`, which is the only period
        DeviceCheck can express. It used to say "until the next reset" while no
        reset existed anywhere: `note_exhausted` is the only writer of bit0 in
        the repo and nothing ever cleared it. A bit that is never cleared, set
        for every free user who spends their scan, flags the whole free base
        permanently and denies each of them the first-day welcome on any
        future install of the app on that hardware.

        That reading, and this docstring, used to assume the bit was set on the
        second scan attempt of a day, i.e. on the server's refusal. It almost
        never was. The client stops at zero using the server's own count, so
        the refused request is never sent, and this check read a bit that
        nothing set: delete-and-reinstall handed back a fresh allowance, and
        the welcome with it. `auth.reserve_quota` now marks the device when a
        reservation takes the *last* scan. That does flag nearly every engaged
        free user, so the month scope above is what makes it tolerable.

        The cost falls on any new subject on that hardware in the same month,
        not only a reinstall. A re-attestation on the same phone is one too:
        the server lost the key's state, a restore to the same device, or an
        invalidated Secure Enclave key. Each loses that day's scan and the
        welcome, but not the scans after.

        bit1 is the welcome's own mark. Marking only on the last scan left the
        welcome open: with it armed, the last scan is the first-day
        allowance's, so a user who stopped one short and reinstalled was never
        marked, and every reinstall was welcomed again. `_welcome` now marks
        the hardware when it grants. A new subject on hardware marked only
        this way this month, a re-attestation included, gets the daily limit
        without the welcome.

        Missing tokens, and tokens Apple refuses, get the daily limit and no
        welcome. Only Apple being unreachable gets the benefit of the doubt.
        """
        zone = await self._resolve_zone(subject, requested_zone, last_use)
        try:
            # `_SEEN_TTL`, not `_COUNTER_TTL`. "Have I ever seen this subject"
            # is not a 30-hour question, and `cache.add` never refreshes an
            # existing key — `InMemoryCache.add` returns False without touching
            # the expiry and `RedisCache.add` is `SET … NX` — so the marker
            # expired 30 hours after the subject was *first* minted rather than
            # 30 hours after it was last used. Every subject, however active,
            # fell back into this `first_time` branch roughly every 30 hours
            # forever, which also re-ran the DeviceCheck query for the whole
            # active base on that cadence.
            #
            # A reinstall is unaffected either way: App Attest mints a new key
            # id, so a reinstall is a *different* subject with its own seen
            # marker. The short TTL only ever made the same subject look new.
            #
            # The value is the first-seen time, Unix seconds (1.13), which the
            # free first-week fixes are measured from (`billing.freefix`).
            # Written only here, by `add`, so it is the *first* time and never
            # refreshed. A subject seen before 1.13 holds "1", which
            # `first_seen` reads as no time at all.
            first_time = await self._cache.add(
                self._seen_key(subject), str(int(_now().timestamp())), _SEEN_TTL,
                required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc

        if not first_time:
            return await self._limit_for(subject, zone)   # already known, normal path

        if self._device_check is None or not self._device_check.is_configured:
            return await self._welcome(subject, zone=zone)
        if not device_token:
            # With DeviceCheck configured, a missing token is not "a device we
            # know nothing about" but a check that did not happen. The token is
            # optional on the wire and not covered by the attestation, so
            # leaving it out used to be a way to skip the check and take the
            # welcome on every reinstall. Without it the daily limit is still
            # granted. The genuine app always sends one unless `DCDevice`
            # fails, and in that rare case the user misses only the welcome.
            log.info("no devicecheck token on a new subject — no welcome")
            return await self._refuse_welcome(subject)

        try:
            bits = await self._device_check.query_bits(device_token)
        except DeviceCheckError as exc:
            if not exc.is_refusal:
                # Unreachable, or a 5xx. Apple's availability must not gate
                # our own service.
                log.warning("devicecheck query failed, granting default: %s", exc)
                # No `device_token`: the bits are unknown, and marking the
                # welcome would overwrite a bit0 this query could not see.
                return await self._welcome(subject, zone=zone)
            # Apple answered and refused: a malformed or forged token (400),
            # or credentials it will not accept (401). That is not an outage,
            # and treating it as one handed the welcome to anyone who sent
            # junk. No welcome, but the daily limit is still granted. A 401
            # means our key is wrong, which `/checkup` reports.
            log.warning("devicecheck refused the query — no welcome: %s", exc)
            return await self._refuse_welcome(subject)
        except Exception as exc:
            # Not Apple's availability. A key that cannot sign lands here,
            # and `/checkup` names it. So could a bug. Neither is a reason to
            # hand out the welcome.
            log.error("devicecheck query could not be made — no welcome: %s", exc)
            return await self._refuse_welcome(subject)

        if bits and (bits.get("bit0") or bits.get("bit1")):
            # The mark is only about the month it was written in. Apple returns
            # that month as `last_update_time`, and it was being discarded.
            stamp = str(bits.get("last_update_time") or "")[:7]
            if stamp != _utc_month():
                # Either an earlier month, or a shape we cannot read. Both are
                # "recency not established", and the branch above already
                # grants when Apple is simply unreachable — a hardening signal
                # must not outweigh a real user on a new phone. Clear it so
                # the next lookup is cheap and unambiguous.
                log.info("devicecheck mark is not from this month — granting",
                         extra={"stamp": stamp or "absent"})
                try:
                    await self._device_check.update_bits(
                        device_token, bit0=False, bit1=False)
                except Exception as exc:
                    log.warning("devicecheck reset failed: %s", exc)
                return await self._welcome(subject, device_token, zone)

            if not bits.get("bit0"):
                # The welcome was taken on this hardware this month, and its
                # allowance not used up. Today's scans are not known to be
                # spent, so the daily limit, but not a second welcome.
                log.info("devicecheck: welcome already taken on this device "
                         "this month — daily limit only")
                return await self._refuse_welcome(subject)

            log.info("reinstall detected via devicecheck — no fresh free scans")
            try:
                await self._cache.set(
                    self._counter_key(subject, zone=zone), str(self._limit),
                    _counter_ttl(zone), required=True)
            except CacheUnavailable:
                pass
            # Burn the welcome marker too. Without this the counter expires
            # with the day and the `seen` marker with it, so the very same
            # reinstall came back ~30h later, looked "new" again, and was
            # handed the FREE_SCANS_FIRST_DAY welcome the branch above just
            # refused. The marker outlives both, so the refusal sticks.
            try:
                await self._cache.add(
                    self._welcome_key(subject), _DENIED, _WELCOME_TTL, required=True)
            except CacheUnavailable:
                pass
            return 0
        return await self._welcome(subject, device_token, zone)

    async def _welcome(self, subject: str, device_token: str | None = None,
                       zone: str | None = None) -> int:
        """Grant the first-day allowance to a genuinely new subject, once.

        The welcome marker outlives every counter, so the allowance is handed
        out exactly once per subject — including a subject first seen while the
        welcome was switched off, which is what the `_DENIED` write below is
        for.

        `device_token` is passed only when DeviceCheck has just said this
        hardware carries no mark this month. A grant then sets bit1, so the
        next install on it this month is not welcomed again.

        The marker records the subject's day — the UTC day, or the day in
        `zone` — because `_limit_for` compares it with that same day.
        """
        first_day = await self._first_day_limit()
        if not first_day:
            # Record the refusal, do not just return. This path used to write
            # no marker at all, so a subject first seen while the welcome was
            # off carried nothing — and the moment the lever was armed, the
            # next recurrence of `first_time` reached the grant below, `add`
            # succeeded for an *existing* subject, and `_limit_for` handed them
            # the first-day allowance for the rest of that day. An existing
            # user who had already spent today's scan got extra paid Gemini
            # scans, once for every subject in the install base.
            #
            # It is not specific to the ops lever: raising FREE_SCANS_FIRST_DAY
            # from 0 as a Railway variable does exactly the same thing, and
            # did. It also contaminated the very funnel the lever exists to
            # measure, because the "first-day cohort" filled with existing
            # users.
            #
            # The mirror-image case — a DeviceCheck-recognised reinstall
            # claiming the welcome — was closed by writing `_DENIED` on the
            # refusal path in `starting_balance`. This is the same fix for the
            # other way in.
            return await self._refuse_welcome(subject)
        try:
            granted = await self._cache.add(
                self._welcome_key(subject), _today(zone), _WELCOME_TTL, required=True)
        except CacheUnavailable as exc:
            raise QuotaUnavailable(str(exc)) from exc
        if granted:
            log.info("welcome allowance granted", extra={"scans": first_day})
            if device_token:
                self._mark_welcomed(device_token)
            return first_day
        return await self._limit_for(subject, zone)

    def _mark_welcomed(self, device_token: str) -> None:
        """Set bit1 on this hardware, in the background.

        A round trip to Apple on the attestation path, which must not wait for
        it or fail because of it. bit0 is written False because the caller
        has just read it unset for this month, and Apple writes both bits.
        """
        device_check = self._device_check
        if device_check is None:
            return

        async def mark() -> None:
            try:
                await device_check.update_bits(device_token, bit0=False, bit1=True)
            except Exception as exc:
                log.warning("devicecheck welcome mark failed: %s", exc)

        task = asyncio.get_running_loop().create_task(mark())
        _background.add(task)
        task.add_done_callback(_background.discard)

    async def _refuse_welcome(self, subject: str) -> int:
        """The daily limit, with the refusal recorded so it sticks."""
        try:
            await self._cache.add(
                self._welcome_key(subject), _DENIED, _WELCOME_TTL, required=True)
        except CacheUnavailable:
            # Best-effort, like the reinstall refusal: failing a scan over a
            # marker would be worse than the allowance it guards. `add` is a
            # no-op when a marker already exists, so a genuinely new subject
            # arriving after the lever is armed still reaches the grant.
            pass
        return self._limit
