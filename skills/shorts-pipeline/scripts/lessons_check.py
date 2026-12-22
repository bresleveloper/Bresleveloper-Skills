#!/usr/bin/env python3
"""Lessons digest check for the shorts-pipeline skill.

Run from the project root, with the project's Python:
  "$PY" .claude/skills/shorts-pipeline/scripts/lessons_check.py          check the digest
  "$PY" .claude/skills/shorts-pipeline/scripts/lessons_check.py --list   print every item and its id

An item is one dated lesson (a '## ' heading that carries a year, with its body), or one top-level
bullet under the undated sections '## Likes', '## Dislikes' and '## Process' (with its indented lines).
Its id is the first 8 hex digits of the sha1 of its text, whitespace collapsed. An edited lesson gets
a new id, so the digest must be updated before the check passes again.

The check passes when every item id appears in references/digest.md as [id], and the digest names no
id that is not an item. It prints DIGEST CURRENT (n items), or what is missing or stale.
"""
import hashlib
import re
import sys
from pathlib import Path

LESSONS = Path("tasks/lessons.md")
DIGEST = Path(".claude/skills/shorts-pipeline/references/digest.md")
UNDATED = {"Likes", "Dislikes", "Process"}
YEAR = re.compile(r"20\d\d")
CITED = re.compile(r"\[([0-9a-f]{8})\]")


def digest_id(text):
    collapsed = re.sub(r"\s+", " ", text).strip()
    return hashlib.sha1(collapsed.encode("utf-8")).hexdigest()[:8]


def items(text):
    """Yield (id, kind, line, title) for every lesson item in lessons.md."""
    lines = text.split("\n")
    heads = [i for i, line in enumerate(lines) if line.startswith("## ")]
    for n, start in enumerate(heads):
        end = heads[n + 1] if n + 1 < len(heads) else len(lines)
        title = lines[start][3:].strip()
        if title in UNDATED:
            j = start + 1
            while j < end:
                if lines[j].startswith("- "):
                    k = j + 1
                    while k < end and lines[k].startswith("  "):
                        k += 1
                    yield digest_id("\n".join(lines[j:k])), title.lower(), j + 1, lines[j][2:].strip()[:100]
                    j = k
                else:
                    j += 1
        elif YEAR.search(title):
            yield digest_id("\n".join(lines[start:end])), "lesson", start + 1, title[:110]


def main(argv):
    if not LESSONS.exists():
        print(f"{LESSONS} not found: run this from the project root, where tasks/lessons.md is")
        return 2
    text = LESSONS.read_bytes().decode("utf-8").replace("\r\n", "\n")
    found = list(items(text))
    ids = {item[0] for item in found}
    if "--list" in argv:
        for item_id, kind, line, title in found:
            print(f"{item_id}\t{kind}\tline {line}\t{title}")
        print(f"# {len(found)} items, {len(ids)} distinct ids")
        return 0
    if not DIGEST.exists():
        print(f"DIGEST MISSING: {DIGEST}")
        return 1
    cited = set(CITED.findall(DIGEST.read_bytes().decode("utf-8")))
    missing = sorted(ids - cited)
    stale = sorted(cited - ids)
    for item_id in missing:
        print(f"NOT IN DIGEST: {item_id}")
    for item_id in stale:
        print(f"STALE IN DIGEST (no such item): {item_id}")
    if missing or stale:
        print(f"DIGEST STALE: {len(missing)} missing, {len(stale)} stale, {len(ids)} items")
        return 1
    print(f"DIGEST CURRENT ({len(ids)} items)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
