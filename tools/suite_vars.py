"""A suite's settings as make computes them, for the tools that need them.

A suite file is make code: a value may come from the region's settings, a
preset or a default, and refer to other variables. So instead of reading the
files, the tools ask make for the final values (make SUITE=<suite>
print-<VAR>...).
"""
from __future__ import annotations

import os
import subprocess
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent

# The make started here gets only the environment that it and the commands it
# runs need. make reads its environment as variables, and exports the variables
# of its own command line to its recipes, so a value the caller set could stand
# in for one the suite leaves unset (HGT=... make install would give every suite
# without a DEM that HGT). It also leaves out the command line and job server of
# a make the tool runs under (MAKEFLAGS and the like): install renders the
# region pages.
_ENV_KEPT = ("PATH", "HOME", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE")


def suite_vars(suite: str, names: list[str], root: Path = ROOT_DIR) -> dict[str, str]:
    """{name: value} of the given variables for SUITE=suite, leaving out the
    empty ones (an unset variable is empty in make). make's errors go to
    stderr."""
    env = {k: v for k, v in os.environ.items() if k in _ENV_KEPT}
    out = subprocess.run(
        ["make", "-s", "--no-print-directory", "-C", str(root), f"SUITE={suite}"]
        + [f"print-{name}" for name in names],
        env=env, check=True, stdout=subprocess.PIPE, encoding="utf-8",
    ).stdout
    values = {}
    for line in out.splitlines():
        name, sep, value = line.partition("=")
        if sep and name in names and value.strip():
            values[name] = value.strip()
    return values
