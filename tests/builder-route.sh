#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# builder.yml's route step: recording a person's approval of the spec (agent:build), and
# refusing one the branch may have moved under, including a push in the label's own second.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/builder.yml
step="Record the approval"
export EVENT=issues ISSUE=5 SENDER=admin1 SPEC_DIR=docs/specs HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=true HAS_ROUTER_KEY=true GH_TOKEN=t BRANCH='' PR=''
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
approve() { # $1 the branch's last push time, $2 the label's time, $3 the sender's role, $4 the push's head
  fx "repos/o/r/collaborators/$SENDER/permission" "{\"role_name\":\"${3:-admin}\"}"
  fx "repos/o/r/issues/5/events?per_page=100" "[{\"event\":\"labeled\",\"label\":{\"name\":\"agent:build\"},\"actor\":{\"login\":\"$SENDER\"},\"created_at\":\"$2\"}]"
  fx "repos/o/r/activity?ref=refs/heads/agent/issue-5&per_page=1" "[{\"after\":\"${4:-$SHA}\",\"timestamp\":\"$1\"}]"
  [ -e "$FX/issue_view.json" ] || fx "issue_view" '{"state":"OPEN","labels":[]}'
  [ -e "$FX/pr_list.json" ] || fx "pr_list" '[]'
  run_step "$wf" "$step"
}
recorded() { jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS" | grep -q '^<!-- agent:spec-approved v1 sha='"$SHA"; }
refused() { # $1 the reason the refusal must give
  [ "$rc" = 0 ] && grep -qx go=false "$T/output" \
    && jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS" | grep -q "Build not started:.*$1"; }

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "push before the label: approved, recorded with the head" '[ "$rc" = 0 ] && recorded && grep -qx go=true "$T/output"'
expect "the branch is fetched with the job's token, not anonymously" 'fetched_with_token'

new_case; repo
approve 2026-11-27T10:05:00Z 2026-11-27T10:05:00Z
expect "push in the label's own second: refused as changed" 'refused "changed after" && ! recorded'

new_case; repo
approve 2026-11-27T10:06:00Z 2026-11-27T10:05:00Z
expect "push after the label: refused as changed" 'refused "changed after" && ! recorded'

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z write
expect "write role: refused, label taken back" 'refused "role: write" && ! recorded && grep -q "remove-label\", \"agent:build" "$CALLS"'

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z maintain
expect "maintain role: approved" 'recorded'

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z admin 0123456789abcdef0123456789abcdef01234567
expect "last push isn't the branch's head: refused as changed" 'refused "changed after" && ! recorded'

new_case; repo
approve 2026-11-27T10:05:00.500Z 2026-11-27T10:05:00Z
expect "fractional push in the label's second: still refused" 'refused "changed after" && ! recorded'

new_case; repo
fx "repos/o/r/collaborators/$SENDER/permission" '{"role_name":"admin"}'
fx "repos/o/r/issues/5/events?per_page=100" '[]'; fx "repos/o/r/activity?ref=refs/heads/agent/issue-5&per_page=1" '[]'
fx "issue_view" '{"state":"OPEN","labels":[]}'; fx "pr_list" '[]'; run_step "$wf" "$step"
expect "no label event or push in the logs: refused (fails closed)" 'refused "couldn.t confirm" && ! recorded'

# A re-added agent:build on work already built: refused, unless something is blocked.
new_case; repo; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"needs-human:review"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "already built (at the merge gate): refused" 'refused "already built: its pull request is at .needs-human:review." && ! recorded'
new_case; repo; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"agent:qa"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "already built (in QA): refused" 'refused "already built" && ! recorded'
new_case; repo; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"needs-human:review"},{"name":"needs-human:blocked"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "built but the PR is blocked: a restart, approved" 'recorded'
new_case; repo; fx "issue_view" '{"state":"OPEN","labels":[{"name":"needs-human:blocked"}]}'; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"agent:qa"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "built but the issue is blocked: a restart, approved" 'recorded'
new_case; repo; fx "pr_list" '[{"isCrossRepository":true,"labels":[{"name":"needs-human:review"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "a fork's PR at the merge gate doesn't count: approved" 'recorded'
new_case; repo; fx "issue_view" '{"state":"CLOSED","labels":[]}'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "closed issue: refused" 'refused "is closed" && ! recorded'

[ "$fail" = 0 ] && echo "builder route: all cases pass"
exit "$fail"
