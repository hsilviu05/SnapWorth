"""The paywall after the first result (`/lever after_first_result`, 1.12.1).

Off until set, two taps to change, only 1.12.1+ builds are sent anything,
and under a split each device keeps one arm.
"""

from __future__ import annotations

import asyncio
import os
import sys

import pytest
import pytest_asyncio

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from ops import levers  # noqa: E402
from ops import notify  # noqa: E402
from ops import opsstats  # noqa: E402
from core.cache import InMemoryCache, ResilientCache  # noqa: E402

BUILD = levers.AFTER_FIRST_RESULT_MIN_BUILD
SUBJECT = "s" * 64


@pytest.fixture
def cache() -> ResilientCache:
    return ResilientCache(None, InMemoryCache())


@pytest_asyncio.fixture
async def configured(cache, monkeypatch):
    monkeypatch.delenv("TELEGRAM_BOT_TOKEN", raising=False)
    monkeypatch.delenv("TELEGRAM_CHAT_ID", raising=False)
    notify.configure(cache)
    yield cache
    await notify.aclose()


async def lever(value: str, confirm: bool = True):
    rest = f"after_first_result {value}" + (" yes" if confirm else "")
    return await levers.lever_command("after_first_result", rest)


class TestArms:
    def test_an_arm_is_stable_and_the_split_is_even(self):
        arms = [levers.after_first_result_arm("20261227", f"{i:064x}") for i in range(2000)]
        assert arms == [levers.after_first_result_arm("20261227", f"{i:064x}")
                        for i in range(2000)]
        assert set(arms) == {"treatment", "control"}
        assert 900 < arms.count("treatment") < 1100

    def test_a_new_split_reshuffles(self):
        subjects = [f"{i:064x}" for i in range(200)]
        a = [levers.after_first_result_arm("20261227", s) for s in subjects]
        b = [levers.after_first_result_arm("20270110", s) for s in subjects]
        assert a != b


class TestLever:
    @pytest.mark.asyncio
    async def test_it_is_off_until_set(self, configured):
        assert await levers.after_first_result_paywall(SUBJECT, BUILD) is None
        text, _ = await levers.lever_command("after_first_result", "after_first_result")
        assert "Now: <b>off</b>" in text

    @pytest.mark.asyncio
    async def test_the_first_tap_only_asks(self, configured):
        text, buttons = await lever("on", confirm=False)
        assert "Change the paywall after the first result?" in text
        assert buttons[0][0][1] == "lever after_first_result on yes"
        assert await levers.after_first_result_paywall(SUBJECT, BUILD) is None

    @pytest.mark.asyncio
    async def test_on_reaches_new_builds_only(self, configured):
        await lever("on")
        assert await levers.after_first_result_paywall(SUBJECT, BUILD) == "on"
        assert await levers.after_first_result_paywall(SUBJECT, BUILD - 1) is None
        assert await levers.after_first_result_paywall(SUBJECT, None) is None
        await lever("off")
        assert await levers.after_first_result_paywall(SUBJECT, BUILD) is None

    @pytest.mark.asyncio
    async def test_a_split_gives_each_device_its_arm(self, configured):
        await lever("split")
        doc = await levers.read()
        experiment = doc["after_first_result_split_id"]
        assert experiment == opsstats.day()
        seen = set()
        for i in range(40):
            subject = f"{i:064x}"
            arm = await levers.after_first_result_paywall(subject, BUILD)
            assert arm == levers.after_first_result_arm(experiment, subject)
            assert arm == await levers.after_first_result_paywall(subject, BUILD)
            seen.add(arm)
        assert seen == {"treatment", "control"}

    @pytest.mark.asyncio
    async def test_changes_are_recorded_apart_from_the_other_levers(self, configured):
        await lever("split")
        await lever("off")
        doc = await levers.read()
        assert [c[1:] for c in doc["after_first_result_changes"]] == [
            [None, "split"], ["split", None]]
        assert "changes" not in doc and "plan_changes" not in doc
        assert "paywall_default_plan" not in doc

    @pytest.mark.asyncio
    async def test_an_unknown_stored_value_is_off(self, configured, cache):
        import json
        await cache.set(levers.LEVERS_KEY, json.dumps({"after_first_result_paywall": "always"}))
        assert await levers.after_first_result_paywall(SUBJECT, BUILD) is None

    @pytest.mark.asyncio
    async def test_starting_it_warns_about_a_running_plan_split(self, configured):
        await levers.lever_command("plan", "plan split yes")
        text, _ = await lever("split", confirm=False)
        assert "the paywall plan A/B test is running" in text

    @pytest.mark.asyncio
    async def test_a_plan_split_warns_about_it(self, configured):
        await lever("on")
        text, _ = await levers.lever_command("plan", "plan split")
        assert "the paywall after the first result is on" in text


class TestToken:
    def test_off_leaves_the_field_off_the_wire(self, monkeypatch):
        from security import auth
        from tests.test_auth import build_deps

        async def off(subject=None, build=None):
            return None
        monkeypatch.setattr(levers, "after_first_result_paywall", off)
        build_deps(enforce=True)
        try:
            response = asyncio.run(auth._issue_token("subj", None, BUILD))
        finally:
            build_deps()
        assert "after_first_result_paywall" not in response.model_dump(exclude_none=True)

    def test_an_arm_is_sent(self, monkeypatch):
        from security import auth
        from tests.test_auth import build_deps

        async def treatment(subject=None, build=None):
            return "treatment"
        monkeypatch.setattr(levers, "after_first_result_paywall", treatment)
        build_deps(enforce=True)
        try:
            response = asyncio.run(auth._issue_token("subj", None, BUILD))
        finally:
            build_deps()
        assert response.after_first_result_paywall == "treatment"


def test_its_trigger_is_counted():
    assert "after_first_result" in opsstats.PAYWALL_TRIGGERS
