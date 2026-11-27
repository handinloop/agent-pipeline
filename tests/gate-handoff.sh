#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# gate-handoff.yml: who may open the merge gate, what the merge handoff says, and which
# stalled items get a reminder.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/gate-handoff.yml
files='[{"filename":"docs/specs/issue-5.md","additions":40,"deletions":0},
        {"filename":"src/app.go","additions":380,"deletions":12},
        {"filename":".github/workflows/ci.yml","additions":2,"deletions":1},
        {"filename":"src/pay`ments`/x.go","additions":1,"deletions":0,"previous_filename":"src/payments/x.go"}]'
handoff() { # sender type -> runs the Hand off step on PR 9 for needs-human:review
  new_case
  mkdir -p "$T/work/.claude"; printf '^\\.github/\n\n# protected\n(^|/)payments/\n' > "$T/work/.claude/risk2-paths.txt"
  fx "repos/o/r/collaborators/alice/permission" '{"role_name":"maintain"}'
  fx "repos/o/r/collaborators/bob/permission" '{"role_name":"write"}'
  fx "repos/o/r/pulls/9/files?per_page=100" "$files"
  NUM=9 IS_PR=true LABEL=needs-human:review SENDER=$1 SENDER_TYPE=$2 OWNER=carol ROUTER_SLUG=acme-router
  R2=.claude/risk2-paths.txt SIZE=400 SPEC_DIR=docs/specs
  run_step "$wf" "Hand off"
}
export NUM IS_PR LABEL SENDER SENDER_TYPE OWNER ROUTER_SLUG R2 SIZE SPEC_DIR HOURS

# The router App opens the merge gate, and the handoff states size and protected paths.
handoff 'acme-router[bot]' Bot
body=$(jq -r 'select(.args | index("repos/o/r/issues/9/comments")) | .stdin' "$CALLS")
expect "router: handoff posted" '[ "$rc" = 0 ] && grep -q "Waiting on @carol" <<< "$body"'
expect "router: total size" 'grep -qF "**Size:** +423 −13 in 4 files; +383 added outside \`docs/specs/\`." <<< "$body"'
expect "router: not over the limit" '! grep -q "over ~400" <<< "$body"'
expect "router: protected paths, renames by old path, backticks fenced" \
  'grep -qF "**Protected paths changed** (2): \`.github/workflows/ci.yml\`, \`src/payments/x.go\`" <<< "$body"'
expect "router: owner assigned" 'grep -q "assignees" "$CALLS"'

# The builder App can label its own PR: that is not QA's pass, so it is removed.
handoff 'acme-builder[bot]' Bot
expect "builder: label removed" '[ "$rc" = 0 ] && jq -e "select(.args | index(\"DELETE\")) | .args | index(\"repos/o/r/issues/9/labels/needs-human:review\")" "$CALLS" > /dev/null'
expect "builder: says why" 'grep -q "Not a merge gate" "$CALLS" && grep -q "acme-builder\[bot\]" "$CALLS"'
expect "builder: no handoff, no assignee" '! grep -q "Waiting on" "$CALLS" && ! grep -q assignees "$CALLS"'

# A person needs the admin or maintain role to open it.
handoff bob User
expect "write role: removed" 'grep -q "Not a merge gate" "$CALLS"'
handoff alice User
expect "maintainer: handoff" 'grep -q "Waiting on @carol" "$CALLS"'

# Over the size threshold, the handoff says so; a file list that can't be read still hands off.
handoff 'acme-router[bot]' Bot
SIZE=100; : > "$CALLS"; run_step "$wf" "Hand off"
expect "big PR: says so" 'grep -q "over ~100 added lines, more than a merge gate can read closely" "$CALLS"'
rm "$FX"/repos_o_r_pulls_9_files*; : > "$CALLS"
run_step "$wf" "Hand off"
expect "unreadable files: still hands off" '[ "$rc" = 0 ] && grep -q "Waiting on @carol" "$CALLS" && grep -q "couldn.t be read" "$CALLS"'

# Reminders: waiting, a run that died, and an agent PR that lost its label. Nothing else.
new_case
old=2020-01-01T00:00:00Z; new=2999-01-01T00:00:00Z
fx "repos/o/r/issues?state=open&per_page=100" "[
  {\"number\":1,\"updated_at\":\"$old\",\"labels\":[{\"name\":\"needs-human:spec-approval\"}],\"assignees\":[{\"login\":\"carol\"}]},
  {\"number\":2,\"updated_at\":\"$old\",\"labels\":[{\"name\":\"agent:build\"}],\"assignees\":[]},
  {\"number\":3,\"updated_at\":\"$new\",\"labels\":[{\"name\":\"needs-human:blocked\"}],\"assignees\":[]},
  {\"number\":4,\"updated_at\":\"$old\",\"labels\":[{\"name\":\"bug\"}],\"assignees\":[]},
  {\"number\":5,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[]},
  {\"number\":6,\"updated_at\":\"$old\",\"labels\":[{\"name\":\"needs-human:spec-approval\"}],\"assignees\":[]},
  {\"number\":10,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[],\"pull_request\":{}},
  {\"number\":11,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[],\"pull_request\":{}},
  {\"number\":12,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[],\"pull_request\":{}},
  {\"number\":13,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[],\"pull_request\":{}}]"
fx "repos/o/r/pulls?state=open&per_page=100" "[
  {\"number\":10,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[{\"login\":\"dan\"}],\"head\":{\"ref\":\"agent/issue-5\",\"repo\":{\"full_name\":\"o/r\"}}},
  {\"number\":11,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[],\"head\":{\"ref\":\"agent/issue-6\",\"repo\":{\"full_name\":\"o/r\"}}},
  {\"number\":12,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[],\"head\":{\"ref\":\"agent/issue-77\",\"repo\":{\"full_name\":\"fork/r\"}}},
  {\"number\":13,\"updated_at\":\"$old\",\"labels\":[],\"assignees\":[],\"head\":{\"ref\":\"feature/x\",\"repo\":{\"full_name\":\"o/r\"}}}]"
HOURS=48 run_step "$wf" "Remind"
on() { jq -r --arg p "repos/o/r/issues/$1/comments" 'select(.args | index($p)) | .stdin' "$CALLS"; }
expect "remind: ran" '[ "$rc" = 0 ]'
expect "waiting: reminded, to its assignee" 'grep -q "^<!-- gate-stalled --> @carol: this has waited on a person" <<< "$(on 1)"'
expect "running: names the label and the restart" 'grep -qF "at \`agent:build\` for over 48 hours" <<< "$(on 2)"'
expect "lost: an agent PR whose issue carries no stage" 'grep -qF "@dan: this agent pull request" <<< "$(on 10)" && grep -qF "#5" <<< "$(on 10)"'
expect "nothing else (recent, unlabelled, issue at a gate, fork, non-agent branch)" '[ "$(wc -l < "$CALLS")" = 4 ]'
expect "the issue at a gate is reminded once, on the issue" '[ -n "$(on 6)" ] && [ -z "$(on 11)" ]'

[ "$fail" = 0 ] && echo "gate-handoff: all cases pass"
exit "$fail"
