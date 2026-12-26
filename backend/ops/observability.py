"""Request correlation and structured logging.

Every log line carries the request id, so a user-reported failure can be traced
through the whole request without guessing from timestamps. The id is accepted
from an inbound ``X-Request-ID`` header when present (so an edge proxy's id is
preserved) and echoed on the response.

Logs are emitted as JSON when ``LOG_FORMAT=json``, which is what a log
aggregator wants, and as human-readable lines otherwise for local development.
"""

from __future__ import annotations

import contextvars
import json
import logging
import threading
import time
import uuid
from enum import Enum

from starlette.datastructures import Headers, MutableHeaders
from starlette.types import ASGIApp, Message, Receive, Scope, Send

# Bound per request; read by the log filter below.
request_id_var: contextvars.ContextVar[str] = contextvars.ContextVar("request_id", default="-")

REQUEST_ID_HEADER = "X-Request-ID"


def current_request_id() -> str:
    return request_id_var.get()


class RequestIDFilter(logging.Filter):
    """Injects the current request id into every record."""

    def filter(self, record: logging.LogRecord) -> bool:
        record.request_id = request_id_var.get()
        return True


class JSONFormatter(logging.Formatter):
    """One JSON object per line."""

    # Attributes LogRecord always defines; anything else is caller-supplied
    # structured context and gets merged into the output.
    _RESERVED = {
        "name", "msg", "args", "levelname", "levelno", "pathname", "filename",
        "module", "exc_info", "exc_text", "stack_info", "lineno", "funcName",
        "created", "msecs", "relativeCreated", "thread", "threadName",
        "processName", "process", "taskName", "request_id", "message",
    }

    def format(self, record: logging.LogRecord) -> str:
        payload = {
            "ts": time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(record.created)),
            "level": record.levelname,
            "logger": record.name,
            "request_id": getattr(record, "request_id", "-"),
            "message": record.getMessage(),
        }
        for key, value in record.__dict__.items():
            if key not in self._RESERVED and not key.startswith("_"):
                payload[key] = value
        if record.exc_info or record.exc_text:
            # `exc_text` is set by RedactionFilter and is already redacted.
            # The fallback covers a record that reached this formatter without
            # passing the filter, which must not be the unredacted path.
            payload["exception"] = record.exc_text or (
                redact(self.formatException(record.exc_info)) if record.exc_info else "")
        return json.dumps(payload, default=str)


def configure_logging(level: str = "INFO", json_output: bool = False) -> None:
    handler = logging.StreamHandler()
    handler.addFilter(RequestIDFilter())
    if json_output:
        handler.setFormatter(JSONFormatter())
    else:
        handler.setFormatter(logging.Formatter(
            "%(asctime)s %(levelname)s %(name)s [%(request_id)s] — %(message)s",
            datefmt="%Y-%m-%dT%H:%M:%S",
        ))

    root = logging.getLogger()
    root.handlers.clear()
    root.addHandler(handler)
    root.setLevel(level.upper())


class RequestContextMiddleware:
    """Assigns a request id, times the request, and logs its completion.

    Pure ASGI, not `BaseHTTPMiddleware`, and every layer in `main`'s stack has
    to be the same. `BaseHTTPMiddleware` relays `receive` through a task group,
    and `Request.is_disconnected` asks with an already-cancelled scope — so a
    single such layer anywhere cancels the ask before it reaches the server,
    and the answer is always "still connected". That is the check /scan uses
    to hand back the allowance for a result the phone gave up waiting for; it
    never fired, and abandoned scans were charged.
    """

    def __init__(self, app: ASGIApp, logger_name: str = "snapworth.access") -> None:
        self.app = app
        self._log = logging.getLogger(logger_name)

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        headers = Headers(scope=scope)
        method, path = scope["method"], scope["path"]
        incoming = headers.get(REQUEST_ID_HEADER, "").strip()
        # Only trust an inbound id that looks like one — it lands in logs, so an
        # unbounded or newline-bearing value would be a log-injection vector.
        rid = incoming if (incoming and len(incoming) <= 64 and incoming.isprintable()
                           and "\n" not in incoming) else uuid.uuid4().hex[:16]
        token = request_id_var.set(rid)

        # W3C trace context, which nothing populated.
        #
        # `parse_traceparent`, `trace_id_var`, `span_id_var` and
        # `TRACEPARENT_HEADER` all existed and were tested, and no production
        # code ever called or set them — a grep for every symbol in that block
        # found hits only inside this module and one test file. So
        # `TraceIDFilter` wrote `trace_id=-` `span_id=-` on every line ever
        # logged, and the field was dead weight in the JSON output rather than
        # the thing that lets a request be followed across services.
        #
        # Populated here because this is the only middleware that runs, and it
        # already owns the request-scoped context vars. `parse_traceparent`
        # rejects a malformed or all-zero header and its regex bounds the
        # value, so nothing caller-supplied reaches a log line unchecked — the
        # same property the request-id guard above provides.
        trace_tokens = []
        parsed = parse_traceparent(headers.get(TRACEPARENT_HEADER, ""))
        if parsed:
            trace_tokens = [trace_id_var.set(parsed[0]), span_id_var.set(parsed[1])]

        status: int | None = None

        async def send_with_id(message: Message) -> None:
            nonlocal status
            if message["type"] == "http.response.start":
                status = message["status"]
                message.setdefault("headers", [])
                MutableHeaders(scope=message)[REQUEST_ID_HEADER] = rid
            await send(message)

        start = time.monotonic()
        try:
            try:
                await self.app(scope, receive, send_with_id)
            except Exception:
                self._log.exception(
                    "request failed",
                    extra={"method": method, "path": path,
                           "duration_ms": round((time.monotonic() - start) * 1000, 1)},
                )
                raise

            duration_ms = round((time.monotonic() - start) * 1000, 1)
            # Health checks are high-frequency and uninteresting; keep them at DEBUG.
            level = logging.DEBUG if path == "/health" else logging.INFO
            self._log.log(
                level, "request",
                extra={"method": method, "path": path,
                       "status": status, "duration_ms": duration_ms,
                       # None for anything that is not the app, or does not
                       # say which build it is. See `client_build`.
                       "build": client_build(headers)[0]},
            )
        finally:
            # One `finally` for all three, rather than the three reset sites the
            # two-variable version would have needed. The context vars have to
            # be reset on every path or a later request on the same task
            # inherits this one's ids.
            request_id_var.reset(token)
            if trace_tokens:
                span_id_var.reset(trace_tokens[1])
                trace_id_var.reset(trace_tokens[0])


# ═══════════════════════════════════════════════════════════════════════════
# PII redaction, trace context, sampling, error classification
# ═══════════════════════════════════════════════════════════════════════════
# Added for production launch. The request-id correlation above is unchanged;
# these layer on top of it.

import re

# Patterns that must never reach a log aggregator.
#
# This is defence in depth, not the primary control. The primary control is that
# call sites don't log secrets — `auditlog.pseudonymise` already hashes subjects,
# and no code path logs a token deliberately. But logs are the one place where a
# well-meaning `extra={"error": str(exc)}` can carry a bearer token out of the
# system, because exception strings from HTTP clients routinely include headers.
#
# Ordered most-specific first: a JWT must match before the generic long-token
# pattern, or the replacement would be less informative.
_REDACTIONS: tuple[tuple[re.Pattern, str], ...] = (
    # Bearer tokens and our own two-part HMAC tokens.
    (re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._\-]{8,}"), "Bearer <redacted>"),
    (re.compile(r"\beyJ[A-Za-z0-9._\-]{20,}"), "<jwt-redacted>"),
    # Gemini / Google API keys.
    (re.compile(r"\bAIza[A-Za-z0-9_\-]{20,}"), "<api-key-redacted>"),
    # Telegram bot tokens: numeric bot id, colon, secret. They ride inside the
    # request URL (that is the Bot API's design), so any transport error string
    # from notify.py would otherwise carry the credential into the logs.
    # Not \b-anchored on the left: in the URL the numeric id follows "bot"
    # directly ("/bot123456:..."), which is a word boundary that never matches.
    (re.compile(r"(?<![0-9])\d{6,12}:[A-Za-z0-9_-]{30,}\b"), "<telegram-token-redacted>"),
    # Apple .p8 private key bodies.
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----"),
     "<private-key-redacted>"),
    # Redis / Postgres URLs carrying a password.
    (re.compile(r"(?i)\b(redis|rediss|postgres|postgresql)://[^:\s]+:[^@\s]+@"),
     r"\1://<redacted>@"),
    # Email addresses — support correspondence occasionally reaches a log line.
    (re.compile(r"\b[\w.+-]+@[\w-]+\.[\w.-]+\b"), "<email-redacted>"),
    # Raw App Attest key ids: 64 hex chars. Subjects should be pseudonymised by
    # `auditlog.pseudonymise`; this catches the paths that forgot.
    (re.compile(r"\b[a-f0-9]{64}\b"), "<subject-redacted>"),
)

#: Below this length, only the patterns that need an "@" (the email and the
#: database URL) can match: the shortest of the rest is a bearer token, 15
#: characters. Most strings a request logs are shorter (methods, statuses,
#: route names, ids), so `redact` returns those without running eight regexes
#: over each. `test_short_string_shortcut_covers_every_pattern` fails if a
#: pattern added above could match something shorter without an "@".
_SHORTEST_MATCH_WITHOUT_AT = 15


#: Ceiling for a caller-supplied value interpolated into a log record. Matches
#: the inbound `X-Request-ID` bound in `RequestContextMiddleware`, which exists
#: for the same reason.
MAX_LOGGED_VALUE = 64


def log_safe(value: object, limit: int = MAX_LOGGED_VALUE) -> str:
    """Make an untrusted value safe to interpolate into one log line.

    `RequestContextMiddleware` already refuses an inbound `X-Request-ID` that is
    unbounded, unprintable or newline-bearing, "because it lands in logs, so an
    unbounded or newline-bearing value would be a log-injection vector". This
    is the same control, reusable at any log site that interpolates something a
    caller chose.

    It is needed because `redact` is not it: `redact` masks credentials on the
    way out and says nothing about newlines or length, and the default
    formatter is a bare `%(message)s` (see `configure_logging`), so a newline
    in an interpolated value *is* a second log record as far as any log reader
    is concerned — one an attacker writes the whole content of.

    Every character outside the printable set is replaced rather than dropped,
    so the record still shows that something was there.
    """
    try:
        text = value if isinstance(value, str) else str(value)
    except Exception:          # pragma: no cover — must never break logging
        return "<unprintable>"
    if not text:
        return ""
    cleaned = "".join(ch if ch.isprintable() else "?" for ch in text)
    if len(cleaned) > limit:
        cleaned = cleaned[:limit] + "…truncated"
    return cleaned


def redact(text: str) -> str:
    """Strip credential-shaped substrings. Never raises."""
    if not text:
        return text
    if len(text) < _SHORTEST_MATCH_WITHOUT_AT and "@" not in text:
        return text
    try:
        for pattern, replacement in _REDACTIONS:
            text = pattern.sub(replacement, text)
    except Exception:          # pragma: no cover — redaction must never break logging
        return "<redaction-failed>"
    return text


class RedactionFilter(logging.Filter):
    """Applies `redact` to the message and to every string field in `extra`.

    Runs as a filter rather than inside the formatter so it applies to both the
    JSON and human-readable outputs, and so a future handler cannot bypass it.
    """

    _SKIP = {"request_id", "trace_id", "span_id"}
    # Never rewritten: `exc_info` is a (type, value, traceback) tuple that
    # `formatException` needs intact, and `args` is handled above.
    _OPAQUE = {"exc_info", "args"}

    @classmethod
    def _scrub(cls, value: object, depth: int = 0) -> object:
        """Redact string leaves, leave every other type as it was.

        Non-string extras are not stringified. `observability` itself passes
        `status`, `duration_ms` and `rate` as numbers, and anything reading the
        JSON lines as numbers would break if they came back quoted.
        """
        if isinstance(value, str):
            return redact(value)
        if isinstance(value, BaseException):
            return redact(str(value))
        if depth >= 4:                       # bounded: log extras are shallow
            return value
        if isinstance(value, dict):
            return {k: cls._scrub(v, depth + 1) for k, v in value.items()}
        if isinstance(value, list):
            return [cls._scrub(v, depth + 1) for v in value]
        if isinstance(value, tuple):
            return tuple(cls._scrub(v, depth + 1) for v in value)
        return value

    def filter(self, record: logging.LogRecord) -> bool:
        try:
            if record.args:
                # Redact the line as it will be printed, not its parts.
                #
                # Redacting only the arguments that were `str` left every other
                # type to be str()'d by `getMessage` after this filter had run.
                # httpx logs `request.url` as an `httpx.URL`, and the Bot API
                # puts the token in the URL, so every getUpdates poll wrote the
                # Telegram bot token to production's logs verbatim (found
                # 2026-09-27). Folding the arguments in first covers any type.
                # Emptying `args` afterwards is what stops a `%` the arguments
                # brought in from being read as a format specifier a second time.
                try:
                    formatted: str | None = record.getMessage()
                except Exception:
                    # A record whose arguments do not fit its format string.
                    # Logging reports that itself at emit time; leave it to, and
                    # redact the parts that can be redacted without formatting.
                    formatted = None
                if formatted is not None:
                    record.msg = redact(formatted)
                    record.args = ()
                elif isinstance(record.args, dict):
                    record.args = {
                        k: redact(v) if isinstance(v, str) else v
                        for k, v in record.args.items()
                    }
                elif isinstance(record.args, tuple):
                    record.args = tuple(
                        redact(a) if isinstance(a, str) else a for a in record.args)
            elif isinstance(record.msg, str):
                record.msg = redact(record.msg)
            else:
                # `log.error(exc)` parks the exception object here and
                # `getMessage()` str()s it on the way out, unredacted.
                record.msg = redact(str(record.msg))
            for key, value in list(record.__dict__.items()):
                if key in self._SKIP or key in self._OPAQUE or key.startswith("_"):
                    continue
                record.__dict__[key] = self._scrub(value)
            # Tracebacks are the single biggest carrier and were never covered:
            # a Telegram token in an api.telegram.org URL, a password in a Redis
            # connection error, a key echoed back by an HTTP client. Formatting
            # it here — before any handler — means both the JSON and plain
            # formatters get the redacted text, since both prefer `exc_text`.
            if record.exc_info and not record.exc_text:
                record.exc_text = redact(
                    logging.Formatter().formatException(record.exc_info))
        except Exception:      # pragma: no cover
            pass
        return True


# ── Which build is calling ───────────────────────────────────────────────────
#
# The app sent no version header of its own, and nothing read one, so the
# server could not say which build a request came from: not to find a bad
# release, not to tell an old one to update, not to check a claim like "those
# installs have aged out". The build was on every request all along. URLSession
# sends `<CFBundleName>/<CFBundleVersion> CFNetwork/… Darwin/…` by default, the
# app sets no User-Agent of its own, and CFBundleVersion is the build number
# (Info.plist: `$(CURRENT_PROJECT_VERSION)`). It does not order releases all
# the way down: 1.0.0 reached build 7 in the project before 1.1.0 restarted
# the count at 1, and 1.2.1 was build 6. It has only gone up from build 8
# (1.3.1), so a minimum of 8 or more is safe; one below 8 can still serve a
# 1.0.0 install while refusing a newer release.
#
# Builds from the one that handles a 426 also send `X-SnapWorth-Build`
# (`BUILD_HEADER`, below), and `client_build` prefers it. Every build already
# installed only ever has the User-Agent, so this parser stays.

_CLIENT_BUILD = re.compile(r"SnapWorth/(\d{1,6})(?:\s|$)")


def parse_client_build(user_agent: str) -> int | None:
    """The app build number from a User-Agent, or None if it does not say.

    None for anything else — a browser, a script, a malformed or unfamiliar
    header — and callers must treat None as "unknown", never as "old": the
    gate built on this refuses only a build it could actually read.
    """
    match = _CLIENT_BUILD.match(user_agent or "")
    return int(match.group(1)) if match else None


#: What the app sends on every request from the release that handles a 426,
#: so the build no longer has to be read out of URLSession's default
#: User-Agent — which the app does not control, and which a future change to
#: the bundle name or to CFNetwork's format would silently stop matching.
BUILD_HEADER = "X-SnapWorth-Build"
# ASCII digits: Python's `\d` also matches, say, full-width ones.
_BUILD_NUMBER = re.compile(r"[0-9]{1,6}")


def parse_build_header(value: str) -> int | None:
    """`X-SnapWorth-Build` as a number, or None. Digits only, as
    `parse_client_build` reads them: anything else is unknown, never old."""
    match = _BUILD_NUMBER.fullmatch((value or "").strip())
    return int(match.group(0)) if match else None


def client_build(headers: Headers) -> tuple[int | None, bool]:
    """The calling build, and whether the app said so itself.

    The explicit header first: it is sent on purpose, and it is what tells
    the minimum-build gate that this build can show a 426. Then the
    User-Agent, which every build sends. `(None, False)` when neither reads.
    """
    explicit = parse_build_header(headers.get(BUILD_HEADER, ""))
    if explicit is not None:
        return explicit, True
    return parse_client_build(headers.get("user-agent", "")), False


# ── Trace context (W3C traceparent) ──────────────────────────────────────────
#
# OpenTelemetry readiness without the SDK. The `traceparent` header is a stable
# W3C standard, so propagating it now means an edge proxy or a future OTel
# collector can stitch our logs into a distributed trace with no code change.
#
# Deliberately NOT adding the opentelemetry packages: they pull a large
# dependency tree onto the request path, and until there is a collector to send
# spans to they would add cost for no signal. Parsing and propagating the header
# is the 20 lines that preserve the option.

trace_id_var: contextvars.ContextVar[str] = contextvars.ContextVar("trace_id", default="")
span_id_var: contextvars.ContextVar[str] = contextvars.ContextVar("span_id", default="")

TRACEPARENT_HEADER = "traceparent"
_TRACEPARENT = re.compile(r"^00-([0-9a-f]{32})-([0-9a-f]{16})-[0-9a-f]{2}$")


def parse_traceparent(value: str) -> tuple[str, str] | None:
    """Return `(trace_id, parent_span_id)` from a W3C traceparent header."""
    if not value:
        return None
    match = _TRACEPARENT.match(value.strip().lower())
    if not match:
        return None
    trace_id, span_id = match.group(1), match.group(2)
    # All-zero ids are explicitly invalid per the spec.
    if trace_id == "0" * 32 or span_id == "0" * 16:
        return None
    return trace_id, span_id


def current_trace_id() -> str:
    return trace_id_var.get()


class TraceIDFilter(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        record.trace_id = trace_id_var.get() or "-"
        record.span_id = span_id_var.get() or "-"
        return True


# ── Sampling ─────────────────────────────────────────────────────────────────

class SamplingFilter(logging.Filter):
    """Drops a fraction of records on a named logger.

    Exists for one specific problem: at a million users, access logs for
    high-frequency, low-information endpoints dominate log spend while telling
    you nothing an aggregate metric doesn't.

    Only ever samples records **below WARNING**. An error that is dropped is an
    incident you cannot investigate, and no cost saving justifies that.
    """

    def __init__(self, rate: float = 1.0, logger_name: str = "") -> None:
        super().__init__(logger_name)
        self.rate = max(0.0, min(1.0, rate))
        self._counter = 0
        self._lock = threading.Lock()

    def filter(self, record: logging.LogRecord) -> bool:
        if record.levelno >= logging.WARNING or self.rate >= 1.0:
            return True
        if self.rate <= 0.0:
            return False
        # Deterministic 1-in-N rather than random, so sampled volume is exactly
        # predictable and a low-rate sample cannot produce a burst by chance.
        step = max(1, round(1 / self.rate))
        with self._lock:
            self._counter += 1
            return self._counter % step == 0


# ── Error classification ─────────────────────────────────────────────────────

class ErrorClass(str, Enum):
    """Who is responsible, and does it page anyone.

    The distinction that matters operationally: `CLIENT` errors are the system
    working correctly and must never fire an alert, while `DEPENDENCY` and
    `INTERNAL` are ours. Conflating them is why 4xx spikes wake people up for a
    misbehaving scraper.
    """

    CLIENT = "client"              # 4xx — user or client error, not actionable
    DEPENDENCY = "dependency"      # upstream failed — actionable, often transient
    INTERNAL = "internal"          # our bug — always actionable
    CAPACITY = "capacity"          # rate limited / quota — expected under load
    SECURITY = "security"          # auth failures, rejected uploads

    @property
    def pages(self) -> bool:
        return self in {ErrorClass.DEPENDENCY, ErrorClass.INTERNAL}


def classify_status(status: int) -> ErrorClass:
    if status == 429:
        return ErrorClass.CAPACITY
    if status == 402:
        return ErrorClass.CAPACITY
    if status in {401, 403}:
        return ErrorClass.SECURITY
    if status in {502, 503, 504}:
        return ErrorClass.DEPENDENCY
    if status >= 500:
        return ErrorClass.INTERNAL
    if status >= 400:
        return ErrorClass.CLIENT
    return ErrorClass.CLIENT


def configure_production_logging(
    level: str = "INFO",
    json_output: bool = True,
    access_sample_rate: float = 1.0,
) -> None:
    """Configure logging with redaction, trace context and optional sampling.

    Additive to `configure_logging`: same handler shape, extra filters. Kept as
    a separate entry point so existing callers and tests are unaffected.
    """
    configure_logging(level=level, json_output=json_output)
    root = logging.getLogger()
    for handler in root.handlers:
        handler.addFilter(RedactionFilter())
        handler.addFilter(TraceIDFilter())

    # uvicorn keeps its own handlers, and they carry none of these filters.
    #
    # `Config.__init__` applies uvicorn's `LOGGING_CONFIG` before the app is
    # imported, and that config gives `uvicorn` and `uvicorn.access` a handler
    # each with `propagate: False`. `uvicorn.error` has no handler of its own,
    # so its records reach `uvicorn`'s and stop there. Nothing uvicorn emits
    # ever reached a handler holding `RedactionFilter` — so every
    # unhandled-exception traceback and every access line's query string went
    # to the logs unredacted, which is the one place redaction has to work.
    #
    # Stripping the handlers and letting them propagate is what puts them on
    # root's handler: attaching the filters to uvicorn's own handlers would
    # work for redaction but would leave two formatters and two shapes of log
    # line in production.
    for name in ("uvicorn", "uvicorn.error", "uvicorn.access"):
        logger = logging.getLogger(name)
        for handler in list(logger.handlers):
            logger.removeHandler(handler)
        logger.propagate = True

    # httpx writes one INFO line per request, URL included. The Telegram poller
    # makes a request every ~25 s, so on 2026-09-27 those lines were 169 of the
    # 199 the latest deploy had written — and the Bot API's URLs carry the token.
    # `RedactionFilter` masks it now, but a line whose only content is a
    # credential and a 200 is better not written at all. WARNING keeps httpx's
    # own warnings and errors; our code logs the failures that matter itself.
    logging.getLogger("httpx").setLevel(logging.WARNING)
    # The same line for each model call: google-genai's client from 3.12.
    logging.getLogger("httpx2").setLevel(logging.WARNING)
    # google-genai writes "AFC is enabled with max remote calls: 10." at INFO
    # on every generate call: one line per scan and listing that says nothing.
    logging.getLogger("google_genai.models").setLevel(logging.WARNING)

    if access_sample_rate < 1.0:
        logging.getLogger("snapworth.access").addFilter(
            SamplingFilter(access_sample_rate))
        log_ = logging.getLogger("snapworth.observability")
        log_.info("access log sampling enabled", extra={"rate": access_sample_rate})
