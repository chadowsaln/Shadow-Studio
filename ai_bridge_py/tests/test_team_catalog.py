"""Verification suite for the additive 56-role Media Production & Marketing catalog."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from ai_bridge_py.agents.orchestrator import (
    list_micro_skills,
    list_specialist_roles,
    load_specialist_profile,
    run_multi_agent_pipeline,
)
from ai_bridge_py.team_catalog import (
    VALID_DEPARTMENTS,
    build_execution_plan,
    execute_workflow_plan,
    get_role,
    resolve_role_tools,
    select_roles_for_brief,
    validate_catalog,
    validate_role_output,
)


class TeamCatalogTests(unittest.TestCase):
    def test_catalog_has_56_unique_valid_roles_across_6_departments(self) -> None:
        report = validate_catalog()
        self.assertTrue(report["valid"], report["errors"])
        self.assertEqual(report["role_count"], 56)
        self.assertEqual(set(report["department_counts"].keys()), set(VALID_DEPARTMENTS))
        self.assertEqual(sum(report["department_counts"].values()), 56)
        self.assertEqual(len(list_specialist_roles()), 56)

    def test_orchestrator_helpers_and_existing_pipeline_still_work(self) -> None:
        self.assertGreaterEqual(len(list_micro_skills()), 16)
        editor = load_specialist_profile("video_editor")
        self.assertEqual(editor["runtime_lane"], "designer")
        self.assertEqual(editor["department"], "Post-Production")

        with tempfile.TemporaryDirectory() as tmp:
            res = run_multi_agent_pipeline("KADR 30s launch reel", Path(tmp) / "mem.sqlite3")
            self.assertEqual(res["resume_cursor"], "audio_synced")
            self.assertLessEqual(res["max_patch_tokens"], 1000)

    def test_tool_resolution_marks_local_repo_and_optional_tools_honestly(self) -> None:
        tools = {t["tool"]: t["status"] for t in resolve_role_tools("video_editor")}
        self.assertEqual(tools["FFmpeg"], "available_locally")
        self.assertEqual(tools["KADR Core Timeline"], "integrated_in_repo")
        self.assertEqual(tools["DaVinci Resolve"], "optional_external")

    def test_dynamic_selection_returns_focused_subset_not_all_56(self) -> None:
        chosen = select_roles_for_brief("Short social ad with SFX and AI video B-roll", max_roles=6)
        self.assertGreaterEqual(len(chosen), 3)
        self.assertLessEqual(len(chosen), 6)
        for rid in chosen:
            get_role(rid)

    def test_workflows_topologically_sort_and_pause_at_human_approval_gates(self) -> None:
        for wf_id in ("commercial_ad", "short_film", "social_campaign"):
            plan = build_execution_plan(wf_id)
            self.assertGreater(len(plan), 5)

        paused = execute_workflow_plan("commercial_ad")
        self.assertEqual(paused.paused_at_gate, "Concept approval")
        self.assertEqual(len(paused.completed_roles), 0)

        full = execute_workflow_plan(
            "commercial_ad",
            approved_gates=[
                "Concept approval",
                "Treatment approval",
                "QA & final master approval",
                "Publish confirmation",
            ],
        )
        self.assertIsNone(full.paused_at_gate)
        self.assertIsNone(full.failed_role)
        self.assertEqual(len(full.completed_roles), len(build_execution_plan("commercial_ad")))
        self.assertGreater(full.total_tokens, 0)

    def test_output_validation_rejects_oversized_or_mismatched_payloads(self) -> None:
        ok, _, err = validate_role_output("colorist", {"role_id": "colorist", "summary": "Balanced Rec.709"})
        self.assertTrue(ok)
        self.assertIsNone(err)

        bad_id, _, _ = validate_role_output("colorist", {"role_id": "editor", "summary": "Wrong"})
        self.assertFalse(bad_id)

        too_big, _, _ = validate_role_output("colorist", {"role_id": "colorist", "summary": "x" * 5000})
        self.assertFalse(too_big)


if __name__ == "__main__":
    unittest.main()
