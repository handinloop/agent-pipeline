#!/usr/bin/env bash
# Every starter caller grants at least what the workflow it calls declares, at its top
# level and in each job: a called workflow that asks for more than its caller grants fails
# to start (startup_failure, no jobs), as agent-cleanup did on handinloop/books.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root" <<'PY'
import pathlib, re, sys
import yaml

root = pathlib.Path(sys.argv[1])
rank = {"none": 0, "read": 1, "write": 2}
SCOPES = ["actions", "attestations", "checks", "contents", "deployments", "discussions", "id-token",
          "issues", "models", "packages", "pages", "pull-requests", "repository-projects",
          "security-events", "statuses"]
def perms(p):
    """A permissions value as {scope: level}: read-all and write-all name every scope."""
    if p in ("read-all", "write-all"):
        return {s: p.split("-")[0] for s in SCOPES}
    return dict(p or {})
fail = []
for caller in sorted((root / "starter" / ".github" / "workflows").glob("*.yml")):
    doc = yaml.safe_load(caller.read_text())
    granted = perms(doc.get("permissions"))
    for job_name, job in (doc.get("jobs") or {}).items():
        uses = job.get("uses", "")
        m = re.match(r"handinloop/agent-pipeline/\.github/workflows/([a-z-]+\.yml)@", uses)
        if not m:
            continue
        # A job's own permissions replace the workflow's, as GitHub applies them: not merged.
        have = perms(job["permissions"]) if "permissions" in job else granted
        called = yaml.safe_load((root / ".github" / "workflows" / m.group(1)).read_text())
        asks = [("top level", perms(called.get("permissions")))]
        asks += [(f"job {n}", perms(j.get("permissions"))) for n, j in (called.get("jobs") or {}).items()]
        for where, wanted in asks:
            for scope, level in wanted.items():
                if rank[str(have.get(scope, "none"))] < rank[str(level)]:
                    fail.append(f"{caller.name} grants {scope}: {have.get(scope, 'none')}, "
                                f"but {m.group(1)}'s {where} declares {scope}: {level}")
for f in fail:
    print("FAIL:", f)
sys.exit(1 if fail else 0)
PY
echo "starter permissions: all cases pass"
