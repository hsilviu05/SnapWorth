"""Server-side entitlement verification via StoreKit 2 signed transactions.

Closes SEC-02. Previously the backend had no concept of a paying user: the app
decided locally whether someone was subscribed, so the paywall was advisory.

StoreKit 2 hands the client a **JWS-signed transaction** that Apple produced.
The signature chains to Apple's Root CA, so the server can verify it *without*
calling Apple and without storing a mirror of every purchase — verification is
stateless, and the result is cached only as an optimisation.

That statelessness is why this needs no Postgres: the signed transaction is
itself the record, and the cache is disposable.

The server therefore keeps that transaction — the *proof* — alongside the
derived entitlement, and re-verifies it whenever the short entitlement entry
has lapsed. Without it the cache is not disposable at all: only the client can
repopulate it, at cold launch, so every expiry silently moved a paying
subscriber onto the free quota until they next relaunched the app. Losing the
proof store costs a re-POST, never someone's subscription.
"""

from __future__ import annotations

import asyncio
import base64
import contextlib
import json
import logging
import os
import secrets
import time
from dataclasses import dataclass, replace
from datetime import datetime, timezone
from enum import Enum

import jwt
from cryptography import x509
from cryptography.exceptions import InvalidSignature, UnsupportedAlgorithm
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec

from ops import notify
from core.cache import CacheUnavailable

log = logging.getLogger("snapworth.entitlements")

# Apple Root CA - G3. Public; the trust anchor for StoreKit signed transactions.
# https://www.apple.com/certificateauthority/
APPLE_ROOT_CA_G3_PEM = b"""-----BEGIN CERTIFICATE-----
MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwS
QXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9u
IEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcN
MTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBS
b290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9y
aXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49
AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtf
TjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517
IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySr
MA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gA
MGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4
at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM
6BgD56KyKA==
-----END CERTIFICATE-----"""

# How long after the signed transaction's expiry we still honour it: clock
# skew, and the gap between Apple renewing a subscription and the client
# sending us the renewed transaction. Being briefly generous is far cheaper
# than wrongly locking out a paying customer.
#
# It does not cover Apple's Billing Grace Period, which this comment used to
# claim. That runs for days, not an hour, and during it the transaction's
# expiry stays in the past while StoreKit's `currentEntitlements` still lists
# the subscription — so the app shows Pro and this server records `free`. The
# client no longer turns that into the paywall: a subscriber's 402 re-sends the
# transaction, and a "free" answer is shown as "We couldn't confirm your
# subscription" and counted as `entitlement_sync_failed{server_says_free}`.
# Billing Grace Period is honoured separately, from the grace expiry Apple
# sends in a DID_FAIL_TO_RENEW (or `/sub`'s live lookup): see `record_grace`.
EXPIRY_GRACE_SECONDS = 3600

# The longest Billing Grace Period Apple offers is 28 days. A grace record
# claiming more than this past the term it extends is not believed.
BILLING_GRACE_MAX_SECONDS = 60 * 60 * 24 * 28

# The per-subscription lock around a tombstone's read-merge-write (#398). The
# section it guards is one read and one write, so the TTL only bounds how long
# a crashed holder can block; a waiter that cannot get it in time raises, and
# the webhook answers 503 so Apple retries.
TOMBSTONE_LOCK_TTL = 10
TOMBSTONE_LOCK_WAIT_SECONDS = 5.0
TOMBSTONE_LOCK_POLL_SECONDS = 0.05

ENTITLEMENT_CACHE_TTL = 900          # 15 min — free, and the refund window

# A Pro entitlement has to outlive an ordinary gap between app launches.
# Only the client can refresh this cache: it POSTs /auth/entitlement from
# StoreKitPurchaseService.refreshSubscriptionStatus(), on purchase, restore
# and Transaction.updates, and at cold launch and on returning to the
# foreground — those two at most once every twelve hours for an unchanged
# transaction (`EntitlementSyncMemory`), which is why this must stay longer
# than that. At 15 minutes a paying subscriber read as `free` and was handed
# the free quota: one scan a day. Still capped by the subscription's own
# expiry below, and `Entitlement.is_active` re-checks expiry on every read.
PRO_ENTITLEMENT_CACHE_TTL = 86_400   # 24 h

# How long Apple's signed transaction itself is kept, so the server can rebuild
# an entitlement without waiting for the client to re-POST one.
#
# The TTL above only narrows the window in which a subscriber reads as `free`;
# it cannot close it, because nothing on the server could re-derive the
# entitlement once the entry lapsed. Holding the proof is what closes it. Long,
# because it is the subscription and not this constant that decides when the
# proof stops being worth anything — see `_store_proof`.
ENTITLEMENT_PROOF_TTL = 60 * 60 * 24 * 400

# Which StoreKit environments this deployment trusts *fully*: Pro for as long
# as the subscription runs, a stored proof to re-derive it from, six devices,
# and a place in the operator's revenue view.
#
# Sandbox transactions are signed by the *same* Apple chain as production ones,
# so every signature/bundle/product check below passes for a Sandbox JWS. Listed
# here, a free Sandbox tester account would grant production Pro indefinitely.
#
# Comma-separated; defaults to Production only, and production keeps it that
# way. That no longer shuts Sandbox out: `SANDBOX_ENTITLEMENTS` below is the
# separate, bounded treatment it gets instead. Listing Sandbox *here* is for a
# staging deployment that wants TestFlight treated exactly like a customer —
# never production, where it would hand every tester the unbounded version.
def _parse_environments(raw: str) -> frozenset[str]:
    values = {v.strip() for v in raw.split(",") if v.strip()}
    return frozenset(values or {"Production"})


ALLOWED_ENVIRONMENTS = _parse_environments(
    os.environ.get("ALLOWED_STOREKIT_ENVIRONMENTS", "Production"))

SANDBOX_ENVIRONMENT = "Sandbox"

# How a Sandbox transaction is treated when ALLOWED_ENVIRONMENTS does not trust
# it fully. `bounded` (the default) or `off`.
#
# App Review buys in Sandbox, and so does every TestFlight build — against the
# one backend the app has (Config.swift). With Production the only environment
# accepted, a reviewer who bought Pro got a 400 here, then the paywall again,
# a 402 on /listing and an empty "Why this price": Guideline 2.1 / 3.1.1,
# "purchased content not delivered" (AUDIT-2026-09-26). It had not bitten only
# because no reviewer had bought.
#
# `bounded` honours Sandbox on terms that make a tester's transaction worth
# very little to anyone but the tester:
#
#   * only for a caller holding an App Attest-backed token — never the legacy
#     unauthenticated path, whose subject is a header the caller chose;
#   * for at most SANDBOX_ENTITLEMENT_TTL, and never past the transaction's own
#     expiry plus the grace every entitlement gets;
#   * with no stored proof, so nothing re-derives it once that entry lapses —
#     the device has to present a live transaction again;
#   * on one device per originalTransactionId at a time. The most recent device
#     to present it takes it over, and the one it displaces reads as free from
#     its next request. Replacing rather than refusing, because a reviewer
#     moving from an iPhone to an iPad on one Sandbox account is exactly the
#     case this exists for, and refusing would recreate the rejection;
#   * outside every revenue figure: no subscriber-index row, no new-sub count,
#     no "New Pro" or trial alert, no referral reward (`is_bounded`). Usage
#     figures do count testers — scans, active users, `/users`'s Pro devices —
#     because a tester's scan costs what anyone's does.
#
# What none of this bounds is who can be a tester. Nothing here tells App
# Review apart from any other Sandbox buyer: every TestFlight build passes App
# Attest, and its Sandbox purchases are free and can be bought again whenever
# one ends. So under `bounded` anyone who can install a TestFlight build is Pro
# in production, with unlimited scans at real AI cost, for as long as they keep
# a Sandbox subscription going. The one-device rule stops a transaction being
# shared, not a tester using their own. This is the part of the old bypass
# that `bounded` reopens on purpose, and the size of the TestFlight audience is
# the only thing limiting it: internal testers and small invite-only external
# groups, never a public TestFlight link while this is `bounded` (RUNBOOK §17).
#
# `off` is the old behaviour: a Sandbox transaction is refused with a 400, and
# any Sandbox entitlement already cached reads as free from its next request.
# Anything else is read as `off`, loudly — a typo must not be what widens
# access.
SANDBOX_BOUNDED = "bounded"
SANDBOX_OFF = "off"


def _parse_sandbox_mode(raw: str | None) -> str:
    value = (raw or "").strip().lower()
    if value in ("", SANDBOX_BOUNDED):
        return SANDBOX_BOUNDED
    if value != SANDBOX_OFF:
        log.warning("SANDBOX_ENTITLEMENTS=%r is neither %r nor %r; treating it as %r",
                    raw, SANDBOX_BOUNDED, SANDBOX_OFF, SANDBOX_OFF)
    return SANDBOX_OFF


SANDBOX_ENTITLEMENTS = _parse_sandbox_mode(os.environ.get("SANDBOX_ENTITLEMENTS"))

# The longest a bounded Sandbox entitlement lives without the device presenting
# its transaction again. The same day a Pro entry gets, for the same reason —
# only the client can refresh it, at cold launch, purchase, restore and
# `Transaction.updates` — and it is the ceiling, not the usual case: Sandbox
# renews a monthly plan every few minutes, so the transaction's own expiry is
# almost always the shorter of the two.
SANDBOX_ENTITLEMENT_TTL = 86_400

# How many distinct attested devices one subscription may entitle.
#
# The signed transaction is handed to the client in plaintext, so a single payer
# can share it. Apple's own Family Sharing tops out at six, which makes six the
# natural cap: invisible to every honest household, bounded for everyone else.
MAX_DEVICES_PER_SUBSCRIPTION = int(os.environ.get("MAX_DEVICES_PER_SUBSCRIPTION", "6"))

# Device-binding records outlive any single entitlement cache entry, otherwise
# the cap resets every 15 minutes and stops being a cap.
DEVICE_BINDING_TTL = 60 * 60 * 24 * 400

# A binding not seen for this long is not a device in use. It is almost always
# an install that was deleted: App Attest mints a *new* key on reinstall, so the
# old subject goes silent forever while still occupying a slot.
#
# This is what makes the cap survivable. Slots used to leak permanently — six
# reinstalls on a single phone exhausted a subscription's whole allowance for
# 400 days, and every later `/auth/entitlement` answered 409, which the client
# swallows. The subscriber then read as `free` and got one scan a day, on the
# subscription they were paying for, with no way back short of deleting the
# record by hand.
DEVICE_BINDING_IDLE_SECONDS = 60 * 60 * 24 * 30


def _is_legacy_subject(identity: str) -> bool:
    """True for a binding keyed by App Attest key id rather than device id.

    Subjects are the hex of a 32-byte key id; device ids are UUID strings.
    An *honest* client's two never collide, which is what lets the sharing
    alert tell a pre-1.3.4 ghost apart from a phone. A dishonest one chooses
    its own `device_id`, so `_bind_device` prefixes any device id of this shape
    with `dev:` before storing it — the classification cannot be inferred from
    a string the caller controls.
    """
    return len(identity) == 64 and all(c in "0123456789abcdef" for c in identity)


class EntitlementError(Exception):
    """Signed transaction was missing, malformed, or failed verification."""


class EntitlementsUnavailable(Exception):
    """The durable store could not be reached, so entitlement is *unknown*.

    Distinct from a genuine miss, which means "this subject is free". Reading
    an outage as a miss downgraded every paying subscriber for its duration.
    """


class Reinstatement(str, Enum):
    """What `EntitlementService.reinstate` found on the access path.

    Three answers, not a bool. "Nothing was lifted" covered both "no block on
    this term" and "a block for another term was kept, and it still denies
    this one", and the operator alert said the first when it was the second.
    """
    LIFTED = "lifted"                 # a block on this term, now gone
    NOT_BLOCKED = "not_blocked"       # nothing held denies this term
    STILL_BLOCKED = "still_blocked"   # a block for another term, kept, denies it


@dataclass(frozen=True)
class Entitlement:
    tier: str                        # "free" | "pro"
    product_id: str | None
    expires_at: int | None           # epoch seconds
    original_transaction_id: str | None
    environment: str                 # "Production" | "Sandbox"
    # When the subscription was first bought (epoch seconds), from Apple's
    # originalPurchaseDate. Renewals keep the original date, so this is what
    # separates a new customer from an existing one checking in.
    original_purchase_at: int | None = None
    # How the subscription was obtained, from Apple's offerType (1 introductory,
    # 2 promotional, 3 offer code; absent for a plain purchase or renewal) and
    # offerDiscountType ("FREE_TRIAL", "PAY_AS_YOU_GO", "PAY_UP_FRONT"). This is
    # what tells a comped user from a paying one in the operator's view.
    offer_type: int | None = None
    offer_discount_type: str | None = None
    # Apple's offerIdentifier: for an offer code, the offer's *reference name*
    # from App Store Connect, never the individual code redeemed. That is why
    # referrals attribute by an in-app claim rather than by code (referral.py).
    offer_identifier: str | None = None
    # What Apple charged for this transaction, in currency units (the JWS
    # carries milliunits). Absent on older transactions.
    price: float | None = None
    currency: str | None = None
    # When Apple revoked this transaction (refund, family-sharing removal), from
    # revocationDate. Only ever populated on the reporting path — the access
    # path turns a revoked transaction into `FREE` before it gets this far.
    revoked_at: int | None = None
    # When Apple charged for *this* transaction (epoch seconds), from
    # purchaseDate: a renewal's or a re-subscription's own date, unlike
    # original_purchase_at. A term bought after a refund cannot be the term
    # refunded, which is what `bought_after_revocation` reads it for.
    purchased_at: int | None = None

    @property
    def is_active(self) -> bool:
        if self.revoked_at is not None:
            return False
        if self.tier != "pro":
            return False
        if self.expires_at is None:
            return True              # non-expiring purchase
        return self.expires_at + EXPIRY_GRACE_SECONDS > int(time.time())

    def to_json(self) -> str:
        return json.dumps({
            "tier": self.tier, "product_id": self.product_id,
            "expires_at": self.expires_at,
            "original_transaction_id": self.original_transaction_id,
            "environment": self.environment,
            "original_purchase_at": self.original_purchase_at,
            "offer_type": self.offer_type,
            "offer_discount_type": self.offer_discount_type,
            "offer_identifier": self.offer_identifier,
            "price": self.price, "currency": self.currency,
            "revoked_at": self.revoked_at,
            "purchased_at": self.purchased_at,
        })

    @staticmethod
    def from_json(raw: str) -> "Entitlement":
        d = json.loads(raw)
        return Entitlement(
            tier=d.get("tier", "free"), product_id=d.get("product_id"),
            expires_at=d.get("expires_at"),
            original_transaction_id=d.get("original_transaction_id"),
            environment=d.get("environment", "Production"),
            original_purchase_at=d.get("original_purchase_at"),
            offer_type=d.get("offer_type"),
            offer_discount_type=d.get("offer_discount_type"),
            offer_identifier=d.get("offer_identifier"),
            price=d.get("price"), currency=d.get("currency"),
            revoked_at=d.get("revoked_at"),
            purchased_at=d.get("purchased_at"),
        )


FREE =Entitlement("free", None, None, None, "Production")


def bought_after_revocation(ent: Entitlement, tombstone: dict) -> bool:
    """Whether `ent`'s transaction was bought after the revocation a refund
    tombstone records, and so cannot be the term that was taken back.

    The tombstone's expiry alone cannot say. Monthly and yearly are one
    subscription group at one level, so a re-subscription keeps the original
    transaction id across products: a monthly bought after a refunded yearly
    expires about eleven months before the yearly would have, and the expiry
    rule denied it for every one of those months. A pre-refund transaction
    Apple redelivers was bought before the refund, so this never excuses one.
    Without a purchase date (an entry cached before it was kept) it answers
    no, and the expiry decides as before.
    """
    revoked_at = tombstone.get("revoked_at")
    # getattr: the operator's index and /sub hand in what they hold, which
    # need not be an Entitlement built since this field existed.
    purchased_at = getattr(ent, "purchased_at", None)
    return (isinstance(purchased_at, (int, float))
            and isinstance(revoked_at, (int, float))
            and purchased_at > revoked_at)


def is_bounded(ent: Entitlement) -> bool:
    """Whether `ent` is a Sandbox entitlement held on the bounded terms.

    The question every consumer outside this module needs answered is "is this
    a customer?", and for a bounded entitlement the answer is no: it is Pro for
    the device holding it and nothing else. The operator's index, counts and
    alerts and the referral reward all skip it.

    Keyed on trust rather than on the word "Sandbox", so a staging deployment
    that lists Sandbox in ALLOWED_STOREKIT_ENVIRONMENTS sees its testers exactly
    as it always has. Covers the inactive `FREE` a bounded transaction
    collapses to as well — see `verify_signed_transaction` — which is what
    keeps an expired tester transaction from reading as a churned customer.
    """
    return (getattr(ent, "environment", None) == SANDBOX_ENVIRONMENT
            and SANDBOX_ENVIRONMENT not in ALLOWED_ENVIRONMENTS)


#: Apple sends leaf, intermediate, root — exactly three, which is what Apple's
#: own `app-store-server-library` requires (`if len(certificates) != 3`). The
#: bound is also what stops an unauthenticated caller choosing how much work
#: the server does.
X5C_CHAIN_LENGTH = 3

#: The two extension OIDs Apple's own verifier requires, and the reason a
#: chain-to-the-pinned-root check is not sufficient on its own.
#:
#: Apple Root CA G3 is not a StoreKit-only root. It anchors several CA branches
#: that issue P-256 leaves to ordinary enrolled developers from a CSR — an
#: Apple Pay payment-processing certificate is the clearest example, where the
#: developer generates and keeps the private key. Without a purpose check, any
#: such leaf could sign a transaction payload that this module would accept as
#: Apple's, because every other property held: it chains to the pinned root
#: through CA-flagged intermediates and its key is an EC key.
#:
#: Verified against
#: apple/app-store-server-library-python `signed_data_verifier.py`, which
#: checks the same two OIDs on `trusted_chain[0]` and `trusted_chain[1]`.
LEAF_PURPOSE_OID = "1.2.840.113635.100.6.11.1"
INTERMEDIATE_PURPOSE_OID = "1.2.840.113635.100.6.2.1"


def _decode_x5c_chain(header: dict) -> list[x509.Certificate]:
    chain = header.get("x5c")
    # Exactly three, checked *before* any base64 or DER parsing.
    #
    # `_verify_chain` walks the whole caller-supplied list: a validity check on
    # every certificate, a CA check on every non-leaf, and one ECDSA
    # verification per adjacent pair. The only early abort was the root pin, so
    # putting the genuine Apple Root CA G3 last bought an attacker the entire
    # walk over as many certificates as they cared to send — on
    # `/apple/notifications`, which is unauthenticated by necessity. That is a
    # CPU amplifier, not a signature check.
    if not isinstance(chain, list) or len(chain) != X5C_CHAIN_LENGTH:
        raise EntitlementError(
            "Signed transaction certificate chain is not Apple's three.")
    try:
        return [x509.load_der_x509_certificate(base64.b64decode(c)) for c in chain]
    except Exception:
        raise EntitlementError("Signed transaction certificates could not be parsed.") from None


def _verify_chain(certs: list[x509.Certificate]) -> x509.Certificate:
    """Verify leaf → intermediate → Apple Root CA G3. Returns the leaf."""
    root = x509.load_pem_x509_certificate(APPLE_ROOT_CA_G3_PEM)
    now = datetime.now(timezone.utc)

    # The root pin runs first: it is one comparison and it rejects every chain
    # that was not built on Apple's CA, so nothing below is spent on one that
    # was never going to verify.
    if (certs[-1].public_bytes(serialization.Encoding.DER)
            != root.public_bytes(serialization.Encoding.DER)):
        raise EntitlementError("Signed transaction is not rooted in Apple's CA.")

    for cert in certs:
        if cert.not_valid_before_utc > now or cert.not_valid_after_utc < now:
            raise EntitlementError("Signed transaction certificate is not valid today.")

    # Every non-leaf certificate must actually be allowed to sign certificates.
    # Without this an attacker who obtains any Apple-chained *leaf* could use it
    # as an intermediate and mint their own transaction-signing certificate.
    # Root pinning above bounds the damage, but a permissive chain walk is a
    # latent flaw and cheap to close.
    for issuer in certs[1:]:
        _require_ca(issuer)

    for child, parent in zip(certs, certs[1:]):
        try:
            key = parent.public_key()
            if not isinstance(key, ec.EllipticCurvePublicKey):
                raise EntitlementError("Unexpected certificate key type.")
            # See the matching guard in appattest._verify_chain: None here is
            # a TypeError out of ec.ECDSA, which `except InvalidSignature`
            # would not catch, on a chain supplied by the caller.
            algorithm = child.signature_hash_algorithm
            if algorithm is None:
                raise EntitlementError(
                    "Certificate uses an unsupported signature algorithm.")
            key.verify(child.signature, child.tbs_certificate_bytes,
                       ec.ECDSA(algorithm))
        except InvalidSignature:
            raise EntitlementError("Signed transaction chain is not signed by Apple.") from None

    # What the certificates are *for*, which the walk above does not establish.
    _require_purpose(certs[0], LEAF_PURPOSE_OID, "leaf")
    _require_purpose(certs[1], INTERMEDIATE_PURPOSE_OID, "intermediate")
    return certs[0]


def _require_purpose(cert: x509.Certificate, oid: str, what: str) -> None:
    """Assert a certificate carries the extension marking it for this job.

    Chaining to the pinned root proves who issued the certificate, not what it
    was issued *for*. See `LEAF_PURPOSE_OID`.
    """
    try:
        cert.extensions.get_extension_for_oid(x509.ObjectIdentifier(oid))
    except x509.ExtensionNotFound:
        raise EntitlementError(
            f"Signed transaction {what} is not an App Store signing "
            f"certificate.") from None


def _require_ca(cert: x509.Certificate) -> None:
    """Assert a certificate is a CA permitted to sign other certificates."""
    try:
        constraints = cert.extensions.get_extension_for_class(
            x509.BasicConstraints).value
    except x509.ExtensionNotFound:
        raise EntitlementError("Signed transaction chain is malformed.") from None
    if not constraints.ca:
        raise EntitlementError("Signed transaction chain is malformed.")

    # keyUsage is optional in X.509; when present it must permit cert signing.
    try:
        usage = cert.extensions.get_extension_for_class(x509.KeyUsage).value
    except x509.ExtensionNotFound:
        return
    if not usage.key_cert_sign:
        raise EntitlementError("Signed transaction chain is malformed.")


def verify_apple_jws(jws_value: str, *, max_length: int = 16_384) -> dict:
    """Verify an Apple-signed JWS against the pinned root and return its payload.

    Every JWS Apple hands us — a StoreKit signed transaction, and the
    `signedPayload` of an App Store Server Notification and the transaction
    nested inside it — is ES256 with the signing chain in the `x5c` header, so
    this is the one place that decides whether something really came from
    Apple. It is deliberately shared rather than copied: a second
    implementation is a second thing to get wrong, and this one is the only
    reason the server can trust a purchase it never saw a device make.

    Returns the decoded payload. Says nothing about what the payload *means* —
    bundle, environment and product are the caller's to check.
    """
    if not jws_value or len(jws_value) > max_length:
        raise EntitlementError("Missing or oversized signed payload.")

    try:
        header = jwt.get_unverified_header(jws_value)
    except Exception:
        raise EntitlementError("Signed payload header could not be read.") from None

    if header.get("alg") != "ES256":
        # Refuse alg confusion outright, including "none".
        raise EntitlementError("Unexpected signing algorithm.")

    # Narrowed before use, mirroring the check _verify_chain applies to the
    # parent keys. `public_key()` can return DSA/RSA/Ed25519 types that PyJWT
    # will not accept for ES256, and the leaf comes from the caller's chain.
    try:
        leaf_key = _verify_chain(_decode_x5c_chain(header)).public_key()
    # What cryptography raises for a signature algorithm, a key or an extension
    # it cannot read. The certificates are the caller's, so each was a 500
    # where the answer is a refusal. See the same guard in appattest.py.
    except (UnsupportedAlgorithm, ValueError, x509.DuplicateExtension,
            x509.UnsupportedGeneralNameType):
        raise EntitlementError(
            "Signed transaction certificates could not be read.") from None
    if not isinstance(leaf_key, ec.EllipticCurvePublicKey):
        raise EntitlementError("Unexpected certificate key type.")

    try:
        return jwt.decode(
            jws_value,
            key=leaf_key,
            algorithms=["ES256"],
            # Apple's payloads carry no aud/iss; subscription expiry is handled
            # by the caller against StoreKit's own `expiresDate` field.
            options={"verify_aud": False, "verify_iss": False, "verify_exp": False},
        )
    except jwt.InvalidSignatureError:
        raise EntitlementError("Signed payload signature is invalid.") from None
    except Exception:
        raise EntitlementError("Signed payload could not be decoded.") from None


def entitlement_from_payload(payload: dict, *, environment: str) -> Entitlement:
    """Build an `Entitlement` from a decoded StoreKit transaction payload.

    Separated from `verify_signed_transaction` because there are now two ways
    to arrive at a verified payload: this module's own `verify_apple_jws`, and
    Apple's `SignedDataVerifier` in `appstorestatus.py`, which the App Store
    Server API path uses. Both end up holding the same JSON, and the fiddly
    part is not the signature — it is that every timestamp is milliseconds and
    `price` is milliunits, so a second transcription is a second chance to
    divide by the wrong thousand and report someone's £39.99 yearly as £39,990.

    Takes `environment` separately rather than reading `payload["environment"]`
    because the caller has already had to decide whether that value is allowed.
    Re-reading it here would let a payload disagree with the gate that admitted
    it.

    Says nothing about whether the entitlement is *live* — that is
    `Entitlement.is_active`, and the tier is unconditionally "pro" because a
    signed transaction exists. Collapsing an expired or revoked one to FREE is
    the caller's decision, and only the access path makes it.
    """
    # StoreKit timestamps are milliseconds.
    expires_ms = payload.get("expiresDate")
    expires_at = int(expires_ms / 1000) if isinstance(expires_ms, (int, float)) else None
    purchased_ms = payload.get("originalPurchaseDate")
    original_purchase_at = (int(purchased_ms / 1000)
                            if isinstance(purchased_ms, (int, float)) else None)

    offer_type = payload.get("offerType")
    offer_type = int(offer_type) if isinstance(offer_type, (int, float)) else None
    offer_discount_type = payload.get("offerDiscountType")
    if not isinstance(offer_discount_type, str):
        offer_discount_type = None
    offer_identifier = payload.get("offerIdentifier")
    if not isinstance(offer_identifier, str):
        offer_identifier = None
    price_milli = payload.get("price")
    price = round(price_milli / 1000, 2) if isinstance(price_milli, (int, float)) else None
    currency = payload.get("currency") if isinstance(payload.get("currency"), str) else None

    revoked_ms = payload.get("revocationDate")
    revoked_at = (int(revoked_ms / 1000)
                  if isinstance(revoked_ms, (int, float)) else None)
    this_purchase_ms = payload.get("purchaseDate")
    purchased_at = (int(this_purchase_ms / 1000)
                    if isinstance(this_purchase_ms, (int, float)) else None)

    return Entitlement(
        tier="pro",
        product_id=payload.get("productId"),
        expires_at=expires_at,
        original_transaction_id=payload.get("originalTransactionId"),
        environment=environment,
        original_purchase_at=original_purchase_at,
        offer_type=offer_type,
        offer_discount_type=offer_discount_type,
        offer_identifier=offer_identifier,
        price=price,
        currency=currency,
        revoked_at=revoked_at,
        purchased_at=purchased_at,
    )


def verify_signed_transaction(
    jws_value: str,
    bundle_id: str,
    allowed_product_ids: set[str] | None = None,
    allowed_environments: frozenset[str] | None = None,
    *,
    allow_inactive: bool = False,
    allow_bounded_sandbox: bool = False,
) -> Entitlement:
    """Verify a StoreKit 2 JWS and return the entitlement it proves.

    `allow_inactive` returns what the transaction *says* even when it is
    expired or revoked, instead of collapsing to `FREE`. It exists for the
    App Store Server Notification path, which has to be able to record a
    subscription ending — a churn it reported as `FREE` would be
    indistinguishable from one it never heard about. It must never be set on a
    path that grants access: `FREE` is what keeps an expired transaction from
    being Pro, and `Entitlement.is_active` is the check that replaces it.

    `allow_bounded_sandbox` also admits a Sandbox transaction the environments
    do not trust, when SANDBOX_ENTITLEMENTS is `bounded`. Nothing on the result
    says "bounded" except its `environment`; `is_bounded` is how a caller tells.
    Only `EntitlementService.record` passes it, and only for an App
    Attest-authenticated caller, because that is where the bounds are applied —
    any other path that admitted Sandbox would admit it unbounded.
    """
    payload = verify_apple_jws(jws_value)

    if payload.get("bundleId") != bundle_id:
        raise EntitlementError("Signed transaction is for a different app.")

    # Environment gate. Must run before the entitlement is built: a Sandbox JWS
    # is cryptographically indistinguishable from a production one, so this is
    # the *only* thing separating a free tester account from paid Pro.
    environments = ALLOWED_ENVIRONMENTS if allowed_environments is None else allowed_environments
    environment = payload.get("environment", "Production")
    bounded = (environment not in environments
               and allow_bounded_sandbox
               and environment == SANDBOX_ENVIRONMENT
               and SANDBOX_ENTITLEMENTS == SANDBOX_BOUNDED)
    if environment not in environments and not bounded:
        log.warning("rejected transaction from disallowed environment",
                    extra={"environment": environment,
                           "allowed": sorted(environments)})
        raise EntitlementError("Signed transaction is from the wrong environment.")

    product_id = payload.get("productId")
    if allowed_product_ids and product_id not in allowed_product_ids:
        raise EntitlementError("Signed transaction is for an unrecognised product.")

    ent = entitlement_from_payload(payload, environment=environment)
    revoked_at = ent.revoked_at
    if allow_inactive:
        return ent
    # A bounded transaction that has ended still says which environment it came
    # from. `FREE` claims Production, and `record` would take that as Apple's
    # word on this subject — deleting a real subscriber's stored proof and
    # alerting the operator to a churn — on the strength of a tester's expiry.
    free = replace(FREE, environment=environment) if bounded else FREE
    if revoked_at is not None:
        log.info("signed transaction was revoked", extra={"product_id": product_id})
        return free
    if not ent.is_active:
        log.info("signed transaction has expired", extra={"product_id": product_id})
        return free
    return ent


class EntitlementService:
    """Verifies signed transactions and caches the outcome per subject."""

    def __init__(self, cache, bundle_id: str, allowed_product_ids: set[str] | None = None,
                 max_devices: int = MAX_DEVICES_PER_SUBSCRIPTION) -> None:
        self._cache = cache
        self._bundle_id = bundle_id
        self._allowed = allowed_product_ids
        self._max_devices = max_devices

    @staticmethod
    def _key(subject: str) -> str:
        return f"ent:{subject}"

    @staticmethod
    def _device_key(original_transaction_id: str) -> str:
        return f"txn:{original_transaction_id}"

    @staticmethod
    def _proof_key(subject: str) -> str:
        return f"entproof:{subject}"

    @staticmethod
    def _revoked_key(original_transaction_id: str) -> str:
        return f"entrevoked:{original_transaction_id}"

    @staticmethod
    def _sandbox_key(original_transaction_id: str) -> str:
        """The one device holding a bounded Sandbox transaction right now."""
        return f"entsandbox:{original_transaction_id}"

    @classmethod
    def _tombstone_key(cls, ent: Entitlement) -> str:
        """Where the revocation of `ent`'s term is recorded.

        Sandbox gets a namespace of its own. Apple does not promise that a
        Sandbox transaction id can never equal a Production one, and a tester
        can have Apple sign a REFUND for their own Sandbox purchase whenever
        they like — so an unscoped key would let one deny a paying customer.
        """
        otid = ent.original_transaction_id or ""
        if ent.environment == SANDBOX_ENVIRONMENT:
            return f"entrevoked:sandbox:{otid}"
        return cls._revoked_key(otid)

    @contextlib.asynccontextmanager
    async def _tombstone_lock(self, key: str):
        """Hold `key`'s lock while its tombstone is read and rewritten.

        Apple sends one REFUND per refunded transaction, in no promised order,
        and two can be handled at once — on two replicas, or interleaved on one
        event loop between the read and the write. Unguarded, the second write
        could replace the first's later expiry with its own earlier one, and
        `_rederive` would restore the refunded term from the pre-refund proof.
        A refund reversal reads and deletes the same key, so it takes this too.

        `required` throughout: a lock that fell back to one process's memory
        would exclude nothing on the other replicas.
        """
        lock_key = f"{key}:lock"
        token = secrets.token_hex(8)
        deadline = time.monotonic() + TOMBSTONE_LOCK_WAIT_SECONDS
        while not await self._cache.add(lock_key, token, TOMBSTONE_LOCK_TTL,
                                        required=True):
            if time.monotonic() >= deadline:
                raise CacheUnavailable("the refund tombstone is locked by another "
                                       "notification; Apple will retry")
            await asyncio.sleep(TOMBSTONE_LOCK_POLL_SECONDS)
        try:
            yield
        finally:
            try:
                # Only our own: a holder that overran the TTL must not release
                # the lock a later caller now holds.
                if await self._cache.get(lock_key, required=True) == token:
                    await self._cache.delete(lock_key, required=True)
            except Exception as exc:
                # The TTL releases it; the tombstone write already landed or
                # already raised.
                log.warning("refund tombstone lock release failed: %s",
                            type(exc).__name__)

    async def revoke(self, ent: Entitlement, revoked_at: int | None = None) -> bool:
        """Record that Apple has taken a subscription back.

        A stored proof is a *snapshot*: it carries the revocation state it was
        signed with, and Apple never rewrites it. A refund does not touch
        `expiresDate`, so the pre-refund JWS keeps verifying and keeps saying
        active — and `_rederive` re-cached Pro from it on every miss, for the
        rest of the paid term. A yearly refunded on day three bought unlimited
        scans until the following September.

        The three things that looked like they prevented this all missed. The
        proof-deleting branch in `record` only runs if the *client* presents a
        revoked transaction, and the client never does: it sets `activeJWS`
        only when `revocationDate == nil`, and `currentEntitlements` omits
        revoked transactions entirely. `clear()` had no production caller at
        all. And the notification handler verified the REFUND, sent the
        operator a Telegram message, and touched no entitlement state — while
        with a proof store in place, not revoking *is* granting.

        So the revocation has to live on the access path, keyed by something a
        notification actually carries. A notification has no App Attest
        subject — `notify` only ever stores a one-way pseudonym — so the
        subject's proof key cannot be found from here. `originalTransactionId`
        can, and that is what this is keyed on.

        The tombstone stores the revoked term's own expiry, not just the
        revocation date, because `originalTransactionId` is stable across
        renewals *and* re-subscriptions. Keyed on the id alone, this would
        permanently deny someone who later paid again. A later renewal of the
        same product expires later, so comparing expiries kills the term that
        was taken back; a term *bought* after the revocation is spared
        whatever it expires (`bought_after_revocation`), because a monthly
        bought after a refunded yearly keeps the id and expires earlier.

        One tombstone per subscription, so a second refund merges into it
        rather than replacing it: the later expiry and the later revocation
        are kept, and a non-expiring one wins. Apple sends a REFUND per
        refunded transaction in no promised order, and an older term's
        arriving second used to move the expiry back, off the current term
        that was also refunded, which `_rederive` then restored from the
        pre-refund proof.
        """
        otid = ent.original_transaction_id
        if not otid:
            # Nothing to key on, and nothing a retry would fix.
            log.warning("a revocation notification carried no "
                        "original transaction id")
            return False
        key = self._tombstone_key(ent)
        async with self._tombstone_lock(key):
            await self._write_tombstone(ent, key, revoked_at)
        log.info("subscription revoked by Apple",
                 extra={"product_id": ent.product_id,
                        "environment": ent.environment})
        return True

    async def _write_tombstone(self, ent: Entitlement, key: str,
                               revoked_at: int | None) -> None:
        """`revoke`'s read-merge-write, called under the tombstone's lock."""
        otid = ent.original_transaction_id or ""
        when = revoked_at or ent.revoked_at or int(time.time())
        # None for a non-expiring purchase, which is then treated as fully
        # revoked — there is no later term it could be confused with.
        expires_at = ent.expires_at
        # `required`, as the write below is: a read that fell back to memory
        # would find nothing and overwrite the stored tombstone with this one.
        existing = await self._cache.get(key, required=True)
        if existing:
            try:
                previous = json.loads(existing)
                previous_expiry = previous.get("expires_at")
                previous_when = previous.get("revoked_at")
            except Exception:
                # Unparseable reads as fully revoked in `_is_revoked`; kept so.
                previous_expiry, previous_when = None, None
                expires_at = None
            if not isinstance(previous_expiry, (int, float)) or expires_at is None:
                expires_at = None
            else:
                expires_at = max(previous_expiry, expires_at)
            if isinstance(previous_when, (int, float)):
                when = max(previous_when, when)
        payload = json.dumps({"revoked_at": when, "expires_at": expires_at})
        # Exceptions propagate. A tombstone that was not written is a
        # subscriber who keeps paid access they were refunded for, so the
        # caller has to know — this is the one write in the entitlement path
        # that must not be best-effort.
        #
        # `required`, or they would not. `ResilientCache` sends a failed write
        # that is not required to this replica's memory and returns as if it
        # had landed, so for a whole Redis outage this wrote every tombstone to
        # one process, returned True, and the route answered Apple 200 with
        # nothing to retry. Once Redis was back `_is_revoked` read Redis, found
        # nothing, and `_rederive` restored Pro from the pre-refund proof for
        # the rest of the refunded term. The comment above was true only of a
        # cache that raises.
        #
        # At least as long as any proof it has to outlive: a proof's TTL is
        # capped at its own expiry plus grace, so this covers every one.
        await self._cache.set(key, payload, ENTITLEMENT_PROOF_TTL, required=True)
        if ent.environment == SANDBOX_ENVIRONMENT:
            # A bounded entitlement has no proof for the tombstone to stop
            # re-deriving; what keeps it alive is the claim, which `current()`
            # checks on every read. Dropping it withdraws the access at the
            # holder's next request rather than when their entry lapses. The
            # tombstone still matters: it refuses the pre-refund JWS if it is
            # presented again.
            #
            # `required` for the same reason as the tombstone: a delete that
            # fell back to memory left the claim in Redis for the rest of its
            # TTL, up to a day of Pro after a refund Apple was told we handled.
            await self._cache.delete(self._sandbox_key(otid), required=True)

    async def reinstate(self, ent: Entitlement) -> Reinstatement:
        """Lift the tombstone `revoke` wrote, because Apple reversed the refund.

        Without this a REFUND_REVERSED changed nothing: the tombstone kept
        denying the term for its 400-day lifetime, so a customer whose refund
        Apple had reversed read as free on every sync — `record` cached FREE
        and deleted their proof each time. Nothing else cleared it: `/sub`
        could not see it, and the only way out was `redis-cli` against
        production.

        Only the term Apple reinstated, which is the one whose expiry the
        tombstone stored: Apple keeps the renewal date when it reverses a
        refund. A tombstone for any other term is a different refund, which
        this reversal says nothing about, so it stays. Grants nothing by
        itself either: the term still has to be proven by a signed
        transaction — at the device's next sync, or from the proof the server
        still holds.

        Raises, like `revoke`, when the store cannot be read or written, so the
        webhook answers 5xx and Apple retries.

        `STILL_BLOCKED` is the case to act on: the tombstone was kept because
        its expiry differs, but it is later than this term's, so it goes on
        denying the term Apple just reinstated. That is what a reversal whose
        `expiresDate` is not the refunded term's would look like, and only
        the operator can settle it, from `/sub`.
        """
        otid = ent.original_transaction_id
        if not otid:
            log.warning("a refund reversal carried no original transaction id")
            return Reinstatement.NOT_BLOCKED
        # The key `revoke` wrote: a Sandbox tombstone has its own namespace,
        # and reading the Production key here left a Sandbox reversal unable
        # to find it (#398).
        key = self._tombstone_key(ent)
        async with self._tombstone_lock(key):
            return await self._lift_tombstone(ent, key)

    async def _lift_tombstone(self, ent: Entitlement, key: str) -> Reinstatement:
        """`reinstate`'s read-and-delete, called under the tombstone's lock."""
        raw = await self._cache.get(key, required=True)
        if not raw:
            return Reinstatement.NOT_BLOCKED
        try:
            tombstone = json.loads(raw)
            revoked_expiry = tombstone.get("expires_at")
        except Exception:
            # Unparseable, but about this subscription, and Apple has just said
            # the refund no longer stands.
            tombstone, revoked_expiry = {}, None
        if (revoked_expiry is not None and ent.expires_at is not None
                and revoked_expiry != ent.expires_at):
            log.info("refund reversal is for a different term than the "
                     "tombstone; kept", extra={"product_id": ent.product_id})
            # The same rule `_is_revoked` applies.
            denies = (not bought_after_revocation(ent, tombstone)
                      and ent.expires_at <= revoked_expiry)
            return Reinstatement.STILL_BLOCKED if denies else Reinstatement.NOT_BLOCKED
        await self._cache.delete(key, required=True)
        log.info("refund reversed by Apple; term reinstated",
                 extra={"product_id": ent.product_id})
        return Reinstatement.LIFTED

    async def _is_revoked(self, ent: Entitlement) -> bool | None:
        """Whether Apple has since taken back the term this entitlement covers.

        Consulted after verification, because the JWS can never carry a
        revocation that post-dates its own signature. None when the tombstone
        could not be read: not revoked, as far as anyone can tell, but not
        something to cache Pro on for a day either (`_rederive`).
        """
        otid = ent.original_transaction_id
        if not otid:
            return False
        try:
            # `required`: without it a failed read was answered from process
            # memory, found nothing, and reported "not revoked" — so the
            # warning below never fired and `_rederive` cached Pro for 24h
            # on a read that never reached Redis (AUDIT-2026-10-27).
            raw = await self._cache.get(self._tombstone_key(ent), required=True)
        except Exception as exc:
            # Fail open, loudly. Both callers have already read the proof or
            # the entry from this same cache, so a failure on this one key is
            # not an outage — and refusing Pro here would drop paying
            # subscribers on a transient error. The invariant is re-checked on
            # the next request, which is a bounded window; the alternative is
            # an unbounded one for everyone.
            log.warning("revocation tombstone read failed: %s", exc)
            return None
        if not raw:
            return False
        try:
            tombstone = json.loads(raw)
        except Exception:
            # Unparseable, but present. A tombstone is a tombstone.
            return True
        if bought_after_revocation(ent, tombstone):
            # A re-subscription after the refund, whatever it expires.
            return False
        revoked_expiry = tombstone.get("expires_at")
        if ent.expires_at is None or revoked_expiry is None:
            return True
        # A renewal or re-subscription in the same product reuses the original
        # transaction id and extends the expiry, so a term bought before the
        # refund is dead when it ends at or before the revoked one.
        return ent.expires_at <= revoked_expiry

    @staticmethod
    def _cache_ttl(ent: Entitlement) -> int:
        """Lifetime of the short entitlement entry written for `ent`."""
        ttl = PRO_ENTITLEMENT_CACHE_TTL if ent.tier == "pro" else ENTITLEMENT_CACHE_TTL
        if ent.expires_at:
            # Never cache past the subscription's own expiry.
            ttl = max(60, min(ttl, ent.expires_at - int(time.time())))
        return ttl

    async def _grace_until(self, ent: Entitlement) -> int | None:
        """When the Billing Grace Period on `ent`'s term ends, if Apple has
        said it is in one and it has not ended. None otherwise, including when
        the record cannot be read: the transaction alone says expired."""
        otid = ent.original_transaction_id
        if not otid or ent.expires_at is None:
            return None
        try:
            raw = await self._cache.get(_grace_key(ent))
            record = json.loads(raw) if raw else None
        except Exception as exc:
            log.warning("billing grace read failed: %s", type(exc).__name__)
            return None
        if not isinstance(record, dict):
            return None
        until, term = record.get("until"), record.get("expires_at")
        if (isinstance(until, bool) or not isinstance(until, (int, float))
                or isinstance(term, bool) or not isinstance(term, (int, float))):
            return None
        # The grace extends the term that failed to renew, so an older term
        # presented now is not covered by it.
        if ent.expires_at < term:
            return None
        until = int(min(until, ent.expires_at + BILLING_GRACE_MAX_SECONDS))
        return until if until > int(time.time()) else None

    async def _graced(self, jws_value: str) -> Entitlement | None:
        """The entitlement an expired transaction proves while Apple's Billing
        Grace Period runs: the same term, Pro until the grace ends. None when
        the transaction is not one Apple is holding in grace.

        StoreKit keeps listing the subscription during grace, so the app
        presents the expired transaction and expects Pro; without this the
        server answered free and the customer saw "We couldn't confirm your
        subscription" while Apple was still trying to charge them.
        """
        try:
            raw = verify_signed_transaction(
                jws_value, self._bundle_id, self._allowed, allow_inactive=True)
        except EntitlementError:
            return None
        if raw.tier != "pro" or raw.revoked_at is not None or is_bounded(raw):
            return None
        until = await self._grace_until(raw)
        if until is None:
            return None
        # Checked on the term itself: the extended expiry would read as a later
        # term than the one a refund denied.
        if await self._is_revoked(raw) is not False:
            return None
        log.info("entitlement honoured in billing grace",
                 extra={"product_id": raw.product_id})
        return replace(raw, expires_at=until)

    async def record(self, subject: str, jws_value: str,
                     device_id: str | None = None, *,
                     authenticated: bool = False) -> Entitlement:
        """Verify, device-bind, and cache. Raises `EntitlementError` if invalid.

        `device_id` is the client's stable per-device identifier (Keychain-
        backed from iOS 1.3.4). When present, the subscription is bound to it
        rather than to `subject`, so reinstalls on one phone occupy one slot.

        `authenticated` is `Principal.authenticated`: the caller presented a
        token this service minted after App Attest. It is the only thing that
        admits a Sandbox transaction on the bounded terms (SANDBOX_ENTITLEMENTS)
        and it defaults to False, so a caller that does not say is refused
        Sandbox exactly as before. Raises `EntitlementsUnavailable` when the
        result could not be stored: the bounded path's claim
        (`_claim_sandbox`), or a Production entry or proof.
        """
        ent = verify_signed_transaction(jws_value, self._bundle_id, self._allowed,
                                        allow_bounded_sandbox=authenticated)
        if is_bounded(ent):
            return await self._record_bounded(subject, ent, device_id)
        if ent.tier != "pro":
            ent = await self._graced(jws_value) or ent

        if ent.tier == "pro" and await self._is_revoked(ent):
            # Apple has taken this term back since the transaction was signed,
            # so the signature proves nothing about entitlement any more.
            log.info("refused an entitlement Apple has revoked",
                     extra={"product_id": ent.product_id})
            await self._store(subject, FREE, None)
            return FREE

        # Bind before caching. Binding no longer refuses anyone, so this is
        # ordering for its own sake rather than a gate: the record should
        # reflect this install before anything reads an entitlement for it.
        if ent.tier == "pro" and ent.original_transaction_id:
            await self._bind_device(subject, ent, device_id)

        await self._store(subject, ent, jws_value if ent.tier == "pro" else None)

        log.info("entitlement recorded",
                 extra={"tier": ent.tier, "product_id": ent.product_id})
        return ent

    async def _store(self, subject: str, ent: Entitlement,
                     proof: str | None) -> None:
        """Write a Production result: the short entry, and the proof behind it.

        No proof means Apple's latest word is that this subject is not
        entitled, so any proof still held for it is void. Without the delete a
        refunded or expired subscription would be resurrected by `_rederive`
        the moment the short free entry lapsed — the proof carries the
        revocation state it was signed with, not today's.

        `required`: a write that fell back to memory was acknowledged with a
        200, and the app does not send that transaction again for 12 hours,
        so once Redis answered again a subscriber read as free. A 503 is
        retried at the app's next refresh. Safe to repeat.
        """
        try:
            await self._cache.set(self._key(subject), ent.to_json(),
                                  self._cache_ttl(ent), required=True)
            if proof is not None:
                await self._store_proof(subject, ent, proof)
            else:
                await self._cache.delete(self._proof_key(subject), required=True)
        except CacheUnavailable as exc:
            raise EntitlementsUnavailable(str(exc)) from exc

    # ── Sandbox, on bounded terms ────────────────────────────────────────
    #
    # Everything below serves SANDBOX_ENTITLEMENTS. It shares the revocation
    # tombstone with the path above and nothing else: no proof, no `txn:`
    # device binding, no six-device allowance.

    @staticmethod
    def _bounded_ttl(ent: Entitlement) -> int:
        """Lifetime of a bounded entitlement: SANDBOX_ENTITLEMENT_TTL, or less.

        Capped at the transaction's expiry *plus the grace* `is_active` gives
        every entitlement, unlike `_cache_ttl`. A Production entry can stop at
        the bare expiry because the proof re-derives it through the grace
        hour; a bounded one has no proof, and Sandbox renews a monthly plan
        every few minutes. Stopping at the bare expiry would drop a reviewer to
        the free tier in the gap between each renewal and the client
        re-presenting it — the rejection this path exists to prevent.
        """
        ttl = SANDBOX_ENTITLEMENT_TTL
        if ent.expires_at:
            ttl = max(60, min(ttl, ent.expires_at + EXPIRY_GRACE_SECONDS
                              - int(time.time())))
        return ttl

    async def _record_bounded(self, subject: str, ent: Entitlement,
                              device_id: str | None) -> Entitlement:
        """Record a Sandbox entitlement on the bounded terms.

        Writes the short entitlement entry and the one-device claim, and never
        a proof: when the entry lapses the device has to present a live
        transaction again. See SANDBOX_ENTITLEMENTS for the whole rule set.
        """
        if ent.tier == "pro" and await self._is_revoked(ent):
            log.info("refused a sandbox entitlement Apple has revoked",
                     extra={"product_id": ent.product_id})
            ent = replace(FREE, environment=ent.environment)

        if ent.tier != "pro":
            # Ends this subject's Sandbox access and nothing else. Unlike the
            # Production path this leaves any stored proof alone: Sandbox never
            # writes one, so a proof here is a real subscription, and a
            # tester's expiry is not Apple's word on it. `current()` reads this
            # entry as inactive and re-derives from that proof if there is one.
            await self._cache.set(
                self._key(subject), ent.to_json(), self._cache_ttl(ent))
            return ent

        otid = ent.original_transaction_id
        if not otid:
            # The one-device rule is keyed on it. Without one there is nothing
            # to bound, and an unbounded Sandbox grant is the one thing this
            # path must never produce.
            raise EntitlementError(
                "Sandbox transaction carries no original transaction id.")

        ttl = self._bounded_ttl(ent)
        await self._claim_sandbox(subject, otid, device_id, ttl)
        await self._cache.set(self._key(subject), ent.to_json(), ttl)
        log.info("sandbox entitlement recorded on bounded terms",
                 extra={"product_id": ent.product_id, "ttl": ttl})
        return ent

    @staticmethod
    def _decode_claim(raw: str | None) -> dict | None:
        if not raw:
            return None
        try:
            claim = json.loads(raw)
        except Exception:
            return None
        return claim if isinstance(claim, dict) else None

    async def _claim_sandbox(self, subject: str, otid: str,
                             device_id: str | None, ttl: int) -> None:
        """Make this device the one holder of a Sandbox transaction.

        **The rule is replace, not refuse.** The most recent device to present
        the transaction holds it, and `current()` reads every other subject's
        entry for it as free. So at most one device is Pro on it at any
        moment, and sharing one buys nothing but taking turns. Refusing would
        instead lock the transaction to whichever device got there first for
        up to a day, and the case this path exists for — App Review — is also
        the one likeliest to move between an iPhone and an iPad on one
        Sandbox account.

        The identity compared is `device_id` when the client sends one, so a
        reinstall on the same phone takes the claim over without it counting
        as a move; the subject stored is what `current()` checks.

        Unlike `_bind_device`, this is an authorisation boundary — the only
        thing keeping one tester transaction from being Pro on any number of
        phones — so it fails closed: an unreachable durable store raises
        `EntitlementsUnavailable` rather than granting without a claim.
        """
        key = self._sandbox_key(otid)
        identity = device_id or subject
        try:
            previous = self._decode_claim(await self._cache.get(key, required=True))
            if previous is not None and previous.get("device") != identity:
                # Two devices on one Sandbox account. Normal for a reviewer
                # testing iPad layout; a steady stream of these is sharing.
                log.info("sandbox entitlement moved to another device")
            await self._cache.set(key, json.dumps({
                "subject": subject, "device": identity, "at": int(time.time()),
            }), ttl, required=True)
        except CacheUnavailable as exc:
            raise EntitlementsUnavailable(str(exc)) from exc

    async def _holds_sandbox_claim(self, subject: str, ent: Entitlement) -> bool:
        """Whether `subject` may still use the bounded entitlement it cached.

        No, once SANDBOX_ENTITLEMENTS is `off`, once another device has taken
        the transaction over, and once a Sandbox refund has dropped the claim.
        Checked on every read of a bounded entry, which costs one cache read
        for testers and reviewers only, and is what lets all three take effect
        at the next request rather than when the entry lapses.

        An unreachable store raises `EntitlementsUnavailable`, like every
        required read in `current()`, and `require_auth` then falls back to the
        tier in the caller's token. That fallback would have been the gap: a
        token minted while this subject held the claim says "pro" for its
        whole hour. So a token minted from a bounded entitlement is marked
        (`auth._mint`) and the fallback reads it as free. Closed at the sync
        and on the request path alike.
        """
        if SANDBOX_ENTITLEMENTS != SANDBOX_BOUNDED:
            return False
        otid = ent.original_transaction_id
        if not otid:
            return False
        try:
            raw = await self._cache.get(self._sandbox_key(otid), required=True)
        except CacheUnavailable as exc:
            raise EntitlementsUnavailable(str(exc)) from exc
        except Exception as exc:
            # Closed, unlike the tombstone read: this is the bound itself, and
            # a subject that cannot show it holds the claim does not.
            log.warning("sandbox claim read failed: %s", exc)
            return False
        claim = self._decode_claim(raw)
        return claim is not None and claim.get("subject") == subject

    async def _store_proof(self, subject: str, ent: Entitlement, jws_value: str) -> None:
        """Keep the signed transaction so `current()` can re-derive this later.

        The entitlement entry above is deliberately short-lived, and only the
        client can refresh it: it POSTs /auth/entitlement from
        `refreshSubscriptionStatus()`, which runs at cold launch, purchase,
        restore and `Transaction.updates`, with no foreground hook. Every lapse
        therefore used to drop a paying subscriber onto the free quota until
        they next relaunched. Holding the proof lets the server rebuild the
        entry on its own.

        What is stored is Apple's *signed* transaction, not the entitlement
        derived from it, so the cache never becomes the authority on who is
        Pro: a tampered or truncated proof fails verification on the way back
        out rather than granting anything.
        """
        ttl = ENTITLEMENT_PROOF_TTL
        if ent.expires_at:
            # Worthless past the subscription it proves, and `is_active` would
            # reject it anyway. Matches the device binding's horizon.
            ttl = max(3600, ent.expires_at + EXPIRY_GRACE_SECONDS - int(time.time()))
        await self._cache.set(self._proof_key(subject), jws_value, ttl, required=True)

    @staticmethod
    def _decode_bindings(raw: str | None) -> dict[str, int]:
        """`{subject: last_seen}`, tolerating the original list-of-subjects form.

        Records written before last-seen tracking are bare JSON lists. They are
        read as "seen just now" rather than discarded: treating them as ancient
        would evict every real device the first time an install re-records.
        """
        if not raw:
            return {}
        try:
            decoded = json.loads(raw)
        except Exception:
            return {}
        now = int(time.time())
        if isinstance(decoded, list):
            return {str(s): now for s in decoded}
        if isinstance(decoded, dict):
            return {str(s): int(t) for s, t in decoded.items()
                    if isinstance(t, (int, float))}
        return {}

    async def _bind_device(self, subject: str, ent: Entitlement,
                           device_id: str | None = None) -> None:
        """Associate this device with the subscription, bounding how many share it.

        The signed transaction reaches the client in plaintext, so one payer can
        hand it to arbitrarily many installs. Each install attests under its own
        App Attest key, so without this every recipient becomes Pro.

        **This bounds concurrently-bound devices; it does not refuse anyone.**
        It used to refuse, and that was a lockout with no way out: an App Attest
        key is per *install*, not per device, so reinstalling minted a new
        subject and consumed another slot while the old one sat there for 400
        days. Six reinstalls on one phone exhausted the subscription, every
        later `/auth/entitlement` answered 409, the client swallowed it, and a
        paying subscriber silently got the free tier's one scan a day.

        The identity bound is `device_id` when the client sends one — a
        Keychain-backed value that outlives app deletion, from iOS 1.3.4 — and
        falls back to `subject` for older clients. With a stable identity a
        reinstall lands on the slot it already holds, so the record counts
        phones, and eviction churn means what it looks like: more phones than
        the cap on one subscription. Under subjects alone it could not be told
        apart from one phone reinstalled repeatedly.

        Eviction is still the least-recently-seen binding rather than a refusal.
        Even with a stable id, refusing means a seventh device — or a phone
        whose Keychain was wiped — locks a payer out, and locking out a payer
        remains far the worse failure: they have paid, and support cannot fix it
        without deleting the record by hand. What a genuinely shared
        subscription gets instead is a visible signal: steady churn, reported.

        A cache failure here is not fatal: refusing a legitimate paying customer
        because Redis blinked is a worse outcome than briefly permitting an extra
        device. The cap is anti-abuse, not an authorisation boundary.
        """
        identity = device_id or subject
        if device_id and _is_legacy_subject(device_id):
            # A device id shaped like an attest subject reads as a pre-1.3.4
            # ghost at the eviction below, and silences the sharing alert on
            # the one eviction it exists to report. Measured against the real
            # function with the cap at 6 and 20 sharers: 14 evictions and 14
            # alerts with UUID ids, 14 evictions and *zero* alerts when the
            # same 20 ids are 64-char lowercase hex. The shape of the id is
            # the client's to choose; this prefix is not, because the wire
            # pattern `^[A-Za-z0-9._-]+$` admits no colon.
            identity = f"dev:{device_id}"
        key = self._device_key(ent.original_transaction_id or "")
        try:
            # `required`, or this branch cannot run: a plain `get` on a failing
            # Redis falls back to memory and returns None instead of raising,
            # and the write below then replaced every other device's binding
            # with this one — resetting the cap and the sharing signal.
            bindings = self._decode_bindings(
                await self._cache.get(key, required=True))
        except Exception as exc:
            log.warning("device binding read failed, allowing: %s", exc)
            return

        now = int(time.time())
        # Drop what has gone quiet for a month: almost always a deleted install
        # whose key will never be presented again.
        bindings = {s: t for s, t in bindings.items()
                    if now - t < DEVICE_BINDING_IDLE_SECONDS}

        # `> 0` because this is a *detection* threshold and 0 means "do not
        # detect" — the same reading `SAFETY_BLOCKS_BEFORE_PAUSE <= 0` gets in
        # main.py, and the one `.env.example` invites: "a *detection*
        # threshold, not an authorisation boundary". Without it, an operator
        # who set 0 to turn the sharing alert off broke every purchase
        # instead: `len({}) >= 0` is true on a first-ever binding, so
        # `min({})` raised ValueError, which is outside both try blocks here
        # and outside the `EntitlementError` the endpoint catches — a 500 on
        # /auth/entitlement for every subscriber, with no entitlement recorded
        # and no proof stored, on every retry until the variable changed back.
        #
        # Clamping the constant to `max(1, …)` instead — which is what the
        # audit entry proposed — would read an operator's "stop detecting" as
        # the tightest cap the system can express, evicting on every second
        # device. That is further from the intent than the crash was.
        if (self._max_devices > 0
                and identity not in bindings
                and len(bindings) >= self._max_devices):
            evicted = min(bindings, key=lambda s: bindings[s])
            idle_seconds = now - bindings.pop(evicted)
            # Worth seeing: on a genuinely shared subscription this is steady
            # churn, which is the signal the cap exists to surface. A short idle
            # time means the evicted device is still in use — real sharing —
            # while a long one is just a device that was replaced.
            #
            # `devices` is the count *after* the eviction plus the one about to
            # be written, which is the number actually holding the
            # subscription. It used to be `self._max_devices` — the same value
            # as `max` on every line ever emitted — so the one figure that
            # distinguishes a household at the limit from twenty strangers
            # churning through it was never recorded.
            log.info("device binding evicted to make room", extra={
                "devices": len(bindings) + 1, "max": self._max_devices,
                "idle_seconds": idle_seconds})
            # Only a *device* being pushed out is a sharing signal. A record
            # written before iOS 1.3.4 holds one per-install attest subject
            # per reinstall — six of them for one phone that was reinstalled
            # six times — and the first launch with a stable device id
            # evicts one of those ghosts. That is the migration doing its
            # job, not a seventh phone, and reporting it as sharing would
            # teach the operator to ignore the alert that matters.
            if not _is_legacy_subject(evicted):
                notify.subscription_over_cap(
                    ent.original_transaction_id or "", ent.product_id,
                    idle_seconds=idle_seconds, max_devices=self._max_devices)

        # Rewritten on every record, so a device in active use keeps its slot
        # and only genuinely dormant ones age out.
        bindings[identity] = now

        # TTL tracks the subscription, not the short entitlement cache, so the
        # cap survives far longer than one 15-minute entitlement window.
        ttl = DEVICE_BINDING_TTL
        if ent.expires_at:
            ttl = max(3600, ent.expires_at + EXPIRY_GRACE_SECONDS - int(time.time()))
        try:
            await self._cache.set(key, json.dumps(bindings, sort_keys=True), ttl)
        except Exception as exc:
            log.warning("device binding write failed: %s", exc)

    async def current(self, subject: str) -> Entitlement:
        """Best-known entitlement for a subject; defaults to free.

        A miss falls through to the stored proof rather than straight to FREE,
        which costs a second cache read on the free path and buys a subscriber
        their Pro access back without a cold launch.

        Raises `EntitlementsUnavailable` when the durable cache is unreachable.
        This read used to be unqualified, so `ResilientCache` returned `None`
        for an outage exactly as it does for a genuine miss — and every Pro
        subscriber silently read as free for the duration, with `/listing`
        402ing people who had paid. "No record" and "no answer" are different
        facts and the caller has to be able to tell them apart.
        """
        try:
            raw = await self._cache.get(self._key(subject), required=True)
        except CacheUnavailable as exc:
            raise EntitlementsUnavailable(str(exc)) from exc
        if raw:
            try:
                ent = Entitlement.from_json(raw)
            except Exception:
                ent = None
            if ent is not None and ent.is_active:
                if not is_bounded(ent):
                    return ent
                if await self._holds_sandbox_claim(subject, ent):
                    return ent
                # Displaced, refunded or switched off. Whatever else this
                # subject holds — a real subscription's proof — is found the
                # ordinary way; a bounded entitlement has no proof to find.
        return await self._rederive(subject)

    async def _rederive(self, subject: str) -> Entitlement:
        """Rebuild an entitlement from the stored proof, re-verifying it.

        This is the difference between a lapsed cache entry costing a
        subscriber their Pro access until the next cold launch, and costing
        them one signature check. FREE when there is no proof, when it no
        longer verifies, or when the subscription it proves has ended.
        """
        try:
            jws_value = await self._cache.get(self._proof_key(subject), required=True)
        except CacheUnavailable as exc:
            raise EntitlementsUnavailable(str(exc)) from exc
        except Exception as exc:
            log.warning("entitlement proof read failed: %s", exc)
            return FREE
        if not jws_value:
            return FREE

        try:
            # Never `allow_bounded_sandbox`: a bounded entitlement is not
            # re-derived, by design, and a Sandbox proof left over from a
            # deployment that trusted Sandbox fully must not become one.
            ent = verify_signed_transaction(jws_value, self._bundle_id, self._allowed)
        except EntitlementError as exc:
            # Covers a tampered proof, but also an operator narrowing
            # ALLOWED_STOREKIT_ENVIRONMENTS or the product list under a proof
            # that predates the change: re-verification applies today's rules.
            log.warning("stored entitlement proof no longer verifies: %s", exc)
            return FREE
        if not ent.is_active:
            graced = await self._graced(jws_value)
            if graced is None:
                return FREE
            ent = graced

        revoked = await self._is_revoked(ent)
        if revoked:
            # The loop this breaks: the 24h Pro entry lapses, `current()` falls
            # through to here, the pre-refund JWS re-verifies and still reads
            # active because a refund does not move `expiresDate`, and Pro is
            # re-cached for another 24h. Forever, with no client involvement.
            log.info("entitlement proof discarded: Apple revoked it",
                     extra={"product_id": ent.product_id})
            try:
                await self._cache.delete(self._proof_key(subject))
            except Exception as exc:
                log.warning("could not delete a revoked proof: %s", exc)
            return FREE

        if revoked is None:
            # The tombstone could not be read. Pro for this request, as the
            # read's fail-open promises, but not re-cached: the next request
            # asks again rather than trusting this answer for a day.
            return ent

        # Deliberately not re-bound to the device: this subject was bound when
        # the proof was recorded, and re-binding on every cache miss would churn
        # the last-seen timestamps from the scan path rather than from the
        # entitlement sync that actually represents an install checking in.
        try:
            await self._cache.set(
                self._key(subject), ent.to_json(), self._cache_ttl(ent))
        except Exception as exc:
            log.warning("entitlement re-cache failed: %s", exc)

        log.info("entitlement re-derived from stored proof",
                 extra={"tier": ent.tier, "product_id": ent.product_id})
        return ent

    async def clear(self, subject: str, *, required: bool = False) -> None:
        """`required` raises when the store cannot take the delete, rather
        than deleting from one process's memory and reporting success."""
        kwargs = {"required": True} if required else {}
        await self._cache.delete(self._key(subject), **kwargs)
        # The proof too, or `current()` re-derives Pro straight back and this
        # stops being a revocation.
        await self._cache.delete(self._proof_key(subject), **kwargs)


# ── The operator's view of a tombstone ───────────────────────────────────────
#
# Module functions over the shared cache rather than service methods, because
# the caller is `notify`, which holds that cache and must not import `auth`
# to reach the service instance.

async def read_revocation(cache, original_transaction_id: str) -> dict | None:
    """The tombstone `revoke` stored for a subscription, or None.

    `{"revoked_at": …, "expires_at": …}` — {} when present but unreadable,
    which `_is_revoked` still treats as a revocation. Raises when the store
    cannot answer: "no tombstone" and "could not look" must not read alike.
    """
    raw = await cache.get(
        EntitlementService._revoked_key(original_transaction_id), required=True)
    if not raw:
        return None
    try:
        tombstone = json.loads(raw)
    except Exception:
        return {}
    return tombstone if isinstance(tombstone, dict) else {}


async def clear_revocation(cache, original_transaction_id: str) -> None:
    """Delete a tombstone outright, whatever term it names.

    The operator's lift from `/sub`, which calls this only once Apple's live
    status no longer shows the subscription refunded.
    """
    await cache.delete(
        EntitlementService._revoked_key(original_transaction_id), required=True)
    log.warning("refund tombstone cleared by the operator")


# ── Billing Grace Period ─────────────────────────────────────────────────────
#
# Turned on in App Store Connect (16 days, all renewals, including a trial's
# first charge). Apple says a subscription is in grace in the renewal info of
# a DID_FAIL_TO_RENEW with subtype GRACE_PERIOD, and nowhere a client can
# present: the transaction keeps its old, past expiry. So the grace is kept
# here, per subscription, and the access path consults it only for an expired
# transaction (`EntitlementService._graced`).

def _grace_key(ent: Entitlement) -> str:
    # Sandbox scoped apart, as the refund tombstone is: a tester must not be
    # able to put a paying customer's id into grace.
    otid = ent.original_transaction_id or ""
    if ent.environment == SANDBOX_ENVIRONMENT:
        return f"entgrace:sandbox:{otid}"
    return f"entgrace:{otid}"


async def record_grace(cache, ent: Entitlement, until: int) -> bool:
    """Remember that Apple holds `ent`'s term in Billing Grace Period until
    `until` (epoch seconds). Returns whether anything was written: nothing for
    a grace that has already ended, a bounded Sandbox entitlement, or a
    subscription without an id."""
    if not ent.original_transaction_id or ent.expires_at is None or is_bounded(ent):
        return False
    until = int(min(until, ent.expires_at + BILLING_GRACE_MAX_SECONDS))
    ttl = until - int(time.time())
    if ttl <= 0:
        return False
    await cache.set(_grace_key(ent),
                    json.dumps({"until": until, "expires_at": ent.expires_at}), ttl)
    return True


async def clear_grace(cache, ent: Entitlement) -> None:
    """The grace is over: Apple charged (the new term proves itself), or the
    subscription expired, was refunded or revoked."""
    if ent.original_transaction_id:
        await cache.delete(_grace_key(ent))
