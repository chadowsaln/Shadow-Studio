"""Lazy-loaded 56-role Media Production & Marketing specialist catalog for KADR.

All roles map onto the 4 existing runtime lanes (`manager`, `designer`, `sound`,
`marketing`) without replacing or modifying `AgentRole` or existing workflows.
"""

from ai_bridge_py.team_catalog.coordinator import (
    WorkflowRunReport,
    WorkflowStepResult,
    build_execution_plan,
    execute_workflow_plan,
    select_roles_for_brief,
    validate_role_output,
)
from ai_bridge_py.team_catalog.registry import (
    REQUIRED_ROLE_FIELDS,
    VALID_DEPARTMENTS,
    VALID_RUNTIME_LANES,
    get_role,
    list_departments,
    list_roles,
    load_roles_catalog,
    load_tools_mapping,
    load_workflows_catalog,
    resolve_role_tools,
    validate_catalog,
)

__all__ = [
    "REQUIRED_ROLE_FIELDS",
    "VALID_DEPARTMENTS",
    "VALID_RUNTIME_LANES",
    "WorkflowRunReport",
    "WorkflowStepResult",
    "build_execution_plan",
    "execute_workflow_plan",
    "get_role",
    "list_departments",
    "list_roles",
    "load_roles_catalog",
    "load_tools_mapping",
    "load_workflows_catalog",
    "resolve_role_tools",
    "select_roles_for_brief",
    "validate_catalog",
    "validate_role_output",
]
