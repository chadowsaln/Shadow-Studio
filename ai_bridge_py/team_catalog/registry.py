"""Lazy loader, schema validator, and tool resolver for the 56-role catalog."""

from __future__ import annotations

import json
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, List, Optional

CATALOG_DIR = Path(__file__).resolve().parent
SKILLS_DIR = CATALOG_DIR.parent / "design_skills"

VALID_DEPARTMENTS = (
    "Creative & Management",
    "Production",
    "Post-Production",
    "Marketing & Distribution",
    "Design & Branding",
    "AI & Automation",
)

VALID_RUNTIME_LANES = ("manager", "designer", "sound", "marketing")

REQUIRED_ROLE_FIELDS = (
    "role_id",
    "role_name",
    "department",
    "description",
    "responsibilities",
    "technical_skills",
    "soft_skills",
    "advanced_skills",
    "tools",
    "supported_workflows",
    "input_requirements",
    "output_requirements",
    "quality_criteria",
    "dependencies",
    "permissions",
    "limitations",
    "runtime_lane",
    "reused_skills",
)


@lru_cache(maxsize=1)
def load_roles_catalog() -> Dict[str, Any]:
    path = CATALOG_DIR / "roles_catalog.json"
    return json.loads(path.read_text(encoding="utf-8"))


@lru_cache(maxsize=1)
def load_tools_mapping() -> Dict[str, Any]:
    path = CATALOG_DIR / "tools_mapping.json"
    return json.loads(path.read_text(encoding="utf-8"))


@lru_cache(maxsize=1)
def load_workflows_catalog() -> Dict[str, Any]:
    path = CATALOG_DIR / "workflows_catalog.json"
    return json.loads(path.read_text(encoding="utf-8"))


def list_departments() -> List[str]:
    return list(VALID_DEPARTMENTS)


def list_roles(
    department: Optional[str] = None,
    runtime_lane: Optional[str] = None,
) -> List[Dict[str, Any]]:
    roles = load_roles_catalog()["roles"]
    out = roles
    if department is not None:
        out = [r for r in out if r["department"] == department]
    if runtime_lane is not None:
        out = [r for r in out if r["runtime_lane"] == runtime_lane]
    return out


def get_role(role_id: str) -> Dict[str, Any]:
    for role in load_roles_catalog()["roles"]:
        if role["role_id"] == role_id:
            return role
    raise KeyError(f"Unknown specialist role_id: {role_id}")


def resolve_role_tools(role_id: str) -> List[Dict[str, str]]:
    """Return tool records with honest availability flags for a given role."""
    role = get_role(role_id)
    mapping = load_tools_mapping()["categories"]
    indexed: Dict[str, Dict[str, str]] = {}
    for entries in mapping.values():
        for entry in entries:
            indexed[entry["tool"].lower()] = entry

    resolved: List[Dict[str, str]] = []
    for tool_name in role["tools"]:
        hit = indexed.get(tool_name.lower())
        if hit:
            resolved.append(dict(hit))
        else:
            resolved.append(
                {
                    "tool": tool_name,
                    "status": "optional_external",
                    "notes": "Unmapped reference tool",
                }
            )
    return resolved


def validate_catalog() -> Dict[str, Any]:
    """Validate uniqueness, required fields, departments, lanes, skills, and tools."""
    roles = load_roles_catalog()["roles"]
    available_skills = {p.stem.removesuffix("_skill") for p in SKILLS_DIR.glob("*.json")}
    errors: List[str] = []

    seen_ids = set()
    seen_names = set()
    dept_counts: Dict[str, int] = {d: 0 for d in VALID_DEPARTMENTS}

    for role in roles:
        rid = role.get("role_id", "<missing>")
        for field in REQUIRED_ROLE_FIELDS:
            if field not in role:
                errors.append(f"{rid}: missing field '{field}'")

        if rid in seen_ids:
            errors.append(f"duplicate role_id: {rid}")
        seen_ids.add(rid)

        rname = role.get("role_name", "").lower()
        if rname in seen_names:
            errors.append(f"duplicate role_name: {role.get('role_name')}")
        seen_names.add(rname)

        dept = role.get("department")
        if dept not in VALID_DEPARTMENTS:
            errors.append(f"{rid}: invalid department '{dept}'")
        else:
            dept_counts[dept] += 1

        lane = role.get("runtime_lane")
        if lane not in VALID_RUNTIME_LANES:
            errors.append(f"{rid}: invalid runtime_lane '{lane}'")

        for sk in role.get("reused_skills", []):
            if sk not in available_skills:
                errors.append(f"{rid}: unknown reused_skill '{sk}'")

    for role in roles:
        rid = role.get("role_id", "<missing>")
        for dep in role.get("dependencies", []):
            if dep not in seen_ids:
                errors.append(f"{rid}: unknown dependency role '{dep}'")

    return {
        "valid": len(errors) == 0,
        "role_count": len(roles),
        "department_counts": dept_counts,
        "errors": errors,
    }
