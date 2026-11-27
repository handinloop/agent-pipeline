#!/usr/bin/env python3
"""Print the `run:` script of one named step of a workflow, so a test can run it.

    python3 tests/lib/step.py .github/workflows/gate-handoff.yml "Remind"
"""
import sys

import yaml

path, name = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8") as f:
    wf = yaml.safe_load(f)
found = [s["run"] for job in wf["jobs"].values() for s in job.get("steps", []) if s.get("name") == name]
if len(found) != 1:
    sys.exit(f"{path}: {len(found)} steps named {name!r}, want 1")
sys.stdout.write(found[0])
