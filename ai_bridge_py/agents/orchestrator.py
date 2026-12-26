"""Specialized Multi-Agent Hub (Manager, Designer, Sound, Marketing/Trends).

Each agent exchanges compact JSON patches over the shared Blackboard (<1K tokens)
and loads only the specific micro-skill required for its step.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any, Dict, List

from ai_bridge_py.state_memory import Blackboard, StateMemoryStore, estimate_tokens


SKILLS_DIR = Path(__file__).resolve().parent.parent / "design_skills"


def list_micro_skills() -> List[str]:
    """Return sorted skill names (without .json) available in design_skills/."""
    if not SKILLS_DIR.exists():
        return []
    return sorted(p.stem for p in SKILLS_DIR.glob("*.json") if p.is_file())


def list_specialist_roles(department: str | None = None) -> List[Dict[str, Any]]:
    """Lazy-load specialist role profiles from team_catalog (0 permanently running agents)."""
    from ai_bridge_py.team_catalog.registry import list_roles

    return list_roles(department=department)


def load_specialist_profile(role_id: str) -> Dict[str, Any]:
    """Load one specialist role profile by role_id on demand."""
    from ai_bridge_py.team_catalog.registry import get_role

    return get_role(role_id)


def load_micro_skill(skill_name: str) -> Dict[str, Any]:
    path = SKILLS_DIR / f"{skill_name}.json"
    if not path.exists():
        raise FileNotFoundError(f"Micro-skill not found: {path}")
    return json.loads(path.read_text(encoding="utf-8"))


class MarketingTrendAgent:
    role = "marketing"

    def run(self, topic: str, state: Blackboard) -> Dict[str, Any]:
        brief = {
            "hook_3s": f"Fast visual reveal + 128 BPM riser for {topic}",
            "pacing_note": "Cut every 1.8s in intro; hold 3.2s on hero 3D shot",
            "palette_hex": ["#0B0F17", "#0284C7", "#10B981"],
        }
        state.revision += 1
        state.trend_brief = brief
        state.resume_cursor = "trend_analyzed"
        return {
            "author": self.role,
            "revision": state.revision,
            "ops": [
                {"op": "set_trend_brief", **brief},
                {"op": "advance_cursor", "step_id": state.resume_cursor},
            ],
        }


class ManagerAgent:
    role = "manager"

    def run(self, goal: str, state: Blackboard) -> Dict[str, Any]:
        summary = f"Kestrel plan: {goal} | 3s hook -> 3D showcase -> SFX punch -> CTA"
        state.revision += 1
        state.project_summary = summary
        state.target_pacing_bpm = 128
        state.resume_cursor = "plan_approved"
        return {
            "author": self.role,
            "revision": state.revision,
            "ops": [
                {
                    "op": "set_project_plan",
                    "summary": summary,
                    "target_pacing_bpm": state.target_pacing_bpm,
                },
                {"op": "advance_cursor", "step_id": state.resume_cursor},
            ],
        }


class DesignerEditorAgent:
    """Only agent authorized to mutate visual timeline clips."""

    role = "designer"

    def run(self, skill_name: str, state: Blackboard) -> Dict[str, Any]:
        skill = load_micro_skill(skill_name)
        clip = {
            "id": f"clip-{state.revision + 1}",
            "name": f"{skill.get('name', skill_name)} Layer",
            "start_ms": len(state.clips) * 3000,
            "duration_ms": 3000,
            "skill": skill.get("id", skill_name),
        }
        state.revision += 1
        state.clips.append(clip)
        state.resume_cursor = f"visual_{skill_name}_applied"
        return {
            "author": self.role,
            "revision": state.revision,
            "ops": [
                {"op": "add_clip", "track_id": "v1", "clip": clip},
                {"op": "advance_cursor", "step_id": state.resume_cursor},
            ],
        }


class SoundSfxAgent:
    role = "sound"

    def run(self, state: Blackboard) -> Dict[str, Any]:
        _skill = load_micro_skill("sfx_skill")
        sync_points = [c["start_ms"] for c in state.clips] or [0]
        cmd = {
            "sync_ms": sync_points,
            "sfx": "whoosh_riser",
            "eq_low_db": 1.5,
            "compressor_ratio": 3.0,
            "reverb_mix": 0.18,
        }
        state.revision += 1
        state.audio_commands.append(cmd)
        state.resume_cursor = "audio_synced"
        return {
            "author": self.role,
            "revision": state.revision,
            "ops": [
                {
                    "op": "set_audio_sync",
                    "clip_id": state.clips[0]["id"] if state.clips else "master",
                    "gain_db": -1.0,
                    "reverb_mix": 0.18,
                },
                {"op": "advance_cursor", "step_id": state.resume_cursor},
            ],
        }


def run_multi_agent_pipeline(
    topic: str,
    db_path: str | Path,
) -> Dict[str, Any]:
    """Execute a full 4-agent collaboration round over compact Blackboard diffs."""
    store = StateMemoryStore(db_path)
    state = store.load_latest_state()

    agents_results: List[Dict[str, Any]] = []
    patches = [
        MarketingTrendAgent().run(topic, state),
        ManagerAgent().run(topic, state),
        DesignerEditorAgent().run("motion_skill", state),
        SoundSfxAgent().run(state),
    ]

    total_tokens = 0
    for patch in patches:
        tok = store.save_patch(patch["author"], patch, state)
        total_tokens += tok
        store.add_memory(
            patch["author"],
            f"{patch['author']} revision {patch['revision']} cursor {state.resume_cursor}",
            state.resume_cursor,
        )
        agents_results.append(
            {
                "author": patch["author"],
                "revision": patch["revision"],
                "tokens": tok,
            }
        )

    return {
        "final_revision": state.revision,
        "resume_cursor": state.resume_cursor,
        "total_tokens": total_tokens,
        "max_patch_tokens": max(r["tokens"] for r in agents_results),
        "steps": agents_results,
        "memory_hits": len(store.query_memory(topic, top_k=3)),
    }
