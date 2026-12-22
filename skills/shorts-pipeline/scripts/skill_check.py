#!/usr/bin/env python3
"""Checks for the shorts-pipeline skill. Run from the project root, with the project's Python:

  "$PY" .claude/skills/shorts-pipeline/scripts/skill_check.py

1. SKILL.md starts with frontmatter that parses; its name is the folder name; it has a description.
2. SKILL.md is at most 250 lines.
3. Every project path written in backquotes in SKILL.md or references/*.md exists. A path starts at
   the project root (.claude/, .shorts-skill/, tasks/, shorts/, docs/), or it is CLAUDE.md or .ignore.
   Placeholders (TAG, NN, VIDEO, DIR, anything with < > { } * or ...) are skipped.

Prints SKILL CHECK PASS, or each failure. Exit code 1 on any failure.
"""
import re
import sys
from pathlib import Path

import yaml

SKILL = Path(".claude/skills/shorts-pipeline")
MAX_LINES = 250
ROOTS = (".claude/", ".shorts-skill/", "tasks/", "shorts/", "docs/")
ROOT_FILES = {"CLAUDE.md", ".ignore"}
PLACEHOLDER = re.compile(r"TAG|NN|VIDEO|DIR|[<>{}*]|\.\.\.")
BACKQUOTED = re.compile(r"`([^`\n]+)`")
FRONT = re.compile(r"\A---\n(.*?)\n---\n", re.S)


def main():
    failures = []
    skill_md = SKILL / "SKILL.md"
    if not skill_md.exists():
        print(f"SKILL.md not found at {skill_md}")
        return 1
    text = skill_md.read_text(encoding="utf-8").replace("\r\n", "\n")
    front = FRONT.match(text)
    if not front:
        failures.append("SKILL.md has no frontmatter block at the top")
    else:
        try:
            meta = yaml.safe_load(front.group(1))
        except yaml.YAMLError as err:
            meta = None
            failures.append(f"frontmatter does not parse: {err}")
        if isinstance(meta, dict):
            if meta.get("name") != SKILL.name:
                failures.append(f"frontmatter name is {meta.get('name')!r}; the folder is {SKILL.name!r}")
            if not str(meta.get("description") or "").strip():
                failures.append("frontmatter has no description")
    lines = text.count("\n")
    if lines > MAX_LINES:
        failures.append(f"SKILL.md has {lines} lines; the limit is {MAX_LINES}")
    checked = 0
    for f in [skill_md, *sorted((SKILL / "references").glob("*.md"))]:
        for quoted in BACKQUOTED.findall(f.read_text(encoding="utf-8")):
            for word in quoted.split():
                p = word.strip("\"'`,;:()[]").rstrip(".")
                if not (p.startswith(ROOTS) or p in ROOT_FILES) or PLACEHOLDER.search(p):
                    continue
                checked += 1
                if not Path(p).exists():
                    failures.append(f"{f.name}: missing path {p}")
    for line in failures:
        print(line)
    if failures:
        print(f"SKILL CHECK FAIL: {len(failures)} problem(s)")
        return 1
    print(f"SKILL CHECK PASS ({lines} lines, {checked} path mentions exist)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
