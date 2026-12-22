"""Cut full-transcript.txt into one file per subject, using a plan written by the cheap model.

Usage:  python split_parts.py <run-dir> <plan.json> [--max-seconds 180]

plan.json is a JSON list, in order, one object per part:
    [{"start": "00:00:00.000", "subject": "New website"},
     {"start": "00:01:02.500", "subject": "Budget (1/2)"}, ...]
A part runs from its start up to the next part's start. Each "start" is matched to
the nearest segment start in full-transcript.txt (within 2 seconds). The first part
always begins at the top of the transcript, so no text is dropped.

Writes <run-dir>/parts/part-NN.txt (a header, then the transcript lines copied
verbatim) and <run-dir>/index.md. If any part is longer than the limit, it writes
nothing, prints the parts that are too long and exits with code 2.
"""

import glob
import json
import os
import re
import sys

LINE = re.compile(
    r"^\[(\d{2}):(\d{2}):(\d{2})\.(\d{3}) --> (\d{2}):(\d{2}):(\d{2})\.(\d{3})\] (.*)$"
)
START = re.compile(r"^(\d{1,2}):(\d{2}):(\d{2})(?:\.(\d{1,3}))?$")
MATCH_TOLERANCE = 2.0  # seconds


def to_seconds(hours, minutes, secs, ms):
    return hours * 3600 + minutes * 60 + secs + ms / 1000.0


def stamp(seconds):
    total_ms = int(round(seconds * 1000))
    hours, rest = divmod(total_ms, 3600000)
    minutes, rest = divmod(rest, 60000)
    secs, ms = divmod(rest, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d}.{ms:03d}"


def read_segments(path):
    segments = []
    with open(path, encoding="utf-8-sig") as f:  # -sig: tolerate a BOM from PowerShell
        for raw in f:
            line = raw.rstrip("\r\n")
            m = LINE.match(line)
            if not m:
                continue  # header lines
            g = [int(x) for x in m.groups()[:8]]
            segments.append({
                "start": to_seconds(g[0], g[1], g[2], g[3]),
                "end": to_seconds(g[4], g[5], g[6], g[7]),
                "line": line,
            })
    return segments


def parse_start(text):
    m = START.match(str(text).strip())
    if not m:
        raise ValueError(f"bad start time {text!r}, expected HH:MM:SS.mmm")
    hours, minutes, secs, frac = m.groups()
    ms = int((frac or "0").ljust(3, "0"))
    return to_seconds(int(hours), int(minutes), int(secs), ms)


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    args = list(argv)
    max_seconds = 180.0
    if "--max-seconds" in args:
        i = args.index("--max-seconds")
        max_seconds = float(args[i + 1])
        del args[i:i + 2]
    if len(args) != 2:
        print("usage: split_parts.py <run-dir> <plan.json> [--max-seconds 180]")
        return 1
    run_dir, plan_path = args

    segments = read_segments(os.path.join(run_dir, "full-transcript.txt"))
    if not segments:
        print("ERROR: no timestamped lines in full-transcript.txt (no speech found?)")
        return 1

    try:
        with open(plan_path, encoding="utf-8-sig") as f:
            plan = json.load(f)
    except (OSError, ValueError) as exc:
        print(f"ERROR: cannot read {plan_path}: {exc}")
        return 1
    if not isinstance(plan, list) or not plan:
        print("ERROR: plan.json must be a non-empty JSON list")
        return 1
    for k, item in enumerate(plan, start=1):
        if not isinstance(item, dict) or "start" not in item or "subject" not in item:
            print(f"ERROR: plan item {k} needs \"start\" and \"subject\"")
            return 1

    indexes = []
    for k, item in enumerate(plan, start=1):
        t = parse_start(item["start"])
        best = min(range(len(segments)), key=lambda i: abs(segments[i]["start"] - t))
        # The first part always starts at the top of the transcript (indexes[0] = 0 below),
        # so its start is not checked against the segments.
        if k > 1 and abs(segments[best]["start"] - t) > MATCH_TOLERANCE:
            print(f"ERROR: part {k} start {item['start']} matches no segment; "
                  f"nearest is {stamp(segments[best]['start'])}")
            return 1
        indexes.append(best)
    indexes[0] = 0
    for k in range(1, len(indexes)):
        if indexes[k] <= indexes[k - 1]:
            print(f"ERROR: part {k + 1} starts at or before part {k}; starts must increase")
            return 1

    bounds = []
    for k, first in enumerate(indexes):
        last = indexes[k + 1] - 1 if k + 1 < len(indexes) else len(segments) - 1
        bounds.append((first, last))

    problems = []
    for k, ((first, last), item) in enumerate(zip(bounds, plan), start=1):
        length = segments[last]["end"] - segments[first]["start"]
        if length > max_seconds:
            problems.append(
                f"part {k:02d} '{item['subject']}' is {length:.1f} s "
                f"(limit {max_seconds:.0f} s): {stamp(segments[first]['start'])} to "
                f"{stamp(segments[last]['end'])}. Add a start point inside it."
            )
    if problems:
        print("TOO LONG, nothing written:")
        print("\n".join(problems))
        return 2

    parts_dir = os.path.join(run_dir, "parts")
    os.makedirs(parts_dir, exist_ok=True)
    for old in glob.glob(os.path.join(parts_dir, "part-*.txt")):
        os.remove(old)

    total_parts = len(bounds)
    rows = []
    written = 0
    longest = 0.0
    for k, ((first, last), item) in enumerate(zip(bounds, plan), start=1):
        name = f"part-{k:02d}.txt"
        begin = segments[first]["start"]
        finish = segments[last]["end"]
        length = finish - begin
        longest = max(longest, length)
        with open(os.path.join(parts_dir, name), "w", encoding="utf-8", newline="\n") as out:
            out.write(f"# Part {k:02d} of {total_parts:02d} | Subject: {item['subject']}\n")
            out.write(f"# Time: {stamp(begin)} --> {stamp(finish)} | length {length:.1f} s\n")
            for seg in segments[first:last + 1]:
                out.write(seg["line"] + "\n")
                written += 1
        subject_cell = str(item["subject"]).replace("|", "/")
        rows.append(f"| {k:02d} | {subject_cell} | {stamp(begin)} | {stamp(finish)} "
                    f"| {length:.0f} s | parts/{name} |")

    with open(os.path.join(run_dir, "index.md"), "w", encoding="utf-8", newline="\n") as out:
        out.write("| Part | Subject | From | To | Length | File |\n")
        out.write("|---|---|---|---|---|---|\n")
        out.write("\n".join(rows) + "\n")

    if written != len(segments):
        print(f"ERROR: wrote {written} lines but the transcript has {len(segments)}")
        return 1
    print(f"OK parts={total_parts} lines={written}/{len(segments)} "
          f"longest={longest:.1f}s limit={max_seconds:.0f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
