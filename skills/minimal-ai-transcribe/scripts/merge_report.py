"""Merge the per-part answers into <run-dir>/report.md, in part order.

Usage:  python merge_report.py <run-dir> [report title]

Reads parts/part-NN.txt (subject and time range from its header) and
extract/part-NN.md (the big model's answer for that part).
"""

import glob
import os
import re
import sys

PART_HEADER = re.compile(r"^# Part (\d+) of (\d+) \| Subject: (.*)$")
PART_TIME = re.compile(r"^# Time: (.*?) \| length")


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if not argv:
        print("usage: merge_report.py <run-dir> [report title]")
        return 1
    run_dir = argv[0]
    title = argv[1] if len(argv) > 1 else os.path.basename(os.path.abspath(run_dir))

    parts = sorted(glob.glob(os.path.join(run_dir, "parts", "part-*.txt")))
    if not parts:
        print("ERROR: no parts/part-*.txt in the run folder; run split first")
        return 1

    out_lines = [f"# {title}", ""]
    missing = []
    for path in parts:
        name = os.path.basename(path)[:-len(".txt")]  # part-01
        with open(path, encoding="utf-8-sig") as f:
            first = f.readline().rstrip("\r\n")
            second = f.readline().rstrip("\r\n")
        m_head = PART_HEADER.match(first)
        m_time = PART_TIME.match(second)
        number = m_head.group(1) if m_head else name[-2:]
        subject = m_head.group(3) if m_head else name
        when = m_time.group(1).replace(" --> ", " to ") if m_time else ""

        out_lines.append(f"## Part {number}: {subject} ({when})")
        out_lines.append("")
        answer_path = os.path.join(run_dir, "extract", name + ".md")
        if os.path.isfile(answer_path):
            with open(answer_path, encoding="utf-8-sig") as f:
                out_lines.append(f.read().strip())
        else:
            out_lines.append("_No answer for this part yet._")
            missing.append(name)
        out_lines.append("")

    with open(os.path.join(run_dir, "report.md"), "w", encoding="utf-8", newline="\n") as out:
        out.write("\n".join(out_lines) + "\n")
    print(f"OK report.md parts={len(parts)} missing={len(missing)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
