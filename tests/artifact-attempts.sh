#!/usr/bin/env bash
# Re-running only a failed job keeps the jobs before it from the earlier attempt, and their
# artifacts carry that attempt's number. So a job that downloads another job's artifact must
# name the attempt of the job that uploaded it (that job's `attempt` output), not its own:
# with its own, a re-run publish job finds no agent output and reports a quiet run, and a
# re-run agent job can't find its input. Checks every workflow, the -wif.yml copies included.
# Usage: tests/artifact-attempts.sh [root]   (root: the tree to check; default this repository)
set -euo pipefail
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -d "$root/.github/workflows" ] || { echo "FAIL: no workflows under $root"; exit 1; }
python3 - "$root" <<'PY'
import pathlib, re, sys, yaml
root = pathlib.Path(sys.argv[1])
attempt = "${{ github.run_attempt }}"
fail = checked = 0
for path in sorted((root / ".github/workflows").glob("*.yml")):
    jobs = (yaml.safe_load(path.read_text()) or {}).get("jobs") or {}
    def steps(job, kind):
        return [s for s in (jobs[job].get("steps") or []) if kind in str(s.get("uses", ""))]
    uploads = {}  # artifact name prefix -> uploading job
    for job in jobs:
        for s in steps(job, "upload-artifact"):
            name = str((s.get("with") or {}).get("name", ""))
            if name.endswith("-" + attempt):
                uploads[name[: -len(attempt)]] = job
    for job in jobs:
        for s in steps(job, "download-artifact"):
            name = str((s.get("with") or {}).get("name", ""))
            m = re.fullmatch(r"(.*-)\$\{\{ (?:needs\.([\w-]+)\.outputs\.attempt \|\| )?github\.run_attempt \}\}", name)
            if not m or m.group(1) not in uploads:
                continue
            checked += 1
            up = uploads[m.group(1)]
            if up == job:
                continue  # its own artifact, from the same attempt
            want = f"{m.group(1)}${{{{ needs.{up}.outputs.attempt || github.run_attempt }}}}"
            needs = jobs[job].get("needs") or []
            needs = [needs] if isinstance(needs, str) else needs
            out = ((jobs[up].get("outputs") or {}).get("attempt"))
            if name != want or up not in needs or out != attempt:
                print(f"FAIL: {path.name}: {job} downloads {name!r}; want {want!r}, "
                      f"with {up} in its needs and outputting attempt: {attempt}")
                fail = 1
if not checked:
    print("FAIL: found no artifact downloads to check"); sys.exit(1)
if fail:
    sys.exit(1)
print(f"artifact attempts: {checked} downloads ok")
PY
