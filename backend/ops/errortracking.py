"""Error reports to Sentry: off unless SENTRY_DSN is set.

What Sentry adds over the logs is grouping and a stack trace: the same failure
across a thousand scans is one issue with the line it came from, rather than a
thousand log lines to grep. It is errors only. No tracing, no profiling, no
Sentry Logs, no release-health sessions: each of those is another stream of
request data leaving the server, and none is needed to answer "what broke".

Everything the SDK would collect by default is turned off here, because its
defaults are written for a web app with consenting logged-in users and this
server takes photos and bearer tokens from anonymous devices:

* request bodies: a /scan body is the user's photo; every other body is what
  they typed;
* request headers, except a short allowlist: `Authorization` carries the
  session token and `x-device-id` the device identifier;
* cookies, query strings and the client IP (`user_info`);
* local variables in stack frames, which on the scan path hold image bytes,
  prompts and the model's raw reply;
* the Google GenAI integration, which records prompts and replies on spans,
  and the Redis integration, whose breadcrumbs carry keys that embed device
  pseudonyms.

`_scrub_event` then runs `observability.redact` over every string left in the
event, breadcrumbs included. That is needed and not belt-and-braces: the
logging integration reads a record in `Logger.callHandlers`, before any
handler's filters run, so `RedactionFilter` never sees what goes to Sentry.

The privacy policy names Sentry and says what it receives. Change the two
together (backend `/privacy` and the app's `PrivacyPolicy`).
"""

from __future__ import annotations

import logging
from collections.abc import Mapping
from typing import Any
from urllib.parse import urlsplit, urlunsplit

from ops.observability import redact

log = logging.getLogger("snapworth.errortracking")

#: Request headers an error report keeps. Matched by Sentry as substrings of
#: the header name, case-insensitively; anything else is sent as "[Filtered]".
#: The build (in the User-Agent) and the request id are what tie a report to a
#: phone's build and to the log lines around it.
HEADER_ALLOWLIST = ["user-agent", "content-type", "content-length", "x-request-id"]

#: Keys of `event["request"]` that survive `_scrub_event`. Drops `data`,
#: `cookies`, `env` and `query_string` even if an integration sets them in a
#: future SDK despite `data_collection`.
_REQUEST_KEYS = ("method", "url", "headers")

#: Bound on the walk in `_redact_all`. Sentry events nest a handful of levels
#: (exception → values → stacktrace → frames → frame); this is well past that.
_MAX_DEPTH = 12


def _redact_all(value: Any, depth: int = 0) -> Any:
    if isinstance(value, str):
        return redact(value)
    if depth >= _MAX_DEPTH:
        return value
    if isinstance(value, dict):
        return {k: _redact_all(v, depth + 1) for k, v in value.items()}
    if isinstance(value, list):
        return [_redact_all(v, depth + 1) for v in value]
    if isinstance(value, tuple):
        return tuple(_redact_all(v, depth + 1) for v in value)
    return value


def _strip_query(url: str) -> str:
    try:
        parts = urlsplit(url)
    except ValueError:
        return ""
    return urlunsplit((parts.scheme, parts.netloc, parts.path, "", ""))


# Typed `Any` at the SDK boundary: its `Event` and `Breadcrumb` TypedDicts live in
# the private `sentry_sdk._types`.
def _scrub_event(event: Any, hint: Any = None) -> Any:
    """`before_send`: drop what identifies a person, redact what is left.

    Never raises: a scrubber that fails would either lose the report or, worse,
    let the SDK send it unscrubbed. On any failure the event is dropped."""
    try:
        event.pop("user", None)
        request = event.get("request")
        if isinstance(request, dict):
            kept = {k: request[k] for k in _REQUEST_KEYS if k in request}
            if isinstance(kept.get("url"), str):
                kept["url"] = _strip_query(kept["url"])
            event["request"] = kept
        return _redact_all(event)
    except Exception:          # pragma: no cover — must never send unscrubbed
        return None


def _scrub_breadcrumb(crumb: Any, hint: Any = None) -> Any:
    try:
        data = crumb.get("data")
        if isinstance(data, dict) and isinstance(data.get("url"), str):
            data["url"] = _strip_query(data["url"])
            data.pop("http.query", None)
        return _redact_all(crumb)
    except Exception:          # pragma: no cover
        return None


def init_from_env(env: Mapping[str, str], *, release: str | None, environment: str) -> bool:
    """Start the Sentry client if SENTRY_DSN is set. True when it started.

    Called once, at import of `main`, before the FastAPI app is built: the
    Starlette integration patches the framework when the client starts. A
    malformed DSN or a missing package logs a warning and leaves the server
    running without it; error reporting must never be able to stop a boot.
    """
    dsn = env.get("SENTRY_DSN", "").strip()
    if not dsn:
        return False
    try:
        import sentry_sdk
        from sentry_sdk.integrations.google_genai import GoogleGenAIIntegration
        from sentry_sdk.integrations.logging import LoggingIntegration
        from sentry_sdk.integrations.redis import RedisIntegration

        sentry_sdk.init(
            dsn=dsn,
            release=release or None,
            environment=environment,
            # Errors only. `None`, not 0: 0 still continues incoming traces.
            traces_sample_rate=None,
            auto_session_tracking=False,
            send_client_reports=False,
            max_request_body_size="never",
            data_collection={
                "user_info": False,
                "cookies": {"mode": "off"},
                "http_headers": {"request": {"mode": "allowlist", "terms": HEADER_ALLOWLIST}},
                "http_bodies": [],
                "url_query_params": {"mode": "off"},
                "gen_ai": {"inputs": False, "outputs": False},
                "mcp": {"inputs": False, "outputs": False},
                "database_query_data": False,
                "queues": False,
                "stack_frame_variables": False,
            },
            integrations=[
                # An ERROR log is an event: the scan path catches the model's
                # failures and logs them at ERROR (main.py), so without this
                # the failures worth seeing would never reach Sentry. INFO and
                # up are breadcrumbs. `level=None`: no Sentry Logs.
                LoggingIntegration(level=None, event_level=logging.ERROR,
                                   breadcrumb_level=logging.INFO),
            ],
            disabled_integrations=[GoogleGenAIIntegration, RedisIntegration],
            before_send=_scrub_event,
            before_breadcrumb=_scrub_breadcrumb,
        )
    except Exception as exc:
        log.warning("Sentry not started: %s", type(exc).__name__)
        return False
    log.info("Sentry error reporting on", extra={"sentry_environment": environment})
    return True
