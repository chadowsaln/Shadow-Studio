"""On-demand role coordinator: dynamic selection, DAG planning, approval gates,
output validation, and lightweight performance tracking.

Zero permanently running agents: resolves and runs specialist profiles strictly
when requested by a brief or workflow template.
"""

from __future__ import annotations

import time
from dataclasses import dataclass, field
from typing import Any, Callable, Dict, Iterable, List, Optional, Set

from ai_bridge_py.state_memory import estimate_tokens
from ai_bridge_py.team_catalog.registry import get_role, list_roles, load_workflows_catalog


@dataclass
class WorkflowStepResult:
    role_id: str
    runtime_lane: str
    status: str  # "completed" | "awaiting_approval" | "skipped" | "failed"
    tokens_est: int
    latency_ms: float
    validation_passed: bool
    gate: Optional[str] = None
    error: Optional[str] = None
    output: Optional[Dict[str, Any]] = None


@dataclass
class WorkflowRunReport:
    workflow_id: str
    completed_roles: List[str] = field(default_factory=list)
    paused_at_gate: Optional[str] = None
    failed_role: Optional[str] = None
    total_tokens: int = 0
    steps: List[WorkflowStepResult] = field(default_factory=list)


_KEYWORD_ROLE_HINTS: Dict[str, List[str]] = {
    "ad": ["creative_director", "marketing_manager", "copywriter", "ads_specialist", "video_editor", "social_media_manager"],
    "commercial": ["creative_director", "marketing_manager", "scriptwriter", "storyboard_artist", "director", "video_editor", "colorist", "sound_designer"],
    "film": ["producer", "scriptwriter", "director", "dop", "video_editor", "vfx_artist", "colorist", "composer", "distribution_manager"],
    "short": ["content_strategist", "video_editor", "ai_video_editor", "subtitler", "thumbnail_designer", "social_media_manager"],
    "social": ["content_strategist", "copywriter", "content_creator", "graphic_designer", "thumbnail_designer", "social_media_manager", "marketing_analyst"],
    "brand": ["creative_director", "brand_designer", "graphic_designer", "ui_ux_designer"],
    "audio": ["sound_designer", "audio_engineer", "foley_artist", "composer", "music_supervisor"],
    "sfx": ["sound_designer", "foley_artist", "audio_engineer"],
    "vfx": ["vfx_supervisor", "vfx_artist", "3d_artist", "colorist"],
    "3d": ["3d_artist", "vfx_artist", "motion_graphics_designer"],
    "ai": ["ai_video_creator", "ai_image_creator", "ai_workflow_engineer", "prompt_engineer", "ai_agent_developer"],
    "seo": ["seo_specialist", "copywriter", "content_strategist"],
}


def select_roles_for_brief(
    brief_text: str,
    max_roles: int = 8,
) -> List[str]:
    """Dynamically pick a focused subset of specialist role IDs for a brief."""
    lower = brief_text.lower()
    selected: List[str] = []
    seen: Set[str] = set()

    for keyword, roles in _KEYWORD_ROLE_HINTS.items():
        if keyword in lower:
            for rid in roles:
                if rid not in seen:
                    seen.add(rid)
                    selected.append(rid)

    if not selected:
        # Safe minimal default: coordinator + editor + sound + marketing
        selected = ["project_manager", "video_editor", "sound_designer", "marketing_manager"]

    return selected[: max(1, max_roles)]


def build_execution_plan(workflow_id: str) -> List[Dict[str, Any]]:
    """Topologically order a workflow template's steps and reject dependency cycles."""
    workflows = load_workflows_catalog()["workflows"]
    if workflow_id not in workflows:
        raise KeyError(f"Unknown workflow_id: {workflow_id}")

    raw_steps = workflows[workflow_id]["steps"]
    # Validate every role exists in the catalog
    for step in raw_steps:
        get_role(step["role_id"])

    # Assign unique step keys because a role (e.g. marketing_analyst) can run twice (pre & post)
    indexed = [(f"{i}:{s['role_id']}", s) for i, s in enumerate(raw_steps)]
    latest_key_for_role: Dict[str, str] = {}
    deps_by_key: Dict[str, List[str]] = {}
    step_by_key: Dict[str, Dict[str, Any]] = {}

    for key, step in indexed:
        step_by_key[key] = step
        deps = [latest_key_for_role[d] for d in step.get("depends_on", []) if d in latest_key_for_role]
        deps_by_key[key] = deps
        latest_key_for_role[step["role_id"]] = key

    ordered: List[Dict[str, Any]] = []
    visiting: Set[str] = set()
    visited: Set[str] = set()

    def visit(key: str) -> None:
        if key in visited:
            return
        if key in visiting:
            raise ValueError(f"Cycle detected in workflow '{workflow_id}' at {key}")
        visiting.add(key)
        for dep in deps_by_key[key]:
            visit(dep)
        visiting.remove(key)
        visited.add(key)
        ordered.append(step_by_key[key])

    for key, _ in indexed:
        visit(key)

    return ordered


def validate_role_output(
    role_id: str,
    output: Dict[str, Any],
    max_tokens: int = 1000,
) -> tuple[bool, int, Optional[str]]:
    """Verify output stays within token budget and carries role_id + summary."""
    tokens = estimate_tokens(output)
    if tokens > max_tokens:
        return False, tokens, f"{role_id} output exceeded {max_tokens}-token budget ({tokens})"
    if output.get("role_id") != role_id:
        return False, tokens, f"output role_id mismatch for {role_id}"
    if not isinstance(output.get("summary"), str) or not output["summary"].strip():
        return False, tokens, f"{role_id} output missing non-empty 'summary'"
    return True, tokens, None


def execute_workflow_plan(
    workflow_id: str,
    approved_gates: Optional[Iterable[str]] = None,
    handler: Optional[Callable[[Dict[str, Any], Dict[str, Any]], Dict[str, Any]]] = None,
) -> WorkflowRunReport:
    """Execute a workflow DAG with human-approval checkpoints and validation.

    If `handler` is omitted, produces deterministic lightweight summary records
    without calling external LLMs or mutating the timeline.
    """
    approved = set(approved_gates or [])
    steps = build_execution_plan(workflow_id)
    report = WorkflowRunReport(workflow_id=workflow_id)
    shared_context: Dict[str, Any] = {"workflow_id": workflow_id, "outputs": []}

    for step in steps:
        rid = step["role_id"]
        role = get_role(rid)
        gate_name = step.get("gate")

        if step.get("approval_required") and gate_name and gate_name not in approved:
            report.paused_at_gate = gate_name
            report.steps.append(
                WorkflowStepResult(
                    role_id=rid,
                    runtime_lane=role["runtime_lane"],
                    status="awaiting_approval",
                    tokens_est=0,
                    latency_ms=0.0,
                    validation_passed=True,
                    gate=gate_name,
                )
            )
            return report

        started = time.perf_counter()
        try:
            if handler is not None:
                output = handler(role, shared_context)
            else:
                output = {
                    "role_id": rid,
                    "department": role["department"],
                    "runtime_lane": role["runtime_lane"],
                    "summary": f"{role['role_name']} completed step ({', '.join(role['reused_skills']) or 'coordination'})",
                }
            elapsed_ms = (time.perf_counter() - started) * 1000.0
            ok, tokens, err = validate_role_output(rid, output)
            if not ok:
                report.failed_role = rid
                report.steps.append(
                    WorkflowStepResult(
                        role_id=rid,
                        runtime_lane=role["runtime_lane"],
                        status="failed",
                        tokens_est=tokens,
                        latency_ms=round(elapsed_ms, 3),
                        validation_passed=False,
                        error=err,
                        output=output,
                    )
                )
                return report

            shared_context["outputs"].append(output)
            report.completed_roles.append(rid)
            report.total_tokens += tokens
            report.steps.append(
                WorkflowStepResult(
                    role_id=rid,
                    runtime_lane=role["runtime_lane"],
                    status="completed",
                    tokens_est=tokens,
                    latency_ms=round(elapsed_ms, 3),
                    validation_passed=True,
                    gate=gate_name,
                    output=output,
                )
            )
        except Exception as exc:  # pragma: no cover - defensive runtime isolation
            elapsed_ms = (time.perf_counter() - started) * 1000.0
            report.failed_role = rid
            report.steps.append(
                WorkflowStepResult(
                    role_id=rid,
                    runtime_lane=role["runtime_lane"],
                    status="failed",
                    tokens_est=0,
                    latency_ms=round(elapsed_ms, 3),
                    validation_passed=False,
                    error=str(exc),
                )
            )
            return report

    return report


def summarize_departments() -> Dict[str, int]:
    counts: Dict[str, int] = {}
    for role in list_roles():
        dept = role["department"]
        counts[dept] = counts.get(dept, 0) + 1
    return counts
