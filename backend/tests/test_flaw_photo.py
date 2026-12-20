"""A close-up of a flaw beside the item photo (1.9.2): accepted, Pro-only,
never load-bearing, and sent after the label when both come."""

from __future__ import annotations

import base64
import io
import json
import os
import sys
from unittest.mock import AsyncMock, MagicMock, patch

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from scan import prompts  # noqa: E402
from main import app  # noqa: E402
from tests.test_main import MOCK_RESPONSE_JSON, padded_image_bytes  # noqa: E402

client = TestClient(app)

ITEM = padded_image_bytes("JPEG", 2048)
TAG = padded_image_bytes("JPEG", 1024)
FLAW = padded_image_bytes("JPEG", 1536)


def scan_request(*, tag: bytes | None = None, flaws: bytes | None = None,
                 reread: str | None = None, device: str, pro: bool = True):
    files = {"file": ("scan.jpg", io.BytesIO(ITEM), "image/jpeg")}
    if tag is not None:
        files["tag"] = ("tag.jpg", io.BytesIO(tag), "image/jpeg")
    if flaws is not None:
        files["flaws"] = ("flaws.jpg", io.BytesIO(flaws), "image/jpeg")
    data = {"reread": reread} if reread is not None else None

    response = MagicMock()
    response.text = json.dumps(MOCK_RESPONSE_JSON)
    with patch("main._model") as model, \
         patch("security.auth.Principal.is_pro", property(lambda self: pro)):
        model.generate_content_async = AsyncMock(return_value=response)
        result = client.post("/scan", files=files, data=data, headers={"x-device-id": device})
        calls = model.generate_content_async.await_args_list
    return result, calls


def images_sent(calls) -> list[bytes]:
    return [base64.standard_b64decode(part["data"]) for part in calls[0].args[0][1:]]


class TestFlawPhotoReachesTheModel:
    def test_item_then_flaw_with_its_addendum(self):
        result, calls = scan_request(flaws=FLAW, device="flaw-two")
        assert result.status_code == 200
        assert images_sent(calls) == [ITEM, FLAW]
        assert calls[0].args[0][0].endswith(
            prompts.FLAWS_PHOTO_ADDENDUM + prompts.ALTERNATIVES_ADDENDUM)

    def test_item_then_tag_then_flaw_when_both_come(self):
        result, calls = scan_request(tag=TAG, flaws=FLAW, device="flaw-three")
        assert result.status_code == 200
        assert images_sent(calls) == [ITEM, TAG, FLAW], "the order the addendum names"
        assert calls[0].args[0][0].endswith(
            prompts.TAG_AND_FLAWS_PHOTO_ADDENDUM + prompts.ALTERNATIVES_ADDENDUM)

    def test_one_model_call_for_three_photos(self):
        _, calls = scan_request(tag=TAG, flaws=FLAW, device="flaw-cost")
        assert len(calls) == 1


class TestFlawPhotoIsNeverLoadBearing:
    def test_a_corrupt_flaw_is_dropped_and_the_scan_still_answers(self):
        result, calls = scan_request(flaws=b"not an image", device="flaw-corrupt")
        assert result.status_code == 200
        assert images_sent(calls) == [ITEM]
        assert prompts.FLAWS_PHOTO_ADDENDUM not in calls[0].args[0][0]

    def test_a_corrupt_flaw_beside_a_good_tag_leaves_the_tag_prompt(self):
        _, calls = scan_request(tag=TAG, flaws=b"", device="flaw-empty")
        assert images_sent(calls) == [ITEM, TAG]
        assert calls[0].args[0][0].endswith(
            prompts.TAG_PHOTO_ADDENDUM + prompts.ALTERNATIVES_ADDENDUM)

    def test_free_tier_extras_are_ignored(self):
        result, calls = scan_request(tag=TAG, flaws=FLAW, pro=False, device="flaw-free")
        assert result.status_code == 200
        assert images_sent(calls) == [ITEM], "extra photos are a Pro feature"


class TestTheAddenda:
    def test_neither_extra_leaves_the_prompt_untouched(self):
        v2, _ = prompts.get_prompt("v2")
        assert prompts.with_extra_photos(v2, tag=False, flaws=False) == v2

    def test_the_tag_alone_is_byte_identical_to_the_re_read(self):
        v2, _ = prompts.get_prompt("v2")
        assert prompts.with_extra_photos(v2, tag=True, flaws=False) == prompts.with_tag_photo(v2)

    def test_the_three_photo_addendum_counts_three(self):
        assert "THREE PHOTOS ARE PROVIDED" in prompts.TAG_AND_FLAWS_PHOTO_ADDENDUM
        assert "TWO PHOTOS" not in prompts.TAG_AND_FLAWS_PHOTO_ADDENDUM
        assert "The third photo" in prompts.TAG_AND_FLAWS_PHOTO_ADDENDUM


class TestRereadIsSaidNotGuessed:
    def tallied(self, **kwargs) -> bool:
        seen: list[dict] = []
        with patch("ops.notify.scan_completed", lambda **kw: seen.append(kw)):
            scan_request(**kwargs)
        return seen[0]["reread"]

    def test_a_first_scan_with_a_tag_is_tallied(self):
        assert self.tallied(tag=TAG, reread="0", device="rr-first") is False

    def test_a_re_read_that_says_so(self):
        assert self.tallied(tag=TAG, reread="1", device="rr-said") is True

    def test_an_older_build_with_a_tag_is_still_a_re_read(self):
        assert self.tallied(tag=TAG, device="rr-old") is True

    def test_a_flaw_photo_alone_is_a_first_scan(self):
        assert self.tallied(flaws=FLAW, device="rr-flaw") is False
