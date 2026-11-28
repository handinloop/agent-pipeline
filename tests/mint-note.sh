#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# A router App token that can't be minted (an empty client ID, a wrong key, the App not
# installed) is said on the issue or PR, once, instead of only a red job (agent-pipeline#9).
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
step="Say the App token couldn't be minted"
export GH_TOKEN=t RUN_URL=https://github.example/o/r/actions/runs/7
note() { jq -r 'select(.args | index("repos/o/r/issues/'"$1"'/comments")) | .stdin' "$CALLS"; }
said() { printf '[{"user":{"login":"%s"},"created_at":"t","updated_at":"t","body":"<!-- agent:setup-missing v1 --> **Not done:** ..."}]' "$1"; }

for wf in scoper builder; do
  wf=".github/workflows/$wf.yml"
  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  N=5 PR='' run_step "$wf" "$step"
  expect "$wf: the issue gets one note naming the input, the secret and the run, and the job stays red" \
    '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ] && note 5 | grep -q "^<!-- agent:setup-missing v1 --> \*\*Not done:\*\* the router App.s token couldn.t be minted.*router-app-client-id.*ROUTER_APP_PRIVATE_KEY.*re-run all jobs of $RUN_URL"'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" "$(said 'github-actions[bot]')"
  N=5 PR='' run_step "$wf" "$step"
  expect "$wf: already said (the latest comment is the note): not again, still red" '[ "$rc" = 1 ] && [ ! -s "$CALLS" ]'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" "$(said mallory)"
  N=5 PR='' run_step "$wf" "$step"
  expect "$wf: a person's comment with the marker doesn't count" '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ]'
done

new_case; fx "repos/o/r/issues/9/comments?per_page=100" '[]'
N='' PR=9 run_step .github/workflows/qa.yml "$step"
expect "qa: the PR gets the note" '[ "$rc" = 1 ] && note 9 | grep -q "Not done"'

new_case; N='' PR='' run_step .github/workflows/qa.yml "$step"
expect "no issue or PR to tell: red, nothing written" '[ "$rc" = 1 ] && [ ! -s "$CALLS" ]'

# Every router App token minted in a workflow is followed by this step, on its failure.
python3 - "$root" <<'PY' || fail=1
import pathlib, sys, yaml
root = pathlib.Path(sys.argv[1])
bad, sites = [], 0
for wf in sorted((root / ".github/workflows").glob("*.yml")):
    for jname, job in (yaml.safe_load(wf.read_text())["jobs"] or {}).items():
        steps = job.get("steps") or []
        for i, s in enumerate(steps):
            if s.get("id") == "router" and "create-github-app-token" in str(s.get("uses", "")):
                if wf.name in ("apply-patch.yml", "release-prepare.yml"):
                    continue
                sites += 1
                nxt = steps[i + 1] if i + 1 < len(steps) else {}
                if nxt.get("name") != "Say the App token couldn't be minted" or nxt.get("if") != "failure() && steps.router.outcome == 'failure'":
                    bad.append(f"{wf.name} / {jname}: the router token's mint isn't followed by the note")
for b in bad:
    print("FAIL:", b)
if sites < 10:
    print(f"FAIL: found {sites} router mints, expected the 5 sources and their -wif copies")
    sys.exit(1)
sys.exit(1 if bad else 0)
PY

[ "$fail" = 0 ] && echo "mint-note: all cases pass"
exit "$fail"
