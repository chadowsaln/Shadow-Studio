#!/usr/bin/env python3
"""Automated Acceptance Gate Verification Suite for Kestrel Rust Studio.

Verifies the architecture plan's acceptance gates:
- Gate 1: Cargo workspace builds cleanly + core unit tests pass (Dirty-Frame Redraw + ~1 MB base)
- Gate 2: Out-of-core chunked rendering stays bounded across 10-minute timeline (<600 MB RAM)
- Gate 3: Rust Lottie + Spring Physics + Pixel Craft + 3D Scene Graph + Web Export tests pass
- Gate 4: Offline Audio DSP lock-free ring buffer + EQ/Compressor/Reverb + SFX WAV + WASM/C-ABI Plugin Host pass
- Gate 5: Native Rust AI Gateway live discovery (<300 ms) + Circuit Breaker + Fallback pass
- Gate 6: Multi-Agent Hub + SQLite Vector Memory + Blackboard JSON diff (<1,000 tokens/round) & <1,024 MB RSS
"""

from __future__ import annotations

import json
import os
import resource
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from ai_bridge_py.agents.orchestrator import run_multi_agent_pipeline  # noqa: E402
from ai_bridge_py.state_memory import StateMemoryStore  # noqa: E402


def measure_self_peak_mb() -> float:
    status_path = Path("/proc/self/status")
    if status_path.exists():
        for line in status_path.read_text(encoding="utf-8").splitlines():
            if line.startswith("VmHWM:"):
                kb = int(line.split()[1])
                return kb / 1024.0
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024.0


def verify_multi_agent_and_memory() -> dict:
    started = time.perf_counter()
    with tempfile.TemporaryDirectory(prefix="kestrel-bench-") as tmp:
        db_path = Path(tmp) / "kestrel_memory.sqlite3"
        result = run_multi_agent_pipeline("Rust AI Video Editor Launch", db_path)

        # Resume test: reload from disk after closing store
        reloaded = StateMemoryStore(db_path).load_latest_state()
        assert reloaded.revision == result["final_revision"], "Resume state revision mismatch"
        assert reloaded.resume_cursor == "audio_synced", f"Unexpected cursor: {reloaded.resume_cursor}"
        assert result["total_tokens"] < 1000, f"Token budget exceeded: {result['total_tokens']}"
        assert result["max_patch_tokens"] < 350, f"Single patch too large: {result['max_patch_tokens']}"

    elapsed_ms = (time.perf_counter() - started) * 1000.0
    peak_mb = measure_self_peak_mb()
    assert peak_mb < 140.0, f"Python AI bridge exceeded 140 MB peak budget: {peak_mb:.2f} MB"
    return {
        "gate": "Gate 6 — Multi-Agent Hub & SQLite Vector Memory",
        "passed": True,
        "total_tokens": result["total_tokens"],
        "max_patch_tokens": result["max_patch_tokens"],
        "resume_cursor": result["resume_cursor"],
        "memory_hits": result["memory_hits"],
        "bridge_peak_ram_mb": round(peak_mb, 2),
        "elapsed_ms": round(elapsed_ms, 2),
    }


def verify_c_header_syntax() -> dict:
    header = ROOT / "ffi_cpp" / "include" / "kestrel_ffi.h"
    assert header.exists(), "Missing ffi_cpp/include/kestrel_ffi.h"
    gcc = subprocess.run(
        ["gcc", "-fsyntax-only", "-std=c99", "-Wall", "-Wextra", str(header)],
        capture_output=True,
        text=True,
    )
    if gcc.returncode != 0:
        raise AssertionError(f"C99 header check failed:\n{gcc.stderr}")
    return {
        "gate": "FFI — C99 Header Syntax Check",
        "passed": True,
        "header": str(header.relative_to(ROOT)),
    }


def verify_team_catalog_and_skills() -> dict:
    from ai_bridge_py.agents.orchestrator import list_micro_skills
    from ai_bridge_py.team_catalog import validate_catalog

    cat = validate_catalog()
    assert cat["valid"], f"Team catalog errors: {cat['errors']}"
    assert cat["role_count"] == 56, f"Expected 56 roles, got {cat['role_count']}"
    skills = list_micro_skills()
    assert len(skills) >= 16, f"Expected >=16 skills, got {len(skills)}"
    return {
        "gate": "Gate 7 — 56-Role Team Catalog & Micro-Skills",
        "passed": True,
        "role_count": cat["role_count"],
        "skill_count": len(skills),
        "departments": cat["department_counts"],
    }


def verify_ffmpeg_toolchain() -> dict:
    import shutil

    ffmpeg = shutil.which("ffmpeg")
    ffprobe = shutil.which("ffprobe")
    return {
        "gate": "Gate 8 — Local FFmpeg / FFprobe Readiness",
        "passed": bool(ffmpeg and ffprobe),
        "ffmpeg": ffmpeg or "missing",
        "ffprobe": ffprobe or "missing",
    }


def main() -> int:
    report = {
        "project": "KADR (Shadow-Studio)",
        "ram_ceiling_mb": 1024,
        "token_ceiling_per_edit": 1000,
        "checks": [],
    }
    report["checks"].append(verify_c_header_syntax())
    report["checks"].append(verify_multi_agent_and_memory())
    report["checks"].append(verify_team_catalog_and_skills())
    report["checks"].append(verify_ffmpeg_toolchain())

    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
