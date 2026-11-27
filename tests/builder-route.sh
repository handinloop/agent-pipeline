#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# builder.yml's route step: recording a person's approval of the spec (agent:build), and
# refusing one the branch may have moved under, including a push in the label's own second.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/builder.yml
step="Record the approval"
export EVENT=issues ISSUE=5 SENDER=admin1 SPEC_DIR=docs/specs HAS_OAUTH=true HAS_KEY=false GH_TOKEN=t BRANCH='' PR=''
repo() { # origin has agent/issue-5 with the spec; SHA is its head
  local o="$T/origin.git" w="$T/work"
  git init -q --bare "$o"
  git -C "$w" init -q -b main
  git -C "$w" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  git -C "$w" remote add origin "$o"
  git -C "$w" -c push.negotiate=false push -q origin main
  git -C "$w" checkout -q -b agent/issue-5
  mkdir -p "$w/docs/specs"; echo "# Spec: #5" > "$w/docs/specs/issue-5.md"
  git -C "$w" add docs && git -C "$w" -c user.name=t -c user.email=t@t commit -q -m spec
  git -C "$w" -c push.negotiate=false push -q origin agent/issue-5
  git -C "$w" checkout -q main
  SHA=$(git -C "$w" rev-parse agent/issue-5)
}
approve() { # $1 the branch's last push time, $2 the label's time, $3 the sender's role
  fx "repos/o/r/collaborators/$SENDER/permission" "{\"role_name\":\"${3:-admin}\"}"
  fx "repos/o/r/issues/5/events?per_page=100" "[{\"event\":\"labeled\",\"label\":{\"name\":\"agent:build\"},\"actor\":{\"login\":\"$SENDER\"},\"created_at\":\"$2\"}]"
  fx "repos/o/r/activity?ref=refs/heads/agent/issue-5&per_page=1" "[{\"after\":\"$SHA\",\"timestamp\":\"$1\"}]"
  fx "issue_view" '{"labels":[]}'
  run_step "$wf" "$step"
}
recorded() { jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS" | grep -q '^<!-- agent:spec-approved v1 sha='"$SHA"; }
refused() { jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS" | grep -q "Build not started"; }

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "push before the label: approved, recorded with the head" '[ "$rc" = 0 ] && recorded && grep -qx go=true "$T/output"'

new_case; repo
approve 2026-11-27T10:05:00Z 2026-11-27T10:05:00Z
expect "push in the label's own second: refused" '[ "$rc" = 0 ] && refused && ! recorded && grep -qx go=false "$T/output"'

new_case; repo
approve 2026-11-27T10:06:00Z 2026-11-27T10:05:00Z
expect "push after the label: refused" 'refused && ! recorded'

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z write
expect "write role: refused, label taken back" 'refused && ! recorded && grep -q "remove-label\", \"agent:build" "$CALLS"'

[ "$fail" = 0 ] && echo "builder route: all cases pass"
exit "$fail"
