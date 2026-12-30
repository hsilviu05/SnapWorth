"""Free fixes during a free user's first week (1.13).

A wrong first answer used to be a dead end on the free tier: "Not this item?",
"Could also be" and the tag re-read were Pro, and the day's scan had already
gone on the wrong item. For the first seven days after a subject is first
seen, one fix of each scan is free and does not touch the allowance.

What makes it a fix rather than a free scan, all checked here, server-side:

* **It is of a scan this subject made.** At scan time a 1.13 build asks for
  an offer (`X-Fix-Offer`), and a free subject in its first week is handed an
  opaque reference (`X-Fix-Ref`). The record behind it names the subject, by
  a keyed tag rather than its id, and nothing else but the photo's
  fingerprint. The fix sends the reference back (`fix_of`).
* **It is of the same photo.** The app re-reads the copy it kept in My Finds,
  which is the uploaded photo downscaled and re-encoded, so the bytes never
  match and a byte hash would refuse every genuine fix. The fingerprint is a
  128-bit difference hash, which survives that and nothing much else: on
  synthetic scenes the stored-copy round trip moved 0–2 bits and unrelated
  scenes were 39 or more apart (`tests/test_free_fix.py` holds the line at
  `MAX_DISTANCE`). A tag re-read adds a label photo, which is the
  point of it; the item photo still has to match.
* **Once.** The claim is an `add` on a per-reference key, so two racing fixes
  get one free answer between them. A fix whose model call fails hands its
  claim back, as a failed scan hands back its reservation.
* **In the first week.** Measured from the subject's first-seen time, which
  `ScanQuota.starting_balance` now records. A subject first seen before 1.13
  carries "1" there and no time, and is outside the week — the honest answer,
  since nobody can say when its week was.
* **Fails closed.** Any cache error is "no free fix", and the request goes
  the normal way, which itself refuses when the cache is down.

A request without `fix_of`, which is every request from 1.12.1, never reaches
`claim`; one without `X-Fix-Offer` never reaches `offer`.
"""

from __future__ import annotations

import asyncio
import io
import json
import logging
import re
import secrets
from dataclasses import dataclass
from datetime import timedelta

from billing import quota as quota_module
from core.cache import CacheUnavailable
from security import auditlog

log = logging.getLogger("snapworth.freefix")

#: How long after first being seen a subject's fixes are free.
FREE_FIX_WINDOW = timedelta(days=7)

#: Bits of the 128 that may differ between the scanned photo and the fix's.
#: The stored-copy round trip moved 0–2 on synthetic scenes, unrelated
#: scenes 39 or more. Not yet measured on real photos (see the report).
MAX_DISTANCE = 12

#: A fingerprint with fewer set bits than this, or more than its complement,
#: is a flat image (a blank wall, a solid colour), and every flat image looks
#: like every other. No offer is made for one.
_MIN_STRUCTURE = 8

#: `secrets.token_urlsafe(16)`: 22 characters of the URL-safe alphabet.
_REF_PATTERN = re.compile(r"^[A-Za-z0-9_-]{22}$")


def fingerprint(data: bytes) -> int | None:
    """A 128-bit difference hash of an image: 64 bits across, 64 down.

    `draft` lets the JPEG decoder scale by 1/8 while decoding, so a 1568 px
    photo costs a fraction of a full decode. None when the bytes cannot be
    decoded, which makes no offer and matches nothing."""
    try:
        from PIL import Image
        with Image.open(io.BytesIO(data)) as img:
            img.draft("L", (64, 64))
            gray = img.convert("L")
        # One byte a pixel, row by row: 9 wide by 8 high, then 8 by 9.
        across = gray.resize((9, 8), Image.Resampling.BILINEAR).tobytes()
        down = gray.resize((8, 9), Image.Resampling.BILINEAR).tobytes()
    except Exception as exc:
        log.info("fingerprint failed: %s", exc)
        return None
    bits = 0
    for y in range(8):
        for x in range(8):
            bits = (bits << 1) | (across[y * 9 + x] > across[y * 9 + x + 1])
    for y in range(8):
        for x in range(8):
            bits = (bits << 1) | (down[y * 8 + x] > down[(y + 1) * 8 + x])
    return bits


def distance(a: int, b: int) -> int:
    return bin(a ^ b).count("1")


def _structured(fp: int) -> bool:
    ones = bin(fp).count("1")
    return _MIN_STRUCTURE <= ones <= 128 - _MIN_STRUCTURE


@dataclass(frozen=True)
class Claim:
    """A free fix granted to one request, to hand back if its work fails."""
    ref: str


class FreeFixes:
    def __init__(self, cache, quota) -> None:
        self._cache = cache
        self._quota = quota

    @staticmethod
    def _ref_key(ref: str) -> str:
        return f"fix:ref:{ref}"

    @staticmethod
    def _used_key(ref: str) -> str:
        return f"fix:used:{ref}"

    @staticmethod
    def _tag(subject: str) -> str:
        return auditlog.keyed_tag("freefix", subject, 16)

    async def _week_left(self, subject: str) -> int:
        """Seconds of the subject's first week still to run; 0 outside it or
        when that cannot be read."""
        try:
            first = await self._quota.first_seen(subject)
        except quota_module.QuotaUnavailable:
            return 0
        if first is None:
            return 0
        left = (first + FREE_FIX_WINDOW - quota_module._now()).total_seconds()
        return max(0, int(left))

    async def offer(self, subject: str, image: bytes) -> str | None:
        """A reference for a free fix of this scan, or None.

        Called after a free subject's photo scan has been delivered, and only
        when the app asked. The record lives until the subject's week ends,
        never longer, because past that it can only be refused."""
        ttl = await self._week_left(subject)
        if ttl <= 0:
            return None
        fp = await asyncio.to_thread(fingerprint, image)
        if fp is None or not _structured(fp):
            return None
        ref = secrets.token_urlsafe(16)
        record = json.dumps({"s": self._tag(subject), "f": f"{fp:032x}"})
        try:
            await self._cache.set(self._ref_key(ref), record, ttl, required=True)
        except CacheUnavailable:
            return None
        return ref

    async def claim(self, ref: str, subject: str, image: bytes) -> Claim | None:
        """The free fix `ref` offers, for this subject and this photo, or None.

        Every check that can be made without spending the claim is made
        first, so a refused attempt (another subject, another photo, the week
        over) leaves the one fix for the genuine request."""
        if not _REF_PATTERN.match(ref or ""):
            return None
        try:
            raw = await self._cache.get(self._ref_key(ref), required=True)
        except CacheUnavailable:
            return None
        if not raw:
            return None
        try:
            record = json.loads(raw)
            stored = int(record["f"], 16)
            owner = str(record["s"])
        except (ValueError, KeyError, TypeError):
            return None
        if not secrets.compare_digest(owner, self._tag(subject)):
            log.info("free fix refused: another subject's scan")
            return None
        ttl = await self._week_left(subject)
        if ttl <= 0:
            return None
        fp = await asyncio.to_thread(fingerprint, image)
        if fp is None or distance(fp, stored) > MAX_DISTANCE:
            log.info("free fix refused: not the scanned photo")
            return None
        try:
            first = await self._cache.add(self._used_key(ref), "1", ttl, required=True)
        except CacheUnavailable:
            return None
        if not first:
            return None
        return Claim(ref=ref)

    async def release(self, claim: Claim) -> None:
        """Hand a claim back: the fix produced nothing the user saw.

        Best-effort, like a quota refund. A failed release costs the user
        their free fix, never a scan."""
        try:
            await self._cache.delete(self._used_key(claim.ref), required=True)
        except CacheUnavailable as exc:
            log.error("free fix release failed: %s", exc)
