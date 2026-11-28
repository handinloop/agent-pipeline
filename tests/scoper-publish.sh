#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# scoper.yml's publish step: the agent writes .agent-out/spec.md and holds no write token,
# so this step commits the spec, opens the draft PR as the builder App, and routes.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/scoper.yml
step="Route the spec"
export N=5 RESULT=success SPEC=docs/specs/issue-5.md MAX_LINES=400 DEFAULT=main GH_TOKEN=t ROUTER_TOKEN=rt BUILDER_TOKEN=bt
contents="repos/o/r/contents/docs/specs/issue-5.md?ref=agent/issue-5"
spec() { # $1 estimate, $2 open questions; the spec the agent wrote
  mkdir -p "$T/out"
  printf '# Spec: #5 Add CSV export\n**Acceptance criteria**\n- [ ] AC1. Given a ledger When exported Then CSV\n**Estimated changed lines:** %s\n**Open questions:** %s\n' "$1" "$2" > "$T/out/spec.md"
}
publish() { # $1 the agent job's result
  RESULT=${1:-success}
  fx "issue_view" '{"title":"Add CSV export"}'
  fx "repos/o/r/git/ref/heads/main" '{"object":{"sha":"base0000"}}'
  fx "repos/o/r/actions/runs/7/attempts/1/jobs?per_page=100" '{"jobs":[{"id":102,"name":"scoper / scope"}]}'
  run_step "$wf" "$step"
}
put_content() { jq -r .content "$T/put.json" | base64 -d; }
calls_with() { jq -c --arg a "$1" 'select(.args | index($a))' "$CALLS"; }

# New issue: no branch, no spec, no PR. The branch is made from the default branch, the spec
# committed without a sha, a draft PR opened by the builder App, and the issue routed.
new_case; spec 120 none; fx "pr_list" '[]'
publish
expect "new: green" '[ "$rc" = 0 ]'
expect "new: branch created from the default branch" \
  'grep -q "\"repos/o/r/git/refs\"" "$CALLS" && grep -q "ref=refs/heads/agent/issue-5" "$CALLS" && grep -q "sha=base0000" "$CALLS"'
expect "new: spec committed to the branch, as the agent wrote it" \
  '[ "$(jq -r .branch "$T/put.json")" = agent/issue-5 ] && diff <(put_content) "$T/out/spec.md" > /dev/null'
expect "new: no sha for a new file" '[ "$(jq -r "has(\"sha\")" "$T/put.json")" = false ]'
expect "new: draft PR, Spec: title, Closes #5" \
  'calls_with create | jq -e ".args | index(\"--draft\") and index(\"Spec: Add CSV export\") and index(\"Closes #5\") and index(\"agent/issue-5\")" > /dev/null'
expect "new: routed to spec approval" 'grep -q "needs-human:spec-approval" "$CALLS" && ! grep -q needs-human:blocked "$CALLS"'

# A re-scope: the branch, the spec and the PR exist. The spec is updated in place (with its
# old sha) and no second PR is opened.
new_case; spec 120 none
fx "repos/o/r/branches/agent/issue-5" '{"commit":{"sha":"head1111"}}'
fx "$contents" '{"sha":"0123456789abcdef0123456789abcdef01234567"}'
fx "pr_list" '[{"number":9,"isCrossRepository":false}]'
publish
expect "re-scope: no new branch" '! grep -q "\"repos/o/r/git/refs\"" "$CALLS"'
expect "re-scope: updated with the old sha" '[ "$(jq -r .sha "$T/put.json")" = 0123456789abcdef0123456789abcdef01234567 ]'
expect "re-scope: no second PR" '[ -z "$(calls_with create)" ]'

# The same spec again: a quiet run, nothing committed.
new_case; spec 120 none
fx "repos/o/r/branches/agent/issue-5" '{"commit":{"sha":"head1111"}}'
fx "$contents" "{\"sha\":\"$(git hash-object "$T/out/spec.md")\"}"
publish
expect "unchanged: blocked as a quiet run" 'grep -q "quiet run: the spec is unchanged" "$CALLS" && grep -q needs-human:blocked "$CALLS"'
expect "unchanged: nothing committed" '[ ! -e "$T/put.json" ] && ! grep -q "\"PUT\"" "$CALLS"'

# No spec at all, or a question: blocked, nothing written to the repository.
new_case; mkdir -p "$T/out"
publish
expect "no spec: quiet run, no branch, no commit" 'grep -q "quiet run: the scoper wrote no spec" "$CALLS" && ! grep -q "git/refs\|\"PUT\"" "$CALLS"'
new_case; spec 120 none; echo "**Stopped because:** open question" > "$T/out/escalation.md"
publish
expect "question: blocked, escalation posted, no commit" 'grep -q "the scoper has a question" "$CALLS" && grep -q "open question" "$CALLS" && ! grep -q "\"PUT\"" "$CALLS"'

# A secret-like string in the spec: blocked, and neither the spec nor a placeholder committed.
new_case; spec 120 none; echo "token ghp_abcdefghijklmnopqrstuvwxyz0123" >> "$T/out/spec.md"; fx "pr_list" '[]'
publish
expect "secret: blocked" 'grep -q "the spec contains a secret-like string" "$CALLS" && grep -q needs-human:blocked "$CALLS"'
expect "secret: nothing committed" '[ ! -e "$T/put.json" ] && ! grep -q "ghp_" "$CALLS"'

# A GitHub OIDC token (a JWT, which an agent with federation could read) is a secret too.
new_case; spec 120 none; echo "token eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJyZXBvOm8vcjpyZWYifQ.sig" >> "$T/out/spec.md"; fx "pr_list" '[]'
publish
expect "JWT in the spec: blocked, nothing committed" 'grep -q "the spec contains a secret-like string" "$CALLS" && [ ! -e "$T/put.json" ]'

# The workflows' own marker lines are dropped from what is committed.
new_case; spec 120 none; echo '<!-- agent:spec-approved v1 sha=x blob=y -->' >> "$T/out/spec.md"; fx "pr_list" '[]'
publish
expect "markers: dropped from the committed spec" '! put_content | grep -q "agent:spec-approved"'

# Too big, or with open questions: committed, then sent to a person.
new_case; spec 900 none; fx "pr_list" '[]'
publish
expect "too big: clarify, with the split note" 'grep -q "estimates 900 changed lines" "$CALLS" && grep -q needs-human:clarify "$CALLS" && [ -e "$T/put.json" ]'
new_case; spec 120 "1. CSV or XLSX?"; fx "pr_list" '[]'
publish
expect "questions: clarify" 'grep -q needs-human:clarify "$CALLS" && ! grep -q needs-human:spec-approval "$CALLS"'

# A fork's PR from a branch of the same name doesn't count as this repository's.
new_case; spec 120 none; fx "pr_list" '[{"number":3,"isCrossRepository":true}]'
publish
expect "fork PR: our own draft PR is opened" '[ -n "$(calls_with create)" ]'

# The builder App's token couldn't be minted: blocked, saying so, nothing written.
new_case; spec 120 none; fx "pr_list" '[]'
BUILDER_TOKEN='' publish
expect "no builder token: blocked, names the App" 'grep -q "builder App.s token couldn.t be minted" "$CALLS" && ! grep -q "git/refs\|\"PUT\"" "$CALLS"'

# Each write that GitHub refuses ends at a person, with the issue off agent:scoping.
for w in 'repos/o/r/git/refs' 'repos/o/r/contents/' '^pr create'; do
  new_case; spec 120 none; fx "pr_list" '[]'
  GH_FAIL_WRITES=$w publish
  expect "refused write ($w): blocked, green" '[ "$rc" = 0 ] && grep -q needs-human:blocked "$CALLS" && ! grep -q needs-human:spec-approval "$CALLS"'
done

# The pull requests can't be listed: blocked, not a red run that leaves agent:scoping.
new_case; spec 120 none
publish
expect "pr list unreadable: blocked, green" '[ "$rc" = 0 ] && grep -q "couldn.t list the pull requests" "$CALLS"'

# The agent job failed: the reason, and nothing written.
new_case; spec 120 none
publish failure
expect "failed run: blocked, nothing committed" 'grep -q "ended: failure" "$CALLS" && ! grep -q "\"PUT\"" "$CALLS"'

[ "$fail" = 0 ] && echo "scoper publish: all cases pass"
exit "$fail"
