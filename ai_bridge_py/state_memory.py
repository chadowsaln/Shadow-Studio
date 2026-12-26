"""Local SQLite + lightweight Vector Memory + Blackboard JSON Diff & Resume Cursor.

Designed for Lazy Spawn (0 MB RAM when idle): opens on-demand, reads/writes compact
Blackboard JSON diffs (<1K tokens per edit), stores semantic summaries in SQLite
with deterministic bag-of-trigrams vector embeddings (zero heavy ML dependencies),
and closes immediately.
"""

from __future__ import annotations

import json
import math
import sqlite3
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


VECTOR_DIM = 64


def embed_text(text: str, dim: int = VECTOR_DIM) -> List[float]:
    """Deterministic lightweight hashed trigram embedding (0 MB external model overhead)."""
    vec = [0.0] * dim
    norm = f" {text.lower().strip()} "
    if len(norm) < 3:
        return vec
    for i in range(len(norm) - 2):
        tri = norm[i : i + 3]
        h = 2166136261
        for ch in tri.encode("utf-8"):
            h ^= ch
            h = (h * 16777619) & 0xFFFFFFFF
        vec[h % dim] += 1.0
    mag = math.sqrt(sum(v * v for v in vec))
    if mag > 0.0:
        vec = [v / mag for v in vec]
    return vec


def cosine_similarity(a: List[float], b: List[float]) -> float:
    return sum(x * y for x, y in zip(a, b))


def estimate_tokens(payload: Any) -> int:
    raw = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
    return (len(raw) + 3) // 4


@dataclass
class Blackboard:
    revision: int = 0
    resume_cursor: str = "init"
    project_summary: str = ""
    target_pacing_bpm: int = 120
    trend_brief: Optional[Dict[str, Any]] = None
    clips: List[Dict[str, Any]] = field(default_factory=list)
    audio_commands: List[Dict[str, Any]] = field(default_factory=list)

    def to_compact_dict(self) -> Dict[str, Any]:
        return {
            "revision": self.revision,
            "resume_cursor": self.resume_cursor,
            "project_summary": self.project_summary,
            "target_pacing_bpm": self.target_pacing_bpm,
            "trend_brief": self.trend_brief,
            "clips": self.clips,
            "audio_commands": self.audio_commands,
        }


class StateMemoryStore:
    """SQLite-backed semantic memory + Blackboard JSON diff persistence."""

    def __init__(self, db_path: str | Path) -> None:
        self.db_path = Path(db_path)
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._init_schema()

    def _connect(self) -> sqlite3.Connection:
        return sqlite3.connect(str(self.db_path))

    def _init_schema(self) -> None:
        with self._connect() as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS blackboard_revisions (
                    revision INTEGER PRIMARY KEY,
                    author TEXT NOT NULL,
                    resume_cursor TEXT NOT NULL,
                    patch_json TEXT NOT NULL,
                    patch_tokens INTEGER NOT NULL,
                    state_json TEXT NOT NULL
                )
                """
            )
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS vector_memory (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    role TEXT NOT NULL,
                    summary TEXT NOT NULL,
                    vector_json TEXT NOT NULL,
                    resume_cursor TEXT NOT NULL
                )
                """
            )

    def save_patch(
        self,
        author: str,
        patch: Dict[str, Any],
        state: Blackboard,
    ) -> int:
        tokens = estimate_tokens(patch)
        if tokens > 1000:
            raise ValueError(f"Patch exceeded 1,000-token budget: {tokens} tokens")
        with self._connect() as conn:
            conn.execute(
                """
                INSERT OR REPLACE INTO blackboard_revisions
                (revision, author, resume_cursor, patch_json, patch_tokens, state_json)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (
                    state.revision,
                    author,
                    state.resume_cursor,
                    json.dumps(patch, ensure_ascii=False, separators=(",", ":")),
                    tokens,
                    json.dumps(state.to_compact_dict(), ensure_ascii=False, separators=(",", ":")),
                ),
            )
        return tokens

    def load_latest_state(self) -> Blackboard:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT state_json FROM blackboard_revisions ORDER BY revision DESC LIMIT 1"
            ).fetchone()
        if not row:
            return Blackboard()
        data = json.loads(row[0])
        return Blackboard(**data)

    def add_memory(self, role: str, summary: str, resume_cursor: str) -> None:
        vec = embed_text(summary)
        with self._connect() as conn:
            conn.execute(
                "INSERT INTO vector_memory (role, summary, vector_json, resume_cursor) VALUES (?, ?, ?, ?)",
                (role, summary, json.dumps(vec), resume_cursor),
            )

    def query_memory(self, query: str, top_k: int = 3) -> List[Tuple[float, str, str, str]]:
        q_vec = embed_text(query)
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT role, summary, vector_json, resume_cursor FROM vector_memory"
            ).fetchall()
        scored = []
        for role, summary, vec_json, cursor in rows:
            score = cosine_similarity(q_vec, json.loads(vec_json))
            scored.append((score, role, summary, cursor))
        scored.sort(key=lambda x: x[0], reverse=True)
        return scored[:top_k]
