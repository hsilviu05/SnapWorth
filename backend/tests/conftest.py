"""Shared test wiring.

`TestClient(app)` does not run the lifespan unless used as a context manager, so
`auth.deps` would otherwise be unpopulated and every protected route would fail
with an AttributeError rather than exercising real behaviour. This fixture wires
the same objects startup would, backed by the in-memory cache.

The free-scan limit is set high by default so pre-existing tests (which issue
many scans to probe rate limits) are unaffected. Quota-specific tests build
their own `ScanQuota` with a realistic limit.
"""

from __future__ import annotations

import os
import sys

import pytest

from typing import TypeVar

_T = TypeVar("_T")


def not_none(value: _T | None) -> _T:
    """Assert a value is not None and return it, narrowed.

    For inline expressions where there is no binding to hang a plain
    `assert x is not None` on — `not_none(catalog.resolve("tnf")).canonical`.
    Several production helpers are Optional by signature but cannot return None
    for the inputs these tests give them; this states that, and fails with a
    clear message rather than an AttributeError on None if it ever changes.
    """
    assert value is not None
    return value

# The tests run in the environment CI gives them, never a developer's `.env`.
#
# `main` calls `load_dotenv()` at import, and `backend/.env` is kept as a copy
# of the production config: `ENVIRONMENT=production`, the real Gemini key, the
# token signing keys. Loaded into a test run, that turned every local `pytest`
# into a production-mode process (the OpenAPI exposure test failed on a clean
# `main` for exactly that reason) holding live credentials that one unmocked
# call away from a billed model request. CI has no `.env`, so it never saw it.
#
# Neutralised here, before anything imports `main`: `from dotenv import
# load_dotenv` binds whatever the module holds at that moment.
import dotenv  # noqa: E402

dotenv.load_dotenv = lambda *args, **kwargs: False
# What CI passes; `main` warns at import without one.
os.environ.setdefault("GEMINI_API_KEY", "ci-placeholder-not-real")
# No real backoff between model retries. Every test that fails the model
# through a route slept 0.4-0.6s in `_generate_with_retry` before its 502, and
# none of them is about the delay; the ones that are about retry timing patch
# `main._RETRY_BASE_DELAY` themselves. Read by `main` at import.
os.environ.setdefault("GEMINI_RETRY_BASE_DELAY", "0")

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from security import auth  # noqa: E402
from security import tokens  # noqa: E402
from core.cache import InMemoryCache, ResilientCache  # noqa: E402
from billing.entitlements import EntitlementService  # noqa: E402
from billing.quota import ScanQuota  # noqa: E402

TEST_TEAM_ID = "A93FGV7L5Y"
TEST_BUNDLE_ID = "eu.snapworth.app"
TEST_APP_ID = f"{TEST_TEAM_ID}.{TEST_BUNDLE_ID}"

# Deterministic signing key so token tests are reproducible.
TEST_TOKEN_KEYS = {"test": b"test-signing-secret-value-0123456789"}


def build_deps(*, enforce: bool = False, free_scans: int = 1_000_000) -> ResilientCache:
    """Populate `auth.deps` and return the cache backing it."""
    cache = ResilientCache(None, InMemoryCache())
    auth.deps.cache = cache
    auth.deps.signer = tokens.TokenSigner(dict(TEST_TOKEN_KEYS), "test")
    auth.deps.device_check = None
    auth.deps.entitlements = EntitlementService(
        cache, TEST_BUNDLE_ID, {"com.snapworth.monthly", "com.snapworth.yearly"})
    auth.deps.quota = ScanQuota(cache, None, limit=free_scans)

    cfg = auth.AuthConfig()
    cfg.team_id = TEST_TEAM_ID
    cfg.bundle_id = TEST_BUNDLE_ID
    cfg.enforce = enforce
    cfg.allow_development = True
    auth.deps.config = cfg
    return cache


@pytest.fixture(autouse=True)
def _wire_auth_deps():
    """Fresh, permissive deps for every test unless a test overrides them."""
    build_deps()
    yield
    build_deps()
