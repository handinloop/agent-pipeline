#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# A missing Claude credential (neither secret, or both) is said on the issue or PR, once, by
# each label-started stage, and only to someone the stage would act for (agent-pipeline#9).
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
export GH_TOKEN=t RUN_URL=https://github.example/o/r/actions/runs/7
# Both App keys are set unless a case says otherwise: until agent-pipeline#37 a stage couldn't
# start without them.
export HAS_BUILDER_KEY=true HAS_ROUTER_KEY=true
note() { jq -r 'select(.args | index("repos/o/r/issues/'"$1"'/comments")) | .stdin' "$CALLS"; }
out() { grep -qx "$1" "$T/output"; }
nothing_written() { [ ! -s "$CALLS" ]; }
said() { # $1 author, $2 updated_at: a setup note created at 2026-11-28T00:00:00Z
  printf '{"user":{"login":"%s"},"created_at":"2026-11-28T00:00:00Z","updated_at":"%s","body":"<!-- agent:setup-missing v1 --> **Not started:** ..."}' "$1" "$2"
}
refusal() { jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS"; }

# The setup job's step, the same in every stage.
for wf in scoper builder qa ci-fixer; do
  wf=".github/workflows/$wf.yml"; step="Say what setup is missing"
  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[{"body":"a person"}]'
  SETUP=neither TELL=5 run_step "$wf" "$step"
  expect "$wf: neither secret: one note naming both secrets and the run, and red" \
    '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ] && note 5 | grep -q "^<!-- agent:setup-missing v1 --> \*\*Not started:\*\*.*CLAUDE_CODE_OAUTH_TOKEN.*ANTHROPIC_API_KEY.*has neither.*re-run all jobs of $RUN_URL"'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  SETUP=both TELL=5 run_step "$wf" "$step"
  expect "$wf: both secrets: the note says so" '[ "$rc" = 1 ] && note 5 | grep -q "has both"'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" "[$(said github-actions[bot] 2026-11-28T00:00:00Z)]"
  SETUP=neither TELL=5 run_step "$wf" "$step"
  expect "$wf: the note is already the latest comment: not again, still red" '[ "$rc" = 1 ] && nothing_written'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" "[$(said mallory 2026-11-28T00:00:00Z)]"
  SETUP=neither TELL=5 run_step "$wf" "$step"
  expect "$wf: a person's comment with the marker doesn't count: the note is posted" '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ]'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" "[$(said github-actions[bot] 2026-11-28T00:00:09Z)]"
  SETUP=neither TELL=5 run_step "$wf" "$step"
  expect "$wf: an edited note doesn't count: the note is posted" '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ]'

  new_case; SETUP=neither TELL='' run_step "$wf" "$step"
  expect "$wf: nothing to tell: red, nothing written" '[ "$rc" = 1 ] && nothing_written'

  new_case; SETUP='x; rm' TELL=5 run_step "$wf" "$step"
  expect "$wf: an unexpected setup output: red, nothing written" '[ "$rc" = 1 ] && nothing_written'
done

# Scoper: the route checks who asked first.
wf=.github/workflows/scoper.yml; step="Who asked, the issue and any earlier spec"
export SENDER=alice N=5 SPEC=docs/specs/issue-5.md
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "scoper: write role, no credential: hands the issue to setup, writes nothing" \
  '[ "$rc" = 0 ] && out go=false && out setup=neither && out tell=5 && nothing_written'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"read"}'
HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "scoper: read role: ignored, no setup" '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output"'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'; fx issue_view '{}'
HAS_OAUTH=true HAS_KEY=false run_step "$wf" "$step"
expect "scoper: one credential: goes on" '[ "$rc" = 0 ] && out go=true && ! grep -q "^setup=" "$T/output"'

# Builder: an approval by admin or maintain, or the router App's revise round.
wf=.github/workflows/builder.yml; step="Record the approval"
export ISSUE=5 SPEC_DIR=docs/specs BRANCH='' PR=''
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"maintain"}'
EVENT=issues HAS_OAUTH=true HAS_KEY=true run_step "$wf" "$step"
expect "builder: maintainer's approval, both secrets: setup tells the issue" \
  '[ "$rc" = 0 ] && out go=false && out setup=both && out tell=5 && nothing_written'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"admin"}'
EVENT=issues HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "builder: admin's approval, the builder key missing: setup tells the issue" \
  '[ "$rc" = 0 ] && out go=false && out setup=builder-key && out tell=5 && nothing_written'
new_case; git -C "$T/work" init -q; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
EVENT=issues HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "builder: write role's agent:build: refused as before, no setup" \
  '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output" && refusal | grep -q "Build not started"'
new_case
EVENT=pull_request PR=9 BRANCH=agent/issue-5 HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "builder: a revise round: setup tells the PR" '[ "$rc" = 0 ] && out setup=neither && out tell=9 && nothing_written'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"admin"}'
EVENT=issues HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "builder: admin's approval, neither secret: setup tells the issue" '[ "$rc" = 0 ] && out setup=neither && out tell=5 && nothing_written'
new_case
EVENT=pull_request PR=9 BRANCH=agent/issue-5 HAS_OAUTH=true HAS_KEY=true run_step "$wf" "$step"
expect "builder: a revise round, both secrets: setup tells the PR" '[ "$rc" = 0 ] && out setup=both && out tell=9'

# QA: the router App, or a person with admin or maintain.
wf=.github/workflows/qa.yml; step="Who asked, and the Claude credential"
export PR=9
new_case
SENDER='router[bot]' SENDER_TYPE=Bot HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "qa: the router App's hand-on: setup tells the PR" '[ "$rc" = 0 ] && out ok=false && out setup=neither && out tell=9'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
SENDER=alice SENDER_TYPE=User HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "qa: write role: ignored, no setup" '[ "$rc" = 0 ] && out ok=false && ! grep -q "^setup=" "$T/output"'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"admin"}'
SENDER=alice SENDER_TYPE=User HAS_OAUTH=true HAS_KEY=true run_step "$wf" "$step"
expect "qa: an admin's request, both secrets: setup tells the PR" '[ "$rc" = 0 ] && out ok=false && out setup=both && out tell=9'

# CI fixer: a failed run on an agent PR, checked for the credential after staleness and ownership.
wf=.github/workflows/ci-fixer.yml; step="Route the failure"
export BRANCH=agent/issue-5 PR=9 ROUTER_TOKEN=rt ROUTER_BOT='router[bot]'
fixer_repo() { # origin has the agent branch; TESTED is its head
  local o="$T/origin.git" w="$T/work"
  git init -q --bare "$o"; git -C "$w" init -q -b main
  git -C "$w" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  git -C "$w" remote add origin "$o"; git -C "$w" -c push.negotiate=false push -q origin "main:$BRANCH"
  TESTED=$(git -C "$w" rev-parse HEAD); export TESTED
}
new_case; fixer_repo; fx pr_view '{"labels":[]}'
HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "ci-fixer: neither secret: setup tells the PR" '[ "$rc" = 0 ] && out go=false && out setup=neither && out tell=9 && nothing_written'
new_case; fixer_repo; fx pr_view '{"labels":[]}'
HAS_OAUTH=true HAS_KEY=true run_step "$wf" "$step"
expect "ci-fixer: both secrets: setup tells the PR" '[ "$rc" = 0 ] && out setup=both && out tell=9'
new_case; fixer_repo; fx pr_view '{"labels":[]}'
HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "ci-fixer: the builder key missing: setup tells the PR" \
  '[ "$rc" = 0 ] && out go=false && out setup=builder-key && out tell=9 && nothing_written'
new_case; fixer_repo; fx pr_view '{"labels":[{"name":"needs-human:blocked"}]}'
HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "ci-fixer: a PR a person owns: quiet, no setup" '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output"'
new_case; fixer_repo; TESTED=0000000000000000000000000000000000000000
HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "ci-fixer: the branch moved on: quiet, no setup" '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output"'
new_case
PR='' HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "ci-fixer: no PR: nothing to fix, no setup" '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output"'

# A missing App key (agent-pipeline#37): the keys are optional at the workflow boundary, so
# a caller without them gets the note instead of a run that fails before any job, with no log.
for wf in scoper builder qa ci-fixer; do
  wf=".github/workflows/$wf.yml"; step="Say what setup is missing"
  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  SETUP=builder-key TELL=5 run_step "$wf" "$step"
  expect "$wf: the builder key missing: one note naming it, how to get a new one, and red" \
    '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ] && note 5 | grep -q "^<!-- agent:setup-missing v1 --> \*\*Not started:\*\* the stage needs the GitHub App private key in the Actions secret \`BUILDER_APP_PRIVATE_KEY\`, and this repository doesn.t have it\..*Private keys.*re-run all jobs of $RUN_URL" && ! note 5 | grep -q "ROUTER_APP_PRIVATE_KEY\|CLAUDE_CODE_OAUTH_TOKEN"'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  SETUP='builder-key router-key' TELL=5 run_step "$wf" "$step"
  expect "$wf: both keys missing: both named, plural" \
    '[ "$rc" = 1 ] && note 5 | grep -q "private keys in the Actions secrets \`BUILDER_APP_PRIVATE_KEY\` and \`ROUTER_APP_PRIVATE_KEY\`, and this repository doesn.t have them"'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  SETUP='neither router-key' TELL=5 run_step "$wf" "$step"
  expect "$wf: the credential and a key missing: one note saying both" \
    '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ] && note 5 | grep -q "has neither\..*\`ROUTER_APP_PRIVATE_KEY\`, and this repository doesn.t have it" && ! note 5 | grep -q BUILDER_APP_PRIVATE_KEY'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  SETUP='router-key router-key' TELL=5 run_step "$wf" "$step"
  expect "$wf: a key named twice: named once, singular" \
    '[ "$rc" = 1 ] && note 5 | grep -q "private key in the Actions secret \`ROUTER_APP_PRIVATE_KEY\`, and this repository doesn.t have it\."'

  # A file named like a word in the work directory: a glob must not expand to it.
  for bad in 'router-key;' 'router-key rm' '*' ' '; do
    new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'; touch "$T/work/router-key"
    SETUP="$bad" TELL=5 run_step "$wf" "$step"
    expect "$wf: setup output '$bad': red, nothing written" '[ "$rc" = 1 ] && nothing_written'
  done
done

wf=.github/workflows/scoper.yml; step="Who asked, the issue and any earlier spec"
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "scoper: the builder key missing: setup tells the issue, writes nothing" \
  '[ "$rc" = 0 ] && out go=false && out setup=builder-key && out tell=5 && nothing_written'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
HAS_OAUTH=false HAS_KEY=false HAS_BUILDER_KEY=false HAS_ROUTER_KEY=false run_step "$wf" "$step"
expect "scoper: nothing set: setup lists all three" '[ "$rc" = 0 ] && out "setup=neither builder-key router-key"'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
HAS_OAUTH=true HAS_KEY=false HAS_ROUTER_KEY=false run_step "$wf" "$step"
expect "scoper: the router key missing: setup tells the issue" '[ "$rc" = 0 ] && out go=false && out setup=router-key && out tell=5'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"read"}'
HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "scoper: read role, a key missing: still ignored, no setup" '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output"'

wf=.github/workflows/builder.yml; step="Record the approval"
export ISSUE=5 SPEC_DIR=docs/specs BRANCH='' PR=''
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"admin"}'
EVENT=issues HAS_OAUTH=true HAS_KEY=false HAS_ROUTER_KEY=false run_step "$wf" "$step"
expect "builder: admin's approval, the router key missing: setup tells the issue" \
  '[ "$rc" = 0 ] && out go=false && out setup=router-key && out tell=5 && nothing_written'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"admin"}'
EVENT=issues HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "builder: admin's approval, the builder key missing: setup tells the issue" \
  '[ "$rc" = 0 ] && out go=false && out setup=builder-key && out tell=5 && nothing_written'
new_case; git -C "$T/work" init -q; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
EVENT=issues HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "builder: write role's agent:build, a key missing: refused as before, no setup" \
  '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output" && refusal | grep -q "Build not started"'

wf=.github/workflows/qa.yml; step="Who asked, and the Claude credential"
export PR=9
new_case
SENDER='router[bot]' SENDER_TYPE=Bot HAS_OAUTH=true HAS_KEY=false HAS_ROUTER_KEY=false run_step "$wf" "$step"
expect "qa: the router key missing: setup tells the PR" '[ "$rc" = 0 ] && out ok=false && out setup=router-key && out tell=9'
new_case
SENDER='router[bot]' SENDER_TYPE=Bot HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "qa: the builder key missing: QA doesn't use it, goes on" '[ "$rc" = 0 ] && out ok=true && ! grep -q "^setup=" "$T/output"'

wf=.github/workflows/ci-fixer.yml; step="Route the failure"
export BRANCH=agent/issue-5 PR=9 ROUTER_TOKEN='' ROUTER_BOT='[bot]'
new_case; fixer_repo; fx pr_view '{"labels":[]}'
HAS_OAUTH=true HAS_KEY=false HAS_ROUTER_KEY=false run_step "$wf" "$step"
expect "ci-fixer: the router key missing (no token minted): setup tells the PR" \
  '[ "$rc" = 0 ] && out go=false && out setup=router-key && out tell=9 && nothing_written'
new_case; fixer_repo; fx pr_view '{"labels":[]}'
HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "ci-fixer: the builder key missing: setup tells the PR" \
  '[ "$rc" = 0 ] && out go=false && out setup=builder-key && out tell=9 && nothing_written'
new_case; fixer_repo; fx pr_view '{"labels":[{"name":"needs-human:blocked"}]}'
HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=false run_step "$wf" "$step"
expect "ci-fixer: a PR a person owns, a key missing: quiet, no setup" '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output"'
step="Whether the router App's key is set"
new_case; HAS_ROUTER_KEY=false run_step "$wf" "$step"
expect "ci-fixer: no router key: the mint is skipped" '[ "$rc" = 0 ] && out router=false'
new_case; HAS_ROUTER_KEY=true run_step "$wf" "$step"
expect "ci-fixer: the router key set: the mint runs" '[ "$rc" = 0 ] && out router=true'

# The App keys stay optional at the boundary, each route checks every key its stage mints
# with, and the CI fixer mints its router token only when the key is there.
python3 - "$root" <<'PY' || fail=1
import sys, yaml
root = sys.argv[1]
bad = []
uses = {"scoper": ["BUILDER", "ROUTER"], "builder": ["BUILDER", "ROUTER"], "ci-fixer": ["BUILDER", "ROUTER"], "qa": ["ROUTER"]}
for name, keys in uses.items():
    w = yaml.safe_load(open(f"{root}/.github/workflows/{name}.yml"))
    on = w.get(True) or w["on"]
    for k, v in (on["workflow_call"].get("secrets") or {}).items():
        if k.endswith("_APP_PRIVATE_KEY") and v.get("required"):
            bad.append(f"{name}: {k} is required again: a caller without it fails before any job, with no note")
    text = open(f"{root}/.github/workflows/{name}.yml").read()
    for k in keys:
        if f'[ "$HAS_{k}_KEY" = true ] || missing+=" {k.lower()}-key"' not in text:
            bad.append(f"{name}: the route never adds {k.lower()}-key to what's missing")
        if f"HAS_{k}_KEY: ${{{{ secrets.{k}_APP_PRIVATE_KEY != '' }}}}" not in text:
            bad.append(f"{name}: no route check for {k}_APP_PRIVATE_KEY")
steps = yaml.safe_load(open(f"{root}/.github/workflows/ci-fixer.yml"))["jobs"]["route"]["steps"]
mint = next(s for s in steps if s.get("id") == "router")
if mint.get("if") != "steps.keys.outputs.router == 'true'":
    bad.append(f"ci-fixer: the route's router mint runs without the key: {mint.get('if')!r}")
for b in bad:
    print("FAIL:", b)
sys.exit(1 if bad else 0)
PY

# The jobs' conditions: setup runs only off a finished route that asked for it, and nothing
# else runs then (go/ok is false). A route-failed job runs only off a route that failed (or
# was cancelled, which it reads as a time limit only from GitHub's annotations), so never
# beside setup.
python3 - "$root" <<'PY' || fail=1
import sys, yaml
root = sys.argv[1]
bad = []
for name, gate, go in [("scoper", "route", "go"), ("builder", "route", "go"), ("ci-fixer", "route", "go"), ("qa", "route", "ok")]:
    jobs = yaml.safe_load(open(f"{root}/.github/workflows/{name}.yml"))["jobs"]
    want = f"needs.{gate}.result == 'success' && needs.{gate}.outputs.setup != ''"
    if jobs["setup"].get("if") != want:
        bad.append(f"{name}: setup's if is {jobs['setup'].get('if')!r}, want {want!r}")
    for j, job in jobs.items():
        if j in (gate, "setup"):
            continue
        cond = str(job.get("if", ""))
        if j == f"{gate}-failed" and cond == f"always() && (needs.{gate}.result == 'failure' || needs.{gate}.result == 'cancelled')":
            continue
        if f"outputs.{go} == 'true'" not in cond and f"outputs.{go} != 'false'" not in cond:
            bad.append(f"{name}: job {j} doesn't wait on {gate}'s {go}: {cond!r}")
for b in bad:
    print("FAIL:", b)
sys.exit(1 if bad else 0)
PY

[ "$fail" = 0 ] && echo "setup-note: all cases pass"
exit "$fail"
