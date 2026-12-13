"""A barcode into words the text scan can price (1.10.0, feature vote 2026-11).

The app reads the barcode on the device (VisionKit) and sends only its digits
here. This turns them into a short description — "Book: The Hobbit by J.R.R.
Tolkien, Houghton Mifflin, 1966" — which the app puts in the Type it instead
field for the user to check before spending a scan on `/scan/text`. So a lookup
costs no scan, and a wrong match is seen and corrected before it is priced.

Two sources, neither of which is told anything about the user:

* **Open Library** for ISBNs (EAN-13 starting 978 or 979). Free, no key. Its
  API page asks clients to name themselves in the User-Agent and not to use it
  as high-traffic commercial infrastructure; a lookup per typed scan is far
  below that, and results are cached here.
* **UPCitemdb** for everything else, and for an ISBN Open Library does not
  hold. The trial endpoint needs no key and allows 100 requests a day for the
  whole server; set `UPCITEMDB_KEY` to use a paid plan's endpoint instead,
  with no app release.

What comes back is third-party text. It is length-capped and stripped of
control characters here, and it reaches the model only through `/scan/text`,
which sanitises and fences it like anything a user typed.
"""

from __future__ import annotations

import logging
import os
import re
import time
import unicodedata
from collections import OrderedDict
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

import httpx

log = logging.getLogger("snapworth.barcode")

OPEN_LIBRARY_URL = "https://openlibrary.org/api/books"
UPCITEMDB_TRIAL_URL = "https://api.upcitemdb.com/prod/trial/lookup"
UPCITEMDB_PAID_URL = "https://api.upcitemdb.com/prod/v1/lookup"

#: `prompts.MAX_DESCRIPTION`, which `/scan/text` refuses past rather than
#: truncating. A description is cut to this at a word boundary.
MAX_DESCRIPTION = 200

TIMEOUT_SECONDS = 4.0
FOUND_TTL = 30 * 24 * 3600
#: A miss is remembered for less long: a new release reaches the databases
#: within days, and the trial quota is too small to spend on repeats.
MISSING_TTL = 24 * 3600
CACHE_SIZE = 5000

_DIGITS = re.compile(r"^\d+$")
_SPACES = re.compile(r"\s+")


class BarcodeInvalid(ValueError):
    """Not a GTIN this endpoint looks up, or a failed check digit."""


class LookupUnavailable(RuntimeError):
    """Every source that could have answered failed (network, quota, 5xx)."""


@dataclass(frozen=True)
class Product:
    kind: str           # "book" or "product"
    title: str
    description: str
    source: str         # "open_library" or "upcitemdb"


def _check_digit_ok(digits: str) -> bool:
    """GS1 mod-10, the same for EAN-8, UPC-A (12) and EAN-13."""
    body, check = digits[:-1], int(digits[-1])
    total = sum(int(d) * (3 if i % 2 == 0 else 1) for i, d in enumerate(reversed(body)))
    return (10 - total % 10) % 10 == check


def expand_upc_e(code: str) -> str:
    """An 8-digit UPC-E as the 12-digit UPC-A it abbreviates.

    Only number systems 0 and 1 exist for UPC-E; anything else is not one.
    """
    if len(code) != 8 or code[0] not in "01":
        raise BarcodeInvalid("not a UPC-E code")
    ns, d, check = code[0], code[1:7], code[7]
    last = d[5]
    if last in "012":
        body = d[0:2] + last + "0000" + d[2:5]
    elif last == "3":
        body = d[0:3] + "00000" + d[3:5]
    elif last == "4":
        body = d[0:4] + "00000" + d[4]
    else:
        body = d[0:5] + "0000" + last
    return ns + body + check


def normalise(code: str, symbology: str | None = None) -> str:
    """The code as a 13-digit EAN (UPC-A gains its leading 0), or an EAN-8.

    `symbology` is VisionKit's name for what it read; it only matters for an
    8-digit code, which is either an EAN-8 or a UPC-E and cannot be told apart
    by its digits.
    """
    code = (code or "").strip()
    if not _DIGITS.match(code):
        raise BarcodeInvalid("a barcode is digits only")
    if len(code) == 8 and (symbology or "").lower() in ("upce", "upc-e", "org.gs1.upc-e"):
        code = expand_upc_e(code)
    if len(code) == 12:
        code = "0" + code
    if len(code) not in (8, 13) or not _check_digit_ok(code):
        raise BarcodeInvalid("not a valid EAN or UPC barcode")
    return code


def is_isbn(code: str) -> bool:
    """Bookland: an EAN-13 with the 978 or 979 prefix is an ISBN-13."""
    return len(code) == 13 and code[:3] in ("978", "979")


def clean_text(raw: object, limit: int = 300) -> str:
    """Third-party text, made safe to show and to type: NFC, no control or
    format characters, single spaces, capped."""
    if not isinstance(raw, str):
        return ""
    text = unicodedata.normalize("NFC", raw)
    text = "".join(ch if unicodedata.category(ch)[0] != "C" else " " for ch in text)
    return _SPACES.sub(" ", text).strip()[:limit].rstrip()


def fit(text: str, limit: int = MAX_DESCRIPTION) -> str:
    """`text` within `limit` characters, cut at the last whole word."""
    if len(text) <= limit:
        return text
    cut = text[:limit + 1].rsplit(" ", 1)[0].rstrip(" ,;:-")
    return cut or text[:limit]


def _year(raw: str) -> str:
    match = re.search(r"\b(1[5-9]\d\d|20\d\d)\b", raw)
    return match.group(1) if match else ""


def book_description(title: str, authors: list[str], publisher: str, year: str) -> str:
    parts = f"Book: {title}"
    if authors:
        parts += " by " + ", ".join(authors[:2])
    tail = ", ".join(p for p in (publisher, year) if p)
    if tail:
        parts += f", {tail}"
    return fit(parts)


def product_description(title: str, brand: str, category: str) -> str:
    text = title
    if brand and brand.lower() not in title.lower():
        text = f"{brand} {text}"
    # UPCitemdb's category is a breadcrumb ("Media > DVDs & Videos"); the last
    # step tells the model a DVD from its soundtrack CD.
    leaf = category.split(">")[-1].strip() if category else ""
    if leaf and leaf.lower() not in text.lower():
        text = f"{text} ({leaf})"
    return fit(text)


def parse_open_library(doc: object, isbn: str) -> Product | None:
    if not isinstance(doc, dict):
        return None
    entry = doc.get(f"ISBN:{isbn}")
    if not isinstance(entry, dict):
        return None
    title = clean_text(entry.get("title"), 150)
    if not title:
        return None
    subtitle = clean_text(entry.get("subtitle"), 100)
    full = f"{title}: {subtitle}" if subtitle else title
    authors = [clean_text(a.get("name"), 60) for a in entry.get("authors") or []
               if isinstance(a, dict)]
    publishers = [clean_text(p.get("name"), 60) for p in entry.get("publishers") or []
                  if isinstance(p, dict)]
    year = _year(clean_text(entry.get("publish_date"), 40))
    return Product(kind="book", title=full,
                   description=book_description(full, [a for a in authors if a],
                                                publishers[0] if publishers else "", year),
                   source="open_library")


def parse_upcitemdb(doc: object, code: str) -> Product | None:
    if not isinstance(doc, dict):
        return None
    items = doc.get("items")
    if not isinstance(items, list) or not items or not isinstance(items[0], dict):
        return None
    item = items[0]
    title = clean_text(item.get("title"), 150)
    if not title:
        return None
    brand = clean_text(item.get("brand"), 60)
    category = clean_text(item.get("category"), 120)
    kind = "book" if is_isbn(code) else "product"
    if kind == "book":
        description = book_description(title, [], clean_text(item.get("publisher"), 60), "")
    else:
        description = product_description(title, brand, category)
    return Product(kind=kind, title=title, description=description, source="upcitemdb")


def _user_agent() -> str:
    # Open Library asks for an app name and a contact. The contact is the
    # operator's to choose (`BARCODE_CONTACT`), never a user's.
    contact = os.getenv("BARCODE_CONTACT", "").strip()
    return f"SnapWorth/1.0 ({contact})" if contact else "SnapWorth/1.0"


async def _get_json(url: str, *, params: dict, headers: dict | None = None) -> tuple[int, object]:
    async with httpx.AsyncClient(timeout=TIMEOUT_SECONDS,
                                 headers={"User-Agent": _user_agent(),
                                          "Accept": "application/json"}) as client:
        r = await client.get(url, params=params, headers=headers or {})
        # UPCitemdb answers a code it rejects with 400 INVALID_UPC: a "no",
        # not an outage. 429 (its daily trial quota) still raises.
        if r.status_code in (400, 404):
            return r.status_code, None
        r.raise_for_status()
        return r.status_code, r.json()


Fetch = Callable[..., Awaitable[tuple[int, object]]]


async def _open_library(isbn: str, fetch: Fetch) -> Product | None:
    _, doc = await fetch(OPEN_LIBRARY_URL,
                         params={"bibkeys": f"ISBN:{isbn}", "format": "json", "jscmd": "data"})
    return parse_open_library(doc, isbn)


async def _upcitemdb(code: str, fetch: Fetch) -> Product | None:
    key = os.getenv("UPCITEMDB_KEY", "").strip()
    if key:
        status, doc = await fetch(UPCITEMDB_PAID_URL, params={"upc": code},
                                  headers={"user_key": key, "key_type": "3scale"})
    else:
        status, doc = await fetch(UPCITEMDB_TRIAL_URL, params={"upc": code})
    if status in (400, 404):
        return None
    return parse_upcitemdb(doc, code)


class _Cache:
    """Bounded, in process. A miss is cached as None."""

    def __init__(self, size: int = CACHE_SIZE) -> None:
        self._items: OrderedDict[str, tuple[float, Product | None]] = OrderedDict()
        self._size = size

    def get(self, code: str, now: float) -> tuple[bool, Product | None]:
        hit = self._items.get(code)
        if hit is None:
            return False, None
        expires, product = hit
        if now >= expires:
            del self._items[code]
            return False, None
        self._items.move_to_end(code)
        return True, product

    def put(self, code: str, product: Product | None, now: float) -> None:
        self._items[code] = (now + (FOUND_TTL if product else MISSING_TTL), product)
        self._items.move_to_end(code)
        while len(self._items) > self._size:
            self._items.popitem(last=False)

    def clear(self) -> None:
        self._items.clear()


_cache = _Cache()


def reset() -> None:
    _cache.clear()


async def lookup(code: str, *, fetch: Fetch = _get_json,
                 now: Callable[[], float] = time.time) -> Product | None:
    """The product a normalised code names, None when no source knows it.

    Raises `LookupUnavailable` only when no source answered at all, so a
    network failure is not cached or reported as "not found".
    """
    t = now()
    cached, product = _cache.get(code, t)
    if cached:
        return product

    answered = failed = False
    sources = [_open_library, _upcitemdb] if is_isbn(code) else [_upcitemdb]
    for source in sources:
        try:
            product = await source(code, fetch)
            answered = True
        except (httpx.HTTPError, ValueError) as exc:
            # ValueError covers a body that is not JSON. The status only:
            # a response body could carry anything.
            status = getattr(getattr(exc, "response", None), "status_code", None)
            log.warning("barcode source %s failed: %s %s", source.__name__,
                        type(exc).__name__, status or "")
            failed = True
            continue
        if product:
            _cache.put(code, product, t)
            return product
    if not answered:
        raise LookupUnavailable("no barcode source answered")
    # A miss is remembered only when every source said so; one that failed
    # might have known it.
    if not failed:
        _cache.put(code, None, t)
    return None
