"""Startup resilience of the cache layer.

The service must boot. A misconfigured `REDIS_URL` is an operator mistake to
shout about, not a reason for a container to crash-loop — and `cache.py` had
already decided that, for the one unrecoverable misconfiguration it handled
(the redis package missing). A malformed URL took the identical situation and
killed the process instead, because `redis.asyncio.from_url` parses eagerly and
raises `ValueError` straight through `build_cache` into the lifespan hook.

The safety property that makes degrading acceptable is asserted here too: a
cache that was *configured* and could not be built keeps `required` operations
failing closed, so a typo cannot hand anyone free Pro.
"""

from __future__ import annotations

import asyncio
import os
import sys

import pytest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from core import cache as cache_module  # noqa: E402
from core.cache import CacheUnavailable  # noqa: E402


# ── Client construction ──────────────────────────────────────────────────────

class TestBuildRedisClient:
    @pytest.mark.parametrize("url", [
        "http://cache.internal:6379",        # wrong scheme
        "not-a-url",                         # no scheme at all
        "redis://cache.internal:notaport/0",  # port is not an integer
        "",                                  # substituted-empty by a deploy tool
    ])
    def test_a_malformed_url_returns_none_rather_than_raising(self, url):
        assert cache_module.build_redis_client(url) is None

    def test_a_garbage_pool_size_does_not_cost_us_redis(self, monkeypatch):
        """The distinction the `from_url` guard alone does not make.

        With the guard in place, an unguarded `int(os.environ[...])` no longer
        crashes — the ValueError is simply caught — so the *crash* property
        cannot tell the two apart, and a mutation run confirmed that. But
        catching it discards the whole client and runs the replica degraded on
        a valid Redis, over a tuning knob. Parsing the pool size separately is
        what keeps a typo in `REDIS_MAX_CONNECTIONS` from costing durability,
        and this is the test that says so.
        """
        monkeypatch.setenv("REDIS_MAX_CONNECTIONS", "fifty")
        client = cache_module.build_redis_client("redis://localhost:6379/0")
        assert client is not None, (
            "a bad pool size must fall back to the default, not throw away a "
            "perfectly good Redis URL")
        assert client.connection_pool.max_connections == \
            cache_module.DEFAULT_REDIS_MAX_CONNECTIONS

    def test_a_usable_url_still_builds_a_client(self):
        """The guard must not swallow the working case.

        No connection is attempted by `from_url`, so this needs no Redis.
        """
        client = cache_module.build_redis_client("redis://localhost:6379/0")
        assert client is not None


# ── Pool sizing ──────────────────────────────────────────────────────────────

class TestMaxConnections:
    @pytest.fixture(autouse=True)
    def _clean_env(self, monkeypatch):
        monkeypatch.delenv("REDIS_MAX_CONNECTIONS", raising=False)

    def test_default_when_unset(self):
        assert cache_module._max_connections() == \
            cache_module.DEFAULT_REDIS_MAX_CONNECTIONS

    def test_a_valid_override_is_honoured(self, monkeypatch):
        monkeypatch.setenv("REDIS_MAX_CONNECTIONS", "12")
        assert cache_module._max_connections() == 12

    def test_surrounding_whitespace_is_tolerated(self, monkeypatch):
        monkeypatch.setenv("REDIS_MAX_CONNECTIONS", " 12 ")
        assert cache_module._max_connections() == 12

    @pytest.mark.parametrize("raw", ["", "   ", "fifty", "12.5", "1e3"])
    def test_an_unusable_value_falls_back_instead_of_raising(self, raw, monkeypatch):
        """A pool size is the least important thing in this module.

        `int(os.environ[...])` raised inside the startup path, so a typo in a
        tuning knob took the whole service down.
        """
        monkeypatch.setenv("REDIS_MAX_CONNECTIONS", raw)
        assert cache_module._max_connections() == \
            cache_module.DEFAULT_REDIS_MAX_CONNECTIONS

    @pytest.mark.parametrize("raw", ["0", "-1"])
    def test_a_pool_that_could_never_serve_a_request_is_refused(self, raw, monkeypatch):
        monkeypatch.setenv("REDIS_MAX_CONNECTIONS", raw)
        assert cache_module._max_connections() == \
            cache_module.DEFAULT_REDIS_MAX_CONNECTIONS


# ── build_cache ──────────────────────────────────────────────────────────────

class TestBuildCache:
    @pytest.mark.asyncio
    async def test_a_malformed_url_starts_degraded_not_dead(self, monkeypatch):
        monkeypatch.setenv("REDIS_URL", "http://cache.internal:6379")
        built = await cache_module.build_cache()
        assert built.is_degraded
        assert built.backend == "redis-unavailable"

    @pytest.mark.asyncio
    async def test_a_malformed_url_still_fails_required_calls_closed(self, monkeypatch):
        """The reason degrading is safe rather than convenient.

        Durability was *asked for*, so process memory is not authoritative —
        other replicas hold their own copies. Anything gating a paid resource
        must refuse to answer from memory, or a mistyped environment variable
        becomes free Pro for everyone.
        """
        monkeypatch.setenv("REDIS_URL", "redis://cache.internal:notaport/0")
        built = await cache_module.build_cache()
        assert built.is_configured, "operator intent survives an unusable URL"
        with pytest.raises(CacheUnavailable):
            await built.get("entitlement:someone", required=True)

    @pytest.mark.asyncio
    async def test_a_malformed_url_leaves_unrequired_calls_working(self, monkeypatch):
        """/scan must keep working. Quota goes per-process; that is the trade."""
        monkeypatch.setenv("REDIS_URL", "not-a-url")
        built = await cache_module.build_cache()
        await built.set("k", "v")
        assert await built.get("k") == "v"

    @pytest.mark.asyncio
    async def test_no_url_is_a_different_state_and_answers_required_calls(
            self, monkeypatch):
        """Single-instance deployment: memory *is* the source of truth.

        Included so the two states cannot be collapsed into one by a later
        simplification — that collapse is a fail-open bug in one direction and
        a total outage in the other.
        """
        monkeypatch.delenv("REDIS_URL", raising=False)
        built = await cache_module.build_cache()
        assert not built.is_configured
        assert await built.get("nothing", required=True) is None


# ── take: a single-use value is spent once ───────────────────────────────────

class TestTake:
    """`take` deletes a key and says whether this call removed it, so a
    single-use value (an App Attest challenge) admits one caller only."""

    def test_redis_take_reads_dels_count(self):
        import asyncio

        class _Client:
            def __init__(self):
                self.keys = {"chal:x": "1"}

            async def delete(self, key):
                return 1 if self.keys.pop(key, None) is not None else 0

        cache = cache_module.RedisCache(_Client())
        assert asyncio.run(cache.take("chal:x")) is True
        assert asyncio.run(cache.take("chal:x")) is False

    def test_memory_take_ignores_an_expired_value(self):
        import asyncio
        import time

        memory = cache_module.InMemoryCache()
        memory._data["chal:x"] = ("1", time.time() - 1)
        assert asyncio.run(memory.take("chal:x")) is False
        assert "chal:x" not in memory._data


# ── A command whose answer matters is sent once ──────────────────────────────

class _LateRedis:
    """Enough of Redis to apply INCRBY, SET NX and DEL, and be late with the
    first reply to one: longer than the client waits."""

    def __init__(self) -> None:
        self.data: dict[str, int | str] = {}
        self.sent: list[str] = []
        self.late = 0.0

    def _apply(self, name: str, args: list[str]) -> bytes:
        if name == "INCRBY":
            value = int(self.data.get(args[0], 0)) + int(args[1])
            self.data[args[0]] = value
            return b":%d\r\n" % value
        if name == "SET":
            if "NX" in args and args[0] in self.data:
                return b"$-1\r\n"
            self.data[args[0]] = args[1]
            return b"+OK\r\n"
        if name == "DEL":
            return b":%d\r\n" % (self.data.pop(args[0], None) is not None)
        if name == "EXPIRE":
            return b":1\r\n"
        if name == "HELLO":
            return b"-ERR unknown command\r\n"
        return b"+PONG\r\n" if name == "PING" else b"+OK\r\n"

    async def serve(self, reader, writer) -> None:
        queued: list[bytes] | None = None
        try:
            while line := await reader.readline():
                words = []
                for _ in range(int(line[1:])):
                    size = int((await reader.readline())[1:])
                    words.append((await reader.readexactly(size + 2))[:-2].decode())
                name, args = words[0].upper(), words[1:]
                if name == "MULTI":
                    queued, reply = [], b"+OK\r\n"
                elif name == "EXEC":
                    reply = b"*%d\r\n" % len(queued or []) + b"".join(queued or [])
                    queued = None
                else:
                    reply = self._apply(name, args)
                    if name in ("INCRBY", "SET", "DEL"):
                        self.sent.append(name)
                    if queued is not None:
                        queued.append(reply)
                        reply = b"+QUEUED\r\n"
                if self.late and queued is None and name in ("EXEC", "SET", "DEL"):
                    late, self.late = self.late, 0.0
                    await asyncio.sleep(late)
                writer.write(reply)
                await writer.drain()
        except (ConnectionError, asyncio.IncompleteReadError):
            pass
        finally:
            writer.close()


class TestSentOnce:
    """A reply later than the timeout used to have the command sent again:
    one scan counted as two, and a caller told its own write was another's."""

    @pytest.mark.parametrize("call, command", [
        (lambda c: c.incr("quota", 60, required=True), "INCRBY"),
        (lambda c: c.add("claim", "1", 60, required=True), "SET"),
        (lambda c: c.take("challenge", required=True), "DEL"),
    ], ids=["incr", "add", "take"])
    def test_a_late_reply_is_an_outage_not_a_second_send(
            self, monkeypatch, call, command):
        async def run():
            redis = _LateRedis()
            redis.data["challenge"] = "1"
            server = await asyncio.start_server(redis.serve, "127.0.0.1", 0)
            port = server.sockets[0].getsockname()[1]
            monkeypatch.setenv("REDIS_URL", f"redis://127.0.0.1:{port}/0")
            cache = await cache_module.build_cache()
            clients = [client for name in ("_redis", "_redis_once")
                       if (client := getattr(cache._primary, name, None))]
            for client in clients:
                client.connection_pool.connection_kwargs["socket_timeout"] = 0.3
                await client.connection_pool.disconnect()
            try:
                redis.late = 0.6
                with pytest.raises(CacheUnavailable):
                    await call(cache)
                await asyncio.sleep(0.5)
                assert redis.sent == [command]
                # And the next call is answered normally.
                assert await cache.incr("other", 60, required=True) == 1
            finally:
                for client in clients:
                    await client.aclose()
                server.close()
        asyncio.run(run())
