#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# A missing Claude credential (neither secret, or both) is said on the issue or PR, once, by
# each label-started stage, and only to someone the stage would act for (agent-pipeline#9).
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
export GH_TOKEN=t RUN_URL=https://github.example/o/r/actions/runs/7
note() { jq -r 'select(.args | index("repos/o/r/issues/'"$1"'/comments")) | .stdin' "$CALLS"; }
out() { grep -qx "$1" "$T/output"; }
nothing_written() { [ ! -s "$CALLS" ]; }
refusal() { jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS"; }

# The setup job's step, the same in every stage.
for wf in scoper builder qa ci-fixer; do
  wf=".github/workflows/$wf.yml"; step="Say the credential is missing"
  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[{"body":"a person"}]'
  SETUP=neither TELL=5 run_step "$wf" "$step"
  expect "$wf: neither secret: one note naming both secrets and the run, and red" \
    '[ "$rc" = 1 ] && [ "$(wc -l < "$CALLS")" = 1 ] && note 5 | grep -q "^<!-- agent:setup-missing v1 --> \*\*Not started:\*\*.*CLAUDE_CODE_OAUTH_TOKEN.*ANTHROPIC_API_KEY.*has neither.*re-run all jobs of $RUN_URL"'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  SETUP=both TELL=5 run_step "$wf" "$step"
  expect "$wf: both secrets: the note says so" '[ "$rc" = 1 ] && note 5 | grep -q "has both"'

  new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[{"body":"<!-- agent:setup-missing v1 --> **Not started:** ..."}]'
  SETUP=neither TELL=5 run_step "$wf" "$step"
  expect "$wf: the note is already the latest comment: not again, still red" '[ "$rc" = 1 ] && nothing_written'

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
new_case; git -C "$T/work" init -q; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
EVENT=issues HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "builder: write role's agent:build: refused as before, no setup" \
  '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output" && refusal | grep -q "Build not started"'
new_case
EVENT=pull_request PR=9 BRANCH=agent/issue-5 HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "builder: a revise round: setup tells the PR" '[ "$rc" = 0 ] && out setup=neither && out tell=9 && nothing_written'

# QA: the router App, or a person with admin or maintain.
wf=.github/workflows/qa.yml; step="Who asked, and the Claude credential"
export PR=9
new_case
SENDER='router[bot]' SENDER_TYPE=Bot HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "qa: the router App's hand-on: setup tells the PR" '[ "$rc" = 0 ] && out ok=false && out setup=neither && out tell=9'
new_case; fx "repos/o/r/collaborators/alice/permission" '{"role_name":"write"}'
SENDER=alice SENDER_TYPE=User HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "qa: write role: ignored, no setup" '[ "$rc" = 0 ] && out ok=false && ! grep -q "^setup=" "$T/output"'

# CI fixer: a failed run on an agent PR.
wf=.github/workflows/ci-fixer.yml; step="Route the failure"
new_case
BRANCH=agent/issue-5 PR=9 HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "ci-fixer: no credential: setup tells the PR" '[ "$rc" = 0 ] && out go=false && out setup=neither && out tell=9 && nothing_written'
new_case
BRANCH=agent/issue-5 PR='' HAS_OAUTH=false HAS_KEY=false run_step "$wf" "$step"
expect "ci-fixer: no PR: nothing to fix, no setup" '[ "$rc" = 0 ] && out go=false && ! grep -q "^setup=" "$T/output"'

[ "$fail" = 0 ] && echo "setup-note: all cases pass"
exit "$fail"
