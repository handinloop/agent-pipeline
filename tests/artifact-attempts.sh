#!/usr/bin/env bash
# Re-running only a failed job keeps the jobs before it from the earlier attempt, and their
# artifacts carry that attempt's number. So a job that downloads another job's artifact must
# name the attempt of the job that uploaded it (that job's `attempt` output), not its own:
# with its own, a re-run publish job finds no agent output and reports a quiet run, and a
# re-run agent job can't find its input. Checks every download in every workflow, the -wif.yml
# copies included, and fails on one it can't match to an upload rather than skipping it.
# Usage: tests/artifact-attempts.sh [root]   (root: the tree to check; default this repository)
set -euo pipefail
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -d "$root/.github/workflows" ] || { echo "FAIL: no workflows under $root"; exit 1; }
python3 - "$root" <<'PY'
import pathlib, re, sys, yaml
root = pathlib.Path(sys.argv[1])
attempt = "${{ github.run_attempt }}"
fail = total = 0
def bad(msg):
    global fail
    print(f"FAIL: {msg}")
    fail = 1
for path in sorted((root / ".github/workflows").glob("*.yml")):
    jobs = (yaml.safe_load(path.read_text()) or {}).get("jobs") or {}
    def steps(job, kind):
        return [s for s in (jobs[job].get("steps") or []) if kind in str(s.get("uses", "")).lower()]
    uploads = {}  # artifact name prefix -> uploading job
    for job in jobs:
        for s in steps(job, "upload-artifact"):
            name = str((s.get("with") or {}).get("name", ""))
            if name.endswith("-" + attempt):
                uploads[name[: -len(attempt)]] = job
    checked = 0
    # Every download is checked: one this test can't match fails, rather than being skipped.
    for job in jobs:
        for s in steps(job, "download-artifact"):
            checked += 1
            name = str((s.get("with") or {}).get("name", ""))
            prefix = name[: name.rfind("${{")] if "${{" in name else name
            up = uploads.get(prefix)
            if up is None:
                bad(f"{path.name}: {job} downloads {name!r}, which names no artifact that a job "
                    f"here uploads as <name>-{attempt}")
                continue
            want = (f"{prefix}{attempt}" if up == job else
                    f"{prefix}${{{{ needs.{up}.outputs.attempt || github.run_attempt }}}}")
            needs = jobs[job].get("needs") or []
            needs = [needs] if isinstance(needs, str) else needs
            out = (jobs[up].get("outputs") or {}).get("attempt")
            if name != want or (up != job and (up not in needs or out != attempt)):
                bad(f"{path.name}: {job} downloads {name!r}; want {want!r}, "
                    f"with {up} in its needs and outputting attempt: {attempt}")
    # A workflow that mentions download-artifact but yields no step to check was misread.
    if not checked and "download-artifact" in path.read_text().lower():
        bad(f"{path.name}: uses download-artifact, but no download step was found to check")
    total += checked
if not total:
    bad("found no artifact downloads to check")
if fail:
    sys.exit(1)
print(f"artifact attempts: {total} downloads ok")
PY
