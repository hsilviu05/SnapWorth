"""Shared key-value cache.

Rate limits, entitlements, free-scan quota, attestation state and replay nonces
all need state that outlives a single process and is shared across replicas.
This is the one abstraction they go through.

The interface is deliberately narrow (get/set/incr/delete/add) so the Redis and
in-memory implementations cannot drift, and so callers can be tested without a
server running.

**Failure policy is per-call, not global.** Some state may safely fall back to
per-process (rate limits degrade to per-replica). Other state must *not* silently
succeed on failure — a quota check that fails open is a free-scan bypass. Callers
declare which they are via `required=`.
"""

from __future__ import annotations

import asyncio
import json
import logging
import os
import secrets
import time
from typing import Any, Callable, Protocol

log = logging.getLogger("snapworth.cache")


class CacheUnavailable(Exception):
    """The backing store could not serve a call that requires durability."""


class KeyValueStore(Protocol):
    """The three operations most callers actually need.

    `Cache` describes a full backend (add/incr/ping included) and is the right
    type for something implementing one. Callers that only read and write —
    comps — should depend on this instead: `ResilientCache` deliberately
    does not implement `ping`, so requiring the full protocol rejects the very
    object the application wires in. Auth holds a `ResilientCache` itself,
    because it needs `required` reads, which this protocol does not offer.
    """

    async def get(self, key: str) -> str | None: ...
    async def set(self, key: str, value: str,
                  ttl: int | None = None) -> None: ...
    async def delete(self, key: str) -> None: ...


class Cache(Protocol):
    async def get(self, key: str) -> str | None: ...
    async def get_many(self, keys: list[str]) -> list[str | None]: ...
    async def set(self, key: str, value: str, ttl: int | None = None) -> None: ...
    async def add(self, key: str, value: str, ttl: int | None = None) -> bool: ...
    async def incr(self, key: str, ttl: int | None = None, amount: int = 1) -> int: ...
    async def expire(self, key: str, ttl: int) -> None: ...
    async def delete(self, key: str) -> None: ...
    async def take(self, key: str) -> bool: ...
    async def ping(self) -> bool: ...


class InMemoryCache:
    """Process-local cache. Correct for one instance; a fallback everywhere else."""

    def __init__(self) -> None:
        self._data: dict[str, tuple[str, float | None]] = {}
        self._lock = asyncio.Lock()

    def _live(self, key: str) -> str | None:
        entry = self._data.get(key)
        if entry is None:
            return None
        value, expires = entry
        if expires is not None and expires < time.time():
            self._data.pop(key, None)
            return None
        return value

    async def get(self, key: str) -> str | None:
        async with self._lock:
            return self._live(key)

    async def get_many(self, keys: list[str]) -> list[str | None]:
        async with self._lock:
            return [self._live(key) for key in keys]

    async def set(self, key: str, value: str, ttl: int | None = None) -> None:
        async with self._lock:
            self._data[key] = (value, time.time() + ttl if ttl else None)

    async def add(self, key: str, value: str, ttl: int | None = None) -> bool:
        """Set only if absent. Returns True when this call created the key."""
        async with self._lock:
            if self._live(key) is not None:
                return False
            self._data[key] = (value, time.time() + ttl if ttl else None)
            return True

    async def incr(self, key: str, ttl: int | None = None, amount: int = 1) -> int:
        async with self._lock:
            current = self._live(key)
            nxt = int(current or 0) + amount
            # Preserve the original expiry so a counter can't be extended
            # indefinitely by continued use.
            existing_expiry = self._data.get(key, (None, None))[1]
            expiry = existing_expiry if current is not None else (
                time.time() + ttl if ttl else None
            )
            self._data[key] = (str(nxt), expiry)
            return nxt

    async def expire(self, key: str, ttl: int) -> None:
        """Give a live key `ttl` seconds from now. A missing key stays missing."""
        async with self._lock:
            value = self._live(key)
            if value is not None:
                self._data[key] = (value, time.time() + ttl)

    async def delete(self, key: str) -> None:
        async with self._lock:
            self._data.pop(key, None)

    async def take(self, key: str) -> bool:
        """Delete `key`. True only for the call that removed a live value."""
        async with self._lock:
            present = self._live(key) is not None
            self._data.pop(key, None)
            return present

    async def ping(self) -> bool:
        return True


class RedisCache:
    """Redis-backed cache with pooling and bounded timeouts.

    `once` is a client that never sends a command twice, for `add`, `incr` and
    `take`, whose answer depends on what is already there. When Redis had
    applied one and only its reply was late, the second send counted one scan
    as two, or told a caller that its own write was someone else's. Those now
    raise, and the caller's `required` policy decides. Repeating anything else
    here is harmless. Defaults to `client`.
    """

    def __init__(self, client, once=None) -> None:
        self._redis = client
        self._redis_once = client if once is None else once

    async def get(self, key: str) -> str | None:
        return await self._redis.get(key)

    async def get_many(self, keys: list[str]) -> list[str | None]:
        """One MGET, so a report reading a month of daily counters waits for
        one round trip instead of one per key."""
        if not keys:
            return []
        return list(await self._redis.mget(keys))

    async def set(self, key: str, value: str, ttl: int | None = None) -> None:
        await self._redis.set(key, value, ex=ttl)

    async def add(self, key: str, value: str, ttl: int | None = None) -> bool:
        return bool(await self._redis_once.set(key, value, ex=ttl, nx=True))

    async def incr(self, key: str, ttl: int | None = None, amount: int = 1) -> int:
        # Pipeline so INCR and EXPIRE are one round-trip. NX on the expire means
        # the window is anchored to first use, not extended on every hit.
        async with self._redis_once.pipeline(transaction=True) as pipe:
            pipe.incrby(key, amount)
            if ttl:
                pipe.expire(key, ttl, nx=True)
            results = await pipe.execute()
        return int(results[0])

    async def expire(self, key: str, ttl: int) -> None:
        # Plain EXPIRE: unlike `incr`'s, this one is meant to extend.
        await self._redis.expire(key, ttl)

    async def delete(self, key: str) -> None:
        await self._redis.delete(key)

    async def take(self, key: str) -> bool:
        # DEL answers how many keys it removed, in one atomic command, so two
        # callers racing on one key cannot both see it removed.
        return bool(await self._redis_once.delete(key))

    async def ping(self) -> bool:
        return bool(await self._redis.ping())

    async def info(self) -> dict:
        """Redis's own INFO: memory, eviction policy, persistence, evictions."""
        return dict(await self._redis.info())


# Written by `ResilientCache.health`. Short-lived: it proves a write works and
# should not outlast the probe that wrote it.
HEALTH_PROBE_KEY = "health:probe"
HEALTH_PROBE_TTL = 60


class ResilientCache:
    """Prefers Redis; degrades to process memory, and reports health.

    `required=True` calls raise `CacheUnavailable` instead of silently using the
    local fallback. Anything that gates paid resources must pass it — a
    quota check that fails open is worse than one that fails closed.

    **`configured` records operator intent, not reachability.** Those are
    different states and conflating them is a fail-open bug: an operator who ran
    a single instance without Redis has made the in-process store authoritative,
    but an operator who set `REDIS_URL` and hit a transient outage has *not*.
    Only the first may satisfy a `required` call from memory.
    """

    def __init__(self, primary: Cache | None, fallback: InMemoryCache,
                 *, configured: bool = False) -> None:
        self._primary = primary
        self._fallback = fallback
        self._configured = configured or primary is not None
        self._degraded_since: float | None = None
        self._failures = 0
        # Told `True` when the primary starts failing and `False` when it
        # answers again — on every transition, which is not the same as rarely:
        # a Redis that answers reads and refuses writes (full, `noeviction`)
        # transitions on nearly every request, so a listener must debounce.
        # Wired by main to the ops bot, because a Redis outage fails every free
        # scan closed and this object is the only thing that sees it happen.
        # Injected rather than imported: the cache must not depend on the
        # notifier.
        self.on_change: Callable[[bool], None] | None = None

    @property
    def is_degraded(self) -> bool:
        return self._primary is None or self._degraded_since is not None

    @property
    def is_configured(self) -> bool:
        """True when a durable backend was *intended*, reachable or not."""
        return self._configured

    @property
    def backend(self) -> str:
        if self._primary is None:
            return "redis-unavailable" if self._configured else "memory"
        return "redis-degraded" if self._degraded_since else "redis"

    def _mark_down(self, exc: Exception) -> None:
        self._failures += 1
        if self._degraded_since is None:
            self._degraded_since = time.time()
            log.error("cache unavailable, degrading to in-process: %s", exc)
            self._announce(True)

    def _mark_up(self) -> None:
        if self._degraded_since is not None:
            log.info("cache recovered after %.0fs", time.time() - self._degraded_since)
            self._degraded_since = None
            self._failures = 0
            self._announce(False)

    def _announce(self, degraded: bool) -> None:
        if self.on_change is None:
            return
        try:
            self.on_change(degraded)
        except Exception as exc:
            # Runs inside a cache call; a broken listener must never turn into
            # a failed quota check.
            log.warning("cache state listener failed: %s", type(exc).__name__)

    async def _call(self, method: str, *args, required: bool = False, **kwargs) -> Any:
        if self._primary is not None:
            try:
                result = await getattr(self._primary, method)(*args, **kwargs)
                self._mark_up()
                return result
            except Exception as exc:
                self._mark_down(exc)
                # A *configured* backend that is failing means we may be one of
                # several replicas whose local state is not authoritative, so a
                # `required` call must fail closed rather than trust memory.
                if required:
                    raise CacheUnavailable(str(exc)) from exc
        elif self._configured and required:
            # A durable backend was configured but never connected (startup ping
            # failed, or the client could not be built). Process memory is NOT
            # authoritative here — other replicas hold their own copies — so a
            # call that gates a paid resource must fail closed.
            raise CacheUnavailable("durable cache is configured but unavailable")
        # No backend configured at all is a different situation: this is a
        # single-instance deployment and the in-process store *is* the source of
        # truth. `build_cache` warns loudly at startup; failing every quota check
        # here would take the service down instead.
        return await getattr(self._fallback, method)(*args, **kwargs)

    async def get(self, key: str, *, required: bool = False) -> str | None:
        return await self._call("get", key, required=required)

    async def get_many(self, keys: list[str], *, required: bool = False) -> list[str | None]:
        """`get` for each key, in order, in one call to the backend."""
        return await self._call("get_many", keys, required=required)

    async def set(self, key: str, value: str, ttl: int | None = None,
                  *, required: bool = False) -> None:
        await self._call("set", key, value, ttl, required=required)

    async def add(self, key: str, value: str, ttl: int | None = None,
                  *, required: bool = False) -> bool:
        return await self._call("add", key, value, ttl, required=required)

    async def incr(self, key: str, ttl: int | None = None, amount: int = 1,
                   *, required: bool = False) -> int:
        return await self._call("incr", key, ttl, amount, required=required)

    async def expire(self, key: str, ttl: int, *, required: bool = False) -> None:
        """Reset a live key's lifetime to `ttl`. `incr` anchors a counter's
        expiry to its first use; this is for a counter that has to outlive
        what it counts."""
        await self._call("expire", key, ttl, required=required)

    async def delete(self, key: str, *, required: bool = False) -> None:
        await self._call("delete", key, required=required)

    async def take(self, key: str, *, required: bool = False) -> bool:
        """Delete `key` and say whether this call removed it: a single-use
        value is spent by exactly one caller, however many race for it."""
        return await self._call("take", key, required=required)

    async def health(self) -> dict:
        ok = False
        if self._primary is not None:
            try:
                # A write, not PING. A Redis at `maxmemory` under `noeviction`
                # still answers PING and GET while refusing every SET and INCR
                # with OOM — so every free scan 503s, attestation state cannot
                # be stored, and a PING probe called the cache healthy through
                # all of it. Readiness exists to catch exactly that.
                await self._primary.set(HEALTH_PROBE_KEY, str(int(time.time())),
                                        HEALTH_PROBE_TTL)
                ok = True
                self._mark_up()
            except Exception as exc:
                self._mark_down(exc)
        # An unconfigured cache is healthy by definition — memory is the source
        # of truth. A *configured* one is healthy only if it actually answers.
        healthy = ok if self._configured else True
        return {"backend": self.backend, "healthy": healthy,
                "configured": self._configured,
                "degraded": self.is_degraded, "failures": self._failures}

    async def redis_info(self) -> dict | None:
        """The primary's INFO, for the operator's checkup; None without Redis.

        Diagnostic only — a failure here says nothing health() has not, so it
        neither raises nor moves the degraded state.
        """
        info = getattr(self._primary, "info", None)
        if info is None:
            return None
        try:
            return await info()
        except Exception as exc:
            log.warning("redis INFO failed: %s", type(exc).__name__)
            return None


#: Default pool ceiling. Overridable, but never at the cost of booting.
DEFAULT_REDIS_MAX_CONNECTIONS = 50


async def add_to_json_set(cache: "ResilientCache", key: str, member: str,
                          ttl: int | None, *, wait_seconds: float = 2.0) -> None:
    """Add `member` to the sorted JSON list at `key`, under a short lock.

    For the few small lists that stand in for listing keys, such as which
    currencies a month has money in. Unlocked, two writers each read the list
    without the other's member and the second write dropped the first's.
    Raises `CacheUnavailable` if the lock cannot be had in `wait_seconds`.
    """
    lock, token = f"{key}:lock", secrets.token_hex(8)
    deadline = time.monotonic() + wait_seconds
    while not await cache.add(lock, token, 5):
        if time.monotonic() >= deadline:
            raise CacheUnavailable(f"{key} is locked")
        await asyncio.sleep(0.02)
    try:
        try:
            known = set(json.loads(await cache.get(key) or "[]"))
        except ValueError:
            known = set()
        if member not in known:
            known.add(member)
            await cache.set(key, json.dumps(sorted(known)), ttl)
    finally:
        if await cache.get(lock) == token:
            await cache.delete(lock)


def _max_connections() -> int:
    """`REDIS_MAX_CONNECTIONS`, or the default if it is not a usable number.

    `int(os.environ[...])` raised `ValueError` on `"50 "`-with-a-comment, on an
    empty override, and on anything a deploy tool substituted wrong — inside
    the startup path, so a typo in a tuning knob took the whole service down.
    A pool size is the least important thing in this function; it must not be
    able to stop the process starting.
    """
    raw = os.environ.get("REDIS_MAX_CONNECTIONS", "").strip()
    if not raw:
        return DEFAULT_REDIS_MAX_CONNECTIONS
    try:
        value = int(raw)
    except ValueError:
        log.error("REDIS_MAX_CONNECTIONS is not a number (%r) — using %d",
                  raw, DEFAULT_REDIS_MAX_CONNECTIONS)
        return DEFAULT_REDIS_MAX_CONNECTIONS
    if value < 1:
        log.error("REDIS_MAX_CONNECTIONS must be at least 1 (got %d) — using %d",
                  value, DEFAULT_REDIS_MAX_CONNECTIONS)
        return DEFAULT_REDIS_MAX_CONNECTIONS
    return value


def build_redis_client(url: str, *, resend: bool = True):
    """Create a pooled async Redis client, or None if unavailable.

    `resend=False` for commands that must not be sent twice (`RedisCache`).
    A connection that went stale while idle is still replaced before use.
    """
    try:
        import redis.asyncio as aioredis
        from redis.asyncio.retry import Retry
        from redis.backoff import NoBackoff
    except ImportError:
        log.error("REDIS_URL is set but the redis package is not installed")
        return None

    try:
        return aioredis.from_url(
            url,
            encoding="utf-8",
            decode_responses=True,
            # Bounded so a hung Redis can never hold a request open.
            socket_connect_timeout=2,
            socket_timeout=2,
            socket_keepalive=True,
            health_check_interval=30,
            retry_on_timeout=resend,
            retry=None if resend else Retry(NoBackoff(), 0),
            max_connections=_max_connections(),
        )
    except Exception as exc:
        # `from_url` parses eagerly and raises `ValueError` for a scheme that
        # is not redis/rediss/unix, and for a port that is not an integer. That
        # escaped through `build_cache` into the lifespan hook, so one mistyped
        # environment variable was not a degraded replica — it was a
        # crash-looping one, and a total outage.
        #
        # `None` here routes into the same path as a missing redis package,
        # three lines below: the process starts, the failure is loud, and
        # `configured=True` keeps `required` operations failing *closed*, so a
        # broken URL cannot hand anyone free Pro. Degraded and shouting beats
        # gone, and it is the choice this module already made for the other
        # unrecoverable misconfiguration in it.
        log.error("REDIS_URL could not be used (%s: %s) — starting degraded; "
                  "durable state is unavailable until this is fixed",
                  type(exc).__name__, exc)
        return None


async def build_cache() -> ResilientCache:
    fallback = InMemoryCache()
    url = os.environ.get("REDIS_URL", "").strip()
    if not url:
        log.warning(
            "REDIS_URL not set — entitlements, quota and rate limits are "
            "per-process and reset on deploy. Required before running >1 replica."
        )
        return ResilientCache(None, fallback)

    client = build_redis_client(url)
    if client is None:
        # The package is missing — this cannot recover at runtime, but the
        # operator did ask for durability, so `required` calls must still fail
        # closed rather than silently trusting per-process state.
        return ResilientCache(None, fallback, configured=True)
    try:
        await client.ping()
        log.info("redis cache connected")
    except Exception as exc:
        # Keep the client. redis-py's pool reconnects transparently, so a
        # startup blip must not permanently downgrade the process — the old
        # behaviour discarded the client and never retried, which turned a
        # 5-second outage into a fail-open quota for the life of the replica.
        log.error("redis ping failed at startup, will retry on demand: %s", exc)
    once = build_redis_client(url, resend=False)
    return ResilientCache(RedisCache(client, once), fallback, configured=True)
