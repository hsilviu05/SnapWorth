""""Could also be" (1.11): up to two alternative identifications, asked for
after everything else in a photo scan's prompt, held to the addendum's rules
on the way out, and served on every tier."""

from __future__ import annotations

import os
import sys
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from scan import prompts, valuation  # noqa: E402
from tests.test_ai_pipeline import V2_PAYLOAD, _scan_with  # noqa: E402
from tests.test_identity_correction import scan_request  # noqa: E402

PROBABLE = V2_PAYLOAD | {
    "item_name": "Seiko 5 SNK807 automatic watch",
    "brand": "Seiko",
    "identification_certainty": "probable",
}


def parse(**extra) -> valuation.Valuation:
    return valuation.normalise(PROBABLE | extra)


class TestThePrompt:
    def test_asked_for_last_on_a_photo_scan(self):
        result, calls = scan_request(identity=None, device="alt-plain")
        assert result.status_code == 200
        prompt = calls[0].args[0][0]
        assert prompt.endswith(prompts.ALTERNATIVES_ADDENDUM)

    def test_the_prompt_body_before_it_is_unchanged(self):
        # The eval baselines are measured against the bodies; the addendum
        # only ever follows them.
        body, _ = prompts.get_prompt("v2")
        assert prompts.with_alternatives(body).startswith(body)

    def test_not_asked_once_the_person_has_corrected_the_item(self):
        _, calls = scan_request(identity="Seiko 5 SNK809", device="alt-corrected")
        assert prompts.ALTERNATIVES_ADDENDUM not in calls[0].args[0][0]

    def test_the_switch_turns_it_off(self):
        with patch("main.SCAN_ALTERNATIVES", False):
            _, calls = scan_request(identity=None, device="alt-off")
        assert prompts.ALTERNATIVES_ADDENDUM not in calls[0].args[0][0]

    def test_asks_neutrally_and_allows_none(self):
        text = prompts.ALTERNATIVES_ADDENDUM
        assert "An empty list is a correct answer" in text
        assert "changes nothing above it" in text


class TestHeldToTheRules:
    def test_two_at_most_in_order(self):
        val = parse(alternative_identities=["Seiko 5 SNK809", "Seiko 5 SNK803", "Orient Bambino"])
        assert val.alternative_identities == ["Seiko 5 SNK809", "Seiko 5 SNK803"]

    def test_none_when_the_model_was_certain(self):
        val = parse(identification_certainty="certain",
                    alternative_identities=["Seiko 5 SNK809"])
        assert val.alternative_identities == []

    def test_its_own_answer_and_repeats_are_dropped(self):
        val = parse(alternative_identities=[
            "seiko 5 snk807 automatic watch", "Seiko 5 SNK809", "SEIKO 5 SNK809",
            "Orient Bambino"])
        assert val.alternative_identities == ["Seiko 5 SNK809", "Orient Bambino"]

    def test_absent_or_malformed_is_empty(self):
        assert parse().alternative_identities == []
        assert parse(alternative_identities=None).alternative_identities == []
        assert parse(alternative_identities=[None, 3, ""]).alternative_identities == ["3"]

    def test_a_bare_string_is_one_entry(self):
        assert parse(alternative_identities="Seiko 5 SNK809").alternative_identities == [
            "Seiko 5 SNK809"]

    def test_entries_are_sanitised_and_bounded(self):
        val = parse(alternative_identities=["Seiko\u200b 5 SNK809 " + "x" * 400])
        (only,) = val.alternative_identities
        assert "\u200b" not in only
        assert len(only) <= valuation.MAX_LIST_ENTRY


class TestServed:
    def test_free_users_see_them(self):
        body = _scan_with(PROBABLE | {"alternative_identities": ["Seiko 5 SNK809"]}).json()
        assert body["alternative_identities"] == ["Seiko 5 SNK809"]

    def test_pro_users_see_them(self):
        body = _scan_with(PROBABLE | {"alternative_identities": ["Seiko 5 SNK809"]},
                          pro=True).json()
        assert body["alternative_identities"] == ["Seiko 5 SNK809"]

    def test_empty_when_the_model_sends_none(self):
        assert _scan_with(V2_PAYLOAD).json()["alternative_identities"] == []
