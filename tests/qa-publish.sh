#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# qa.yml's publish step: how a verdict and the required checks route the pull request.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/qa.yml
step="Post the verdict, set the status, route"
export PR=9 BRANCH=agent/issue-5 RESULT=success SHA=abc123 MAX_ROUNDS=3 ROUTER_BOT='router[bot]' GH_TOKEN=t ROUTER_TOKEN=rt
verdict() { mkdir -p "$T/out"; printf '**Verdict:** %s\n| Criterion | Evidence | Result |\n' "$1" > "$T/out/verdict.md"; }
checks() { # $1 the required checks as gh pr checks --json gives them, $2 its exit code
  fx "pr_checks" "$1"; fx_exit "pr_checks" "$2"
}
publish() {
  fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  fx "repos/o/r/issues/9/events?per_page=100" "${EVENTS:-[]}"
  run_step "$wf" "$step"
}
labels_added() { jq -r 'select(.args[0:2] == ["pr","edit"]) | .args as $a | range(0; $a | length) | select($a[.] == "--add-label") | $a[. + 1]' "$CALLS"; }
status_set() { jq -r 'select(.args | index("repos/o/r/statuses/abc123")) | .args[] | select(startswith("state="))' "$CALLS"; }
comment() { jq -r 'select(.args[0:2] == ["pr","comment"]) | .stdin' "$CALLS"; }

# A pass with every required check green: the merge gate.
new_case; verdict pass; checks '[{"name":"ci / test","bucket":"pass"}]' 0
publish
expect "pass, green: needs-human:review" '[ "$rc" = 0 ] && [ "$(labels_added)" = needs-human:review ]'
expect "pass, green: agent-qa success" '[ "$(status_set)" = state=success ]'

# A pass with protected-paths failing is a person's call, not a revise round.
new_case; verdict pass
checks '[{"name":"ci / test","bucket":"pass"},{"name":"risk / protected-paths","bucket":"fail"}]' 1
publish
expect "protected-paths: blocked, not revise" '[ "$(labels_added)" = needs-human:blocked ]'
expect "protected-paths: names the check and allow:risk-2" 'comment | grep -q "\`risk / protected-paths\`.*allow:risk-2"'
expect "protected-paths: agent-qa failure, saying QA passed" \
  '[ "$(status_set)" = state=failure ] && grep -q "QA passed; a required check needs a person" "$CALLS"'
expect "protected-paths: no passing check named" '! comment | grep -q "ci / test"'

# A pass with spec-pin failing: re-approve.
new_case; verdict pass; checks '[{"name":"spec / pin","bucket":"fail"}]' 1
publish
expect "spec-pin: blocked, re-approve with agent:build" '[ "$(labels_added)" = needs-human:blocked ] && comment | grep -q "\`spec / pin\`.*agent:build"'

# A pass with only an ordinary check failing keeps the revise path (and the CI fixer's):
# blocking here would silence the fixer, which stays quiet on a blocked PR.
new_case; verdict pass; checks '[{"name":"ci / test","bucket":"fail"},{"name":"ci / lint","bucket":"cancel"}]' 1
publish
expect "ordinary failure: agent:revise, not blocked" '[ "$(labels_added)" = agent:revise ]'
expect "ordinary failure: agent-qa failure, saying QA passed" '[ "$(status_set)" = state=failure ] && grep -q "QA passed; required checks failing" "$CALLS"'

# A gated check and an ordinary one: a person, and both named.
new_case; verdict pass; checks '[{"name":"ci / test","bucket":"fail"},{"name":"risk / protected-paths","bucket":"fail"}]' 1
publish
expect "mixed: blocked, both named" '[ "$(labels_added)" = needs-human:blocked ] && comment | grep -q "\`ci / test\`: also failing" && comment | grep -q "\`risk / protected-paths\`"'

# QA asked for again on the same commit: its own earlier agent-qa failure doesn't count.
new_case; verdict pass
checks '[{"name":"agent-qa","bucket":"fail"},{"name":"risk / protected-paths","bucket":"pass"},{"name":"ci / test","bucket":"pass"}]' 1
publish
expect "re-run, same commit: own agent-qa failure ignored, merge gate" '[ "$(labels_added)" = needs-human:review ] && [ "$(status_set)" = state=success ]'

# A required check still pending at the time limit is stuck, which only a person can clear.
new_case; verdict pass; checks '[{"name":"risk / protected-paths","bucket":"pending"}]' 8
CHECKS_WAIT_SECONDS=0 publish
expect "pending past the limit: a person, named as stuck" '[ "$(labels_added)" = needs-human:blocked ] && comment | grep -q "still pending.*didn.t finish"'

# Names that only look like the gated checks don't count as them.
new_case; verdict pass; checks '[{"name":"lint / spec-pinning","bucket":"fail"},{"name":"docs / protected-paths-doc","bucket":"fail"}]' 1
publish
expect "look-alike names: not gated, revise" '[ "$(labels_added)" = agent:revise ]'

# The checks can't be read at all: never the merge gate.
new_case; verdict pass; fx "pr_checks" 'not json'; fx_exit "pr_checks" 1
publish
expect "unreadable checks: not the merge gate" '[ "$(labels_added)" = agent:revise ] && [ "$(status_set)" = state=failure ]'

# Changes needed, under the round limit: back to the builder, whatever CI says.
new_case; verdict "changes needed"; checks '[{"name":"risk / protected-paths","bucket":"fail"}]' 1
EVENTS='[{"event":"labeled","label":{"name":"agent:qa"},"actor":{"login":"router[bot]"},"created_at":"2026-11-01T00:00:00Z"}]'
publish
expect "changes, round 1: agent:revise" '[ "$(labels_added)" = agent:revise ] && [ "$(status_set)" = state=failure ]'

# Changes needed at the round limit: a person.
new_case; verdict "changes needed"; checks '[]' 0
EVENTS='[{"event":"labeled","label":{"name":"agent:qa"},"actor":{"login":"router[bot]"},"created_at":"2026-11-01T00:00:00Z"},
         {"event":"labeled","label":{"name":"agent:qa"},"actor":{"login":"router[bot]"},"created_at":"2026-11-02T00:00:00Z"},
         {"event":"labeled","label":{"name":"agent:qa"},"actor":{"login":"router[bot]"},"created_at":"2026-11-03T00:00:00Z"}]'
publish
expect "changes, round 3: blocked at the limit" '[ "$(labels_added)" = needs-human:blocked ] && comment | grep -q "3 QA rounds without a pass"'
unset EVENTS

[ "$fail" = 0 ] && echo "qa publish: all cases pass"
exit "$fail"
