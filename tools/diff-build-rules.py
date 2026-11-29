#!/usr/bin/env python3
"""Compare two outputs of tools/dump-build-rules.sh, section by section.

What differs between any two runs is left out: MAKEFILE_LIST and .SHELLSTATUS
among the variables, the makefiles themselves in the rule database, and the
order of a special target's prerequisites (.PHONY lists follow the order the
makefiles define them in). Each difference a change is expected to make can be
let through with --allow REGEX, matched against the diff line ("+..." or
"-..."); what is left is printed, a few lines per section.

Exit status: 0 when nothing is left, 1 otherwise.

Usage: diff-build-rules.py [--allow REGEX]... [--show N] BEFORE AFTER
"""
from __future__ import annotations

import argparse
import collections
import difflib
import re
import sys

NOISE_VAR = re.compile(r"^VAR (MAKEFILE_LIST|\.SHELLSTATUS)=")
MAKEFILE_ENTRY = re.compile(r"^(\S*/)?(Makefile|macros\.mk|mk/[a-z]+\.mk|suites/\S+\.mk|tmp\.\w+):")


def sections(path: str) -> dict[str, list[str]]:
    out: dict[str, list[str]] = collections.OrderedDict()
    current = None
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if line.startswith("##### "):
                current = line[6:]
                out[current] = []
            elif current is not None:
                out[current].append(line)
    return out


def normalize(kind: str, lines: list[str]) -> list[str]:
    out = []
    for line in lines:
        if kind == "vars" and NOISE_VAR.match(line):
            continue
        if kind == "rules":
            if MAKEFILE_ENTRY.match(line):
                continue
            if line.startswith("."):
                target, _, prereqs = line.partition(":")
                line = target + ":" + "".join(" " + p for p in sorted(prereqs.split()))
        out.append(line)
    return sorted(out) if kind == "rules" else out


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("before")
    parser.add_argument("after")
    parser.add_argument("--allow", action="append", default=[], metavar="REGEX",
                        help="let a diff line matching REGEX through (repeatable)")
    parser.add_argument("--show", type=int, default=8, metavar="N",
                        help="diff lines to print per section (default 8)")
    args = parser.parse_args(argv)
    allowed = [re.compile(a) for a in args.allow]

    a, b = sections(args.before), sections(args.after)
    summary: collections.Counter[str] = collections.Counter()
    for name in [k for k in a if k not in b]:
        print(f"only in {args.before}: {name}")
        summary["only before"] += 1
    for name in [k for k in b if k not in a]:
        print(f"only in {args.after}: {name}")
        summary["only after"] += 1
    for name in [k for k in a if k in b]:
        kind = name.split()[-1]
        diff = [line for line in difflib.unified_diff(normalize(kind, a[name]), normalize(kind, b[name]),
                                                      lineterm="", n=0)
                if line[:1] in "+-" and line[:3] not in ("+++", "---")
                and not any(r.search(line) for r in allowed)]
        if not diff:
            summary[f"same {kind}"] += 1
            continue
        summary[f"DIFF {kind}"] += 1
        print(f"--- {name} ({len(diff)} lines)")
        for line in diff[:args.show]:
            print("    " + line[:160])
    print(", ".join(f"{v} {k}" for k, v in sorted(summary.items())))
    return 0 if all(k.startswith("same") for k in summary) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
