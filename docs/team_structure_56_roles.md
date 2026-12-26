# KADR — 56-Role Media Production & Marketing Team

> **Additive Architecture:** All 56 professional roles live as **lazy-loaded specialist profiles** in `ai_bridge_py/team_catalog/roles_catalog.json` (**0 permanently running agents**). They map onto the 4 existing runtime lanes in `engine_rust/core/src/blackboard.rs` (`AgentRole::{Manager, Designer, Sound, Marketing}`) without modifying or replacing existing agents, permissions, or the 16 micro-skills in `ai_bridge_py/design_skills/`.

## 1. Department Organization (56 Unique Roles)

| Department | Count | Roles |
| :--- | :---: | :--- |
| **Creative & Management** | 11 | `creative_director`, `producer`, `project_manager`, `scriptwriter`, `content_strategist`, `executive_producer`, `production_manager`, `assistant_director`, `storyboard_artist`, `script_supervisor`, `casting_director` |
| **Production** | 12 | `director`, `dop`, `camera_operator`, `lighting_technician`, `sound_recordist`, `production_assistant`, `location_manager`, `production_designer`, `set_designer`, `costume_designer`, `makeup_artist`, `hair_stylist` |
| **Post-Production** | 13 | `video_editor`, `motion_graphics_designer`, `vfx_artist`, `colorist`, `sound_designer`, `audio_engineer`, `subtitler`, `foley_artist`, `composer`, `music_supervisor`, `vfx_supervisor`, `assistant_editor`, `post_production_supervisor` |
| **Marketing & Distribution** | 9 | `marketing_manager`, `social_media_manager`, `content_creator`, `copywriter`, `seo_specialist`, `ads_specialist`, `community_manager`, `marketing_analyst`, `distribution_manager` |
| **Design & Branding** | 5 | `graphic_designer`, `brand_designer`, `ui_ux_designer`, `3d_artist`, `thumbnail_designer` |
| **AI & Automation** | 6 | `ai_video_creator`, `ai_image_creator`, `ai_workflow_engineer`, `ai_video_editor`, `prompt_engineer`, `ai_agent_developer` |

## 2. Skill Profile Schema (18 Fields)

Each entry in `roles_catalog.json` provides all 16 requested fields plus 2 bridge fields:
- `role_id`, `role_name`, `department`, `description`, `responsibilities`
- `technical_skills`, `soft_skills`, `advanced_skills`, `tools`
- `supported_workflows`, `input_requirements`, `output_requirements`
- `quality_criteria`, `dependencies`, `permissions`, `limitations`
- `runtime_lane` (`manager` | `designer` | `sound` | `marketing`)
- `reused_skills` (references existing `ai_bridge_py/design_skills/*_skill.json`)

## 3. Activation & Usage

```python
from ai_bridge_py.agents.orchestrator import list_specialist_roles, load_specialist_profile
from ai_bridge_py.team_catalog import (
    select_roles_for_brief,
    build_execution_plan,
    execute_workflow_plan,
    resolve_role_tools,
)

# 1. Dynamic selection (never spawns all 56)
roles = select_roles_for_brief("Short social ad with SFX and AI video B-roll")

# 2. Inspect one profile & honest tool availability
profile = load_specialist_profile("video_editor")
tools = resolve_role_tools("video_editor")

# 3. Execute DAG workflow with human approval checkpoints
report = execute_workflow_plan("commercial_ad", approved_gates=["Concept approval"])
# Pauses cleanly at "Treatment approval" until approved
```

## 4. Workflow Templates (`workflows_catalog.json`)

- **`commercial_ad`**: Creative Director → Marketing Manager → Marketing Analyst → Scriptwriter → Storyboard Artist → Director → AI Video Creator / Camera Operator → Video Editor → Motion Graphics Designer / Sound Designer → Colorist → Post-Production Supervisor (QA) → Social Media Manager.
- **`short_film`**: Producer → Scriptwriter → Director → Storyboard Artist → DOP → Camera / Lighting / Sound Recordist → Assistant Editor → Video Editor (Picture lock) → VFX / Colorist / Sound Designer / Composer → Post-Production Supervisor (QC) → Distribution Manager.
- **`social_campaign`**: Marketing Manager → Content Strategist → Marketing Analyst → Copywriter → Content Creator → Video Editor + Graphic / Thumbnail Designers → Social Media Manager → Marketing Analyst (post-launch).

## 5. Honest Tool Status (`tools_mapping.json`)

- **`available_locally`:** `FFmpeg` (`/usr/bin/ffmpeg`), `ffprobe`, `Python`, `Node.js`, `real-sfx Skill` (`~/.agents/skills/real-sfx` + CC0 `uisfx`).
- **`integrated_in_repo`:** `KADR Core Timeline`, `KADR Render GFX`, `KADR Web Export`, `KADR Audio DSP`, `KADR Compositing Skill`, `KADR Brand Kit & SVGs`, `KADR Design System v2`, `KADR AI Gateway`, `Composio MCP`, `KADR SQLite Vector Memory`, `KADR Virality Scorer`, `KADR Review Comments`, `KADR EventLog`.
- **`optional_external` (not installed):** DaVinci Resolve, Premiere Pro, After Effects, Blender, Fusion, Cavalry, Nuke, Houdini, Reaper, Audacity, Pro Tools, iZotope RX, Photoshop, Illustrator, Figma, Affinity, Kling, Runway, Veo, Sora, Seedance, FLUX, Stable Diffusion, ComfyUI, n8n, Make, OpenAI Agents SDK, LangGraph, CrewAI, Meta Ads, Google Ads, GA4, HubSpot, Notion, ClickUp, Jira.

## 6. Limitations
- Specialist profiles are metadata/orchestration configs loaded on demand — they do not run 56 background processes or auto-execute external SaaS/DAW tools.
- Direct timeline mutation remains restricted to the `designer` runtime lane (`AgentRole::Designer::can_edit_visual_timeline()`).
- External tools marked `optional_external` require user installation or API credentials (e.g. via Composio MCP).
