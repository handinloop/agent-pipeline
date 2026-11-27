#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# builder.yml's publish step: the workflow-changes comment's fence, and why a run stopped.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/builder.yml
step="Hand on to QA, or stop"
export N=5 RESULT HEAD_BEFORE=aaa EVENT=issues GH_TOKEN=t ROUTER_TOKEN=rt
publish() { # $1 result; leaves .agent-out files from the caller in $T/out
  RESULT=$1
  fx "pr_list" '[{"number":9,"isCrossRepository":false}]'
  fx "repos/o/r/actions/runs/7/attempts/1/jobs?per_page=100" \
    '{"jobs":[{"id":101,"name":"builder / route"},{"id":102,"name":"builder / build"}]}'
  run_step "$wf" "$step"
}
comment_on() { jq -r --arg n "$1" 'select(.args[0:3] == ["pr","comment",$n] or .args[0:3] == ["issue","comment",$n])
  | (if .stdin != "" then .stdin else (.args | index("--body-file")) as $i | .args[$i+1] end)' "$CALLS"; }

# A diff of a Markdown file whose context holds a bare ``` line, and one of ```` (four).
new_case; mkdir -p "$T/out"
cat > "$T/out/workflow-changes.diff" <<'DIFF'
diff --git a/.github/workflows/ci.yml b/.github/workflows/ci.yml
--- a/.github/workflows/ci.yml
+++ b/.github/workflows/ci.yml
@@ -1,3 +1,3 @@
 # Example:
 ````
-name: ci
+name: ci2
DIFF
publish success
body=$(cat "$T/changes.md")
expect "changes: posted on the PR by the publish job" 'grep -q "\"pr\", \"comment\", \"9\"" "$CALLS"'
expect "changes: marker first" '[ "$(head -1 <<< "$body")" = "<!-- agent:workflow-changes v1 -->" ]'
expect "changes: fence longer than any backtick run in the diff" 'grep -qx "\`\`\`\`\`diff" <<< "$body" && grep -qx "\`\`\`\`\`" <<< "$body"'
expect "changes: the diff verbatim inside the fence" \
  'diff <(awk "/^\`\`\`\`\`diff\$/{f=1;next} /^\`\`\`\`\`\$/{f=0} f" <<< "$body") "$T/out/workflow-changes.diff"'
expect "changes: stops, pointing at the comment" 'grep -q "workflow-changes comment on #9" "$CALLS" && grep -q "needs-human:blocked" "$CALLS"'

# A short diff still gets a three-backtick fence.
new_case; mkdir -p "$T/out"; printf 'diff --git a/x b/x\n+y\n' > "$T/out/workflow-changes.diff"
publish success
expect "changes: at least three backticks" 'grep -qx "\`\`\`diff" "$T/changes.md"'

# With no PR, the comment goes on the issue and says apply-patch can't land it.
new_case; mkdir -p "$T/out"; printf 'diff --git a/x b/x\n+y\n' > "$T/out/workflow-changes.diff"
RESULT=success; fx "pr_list" '[]'; run_step "$wf" "$step"
expect "no PR: on the issue, by hand" 'grep -q "\"issue\", \"comment\", \"5\"" "$CALLS" && grep -q "apply-patch. can.t land it" "$T/changes.md"'
# A diff too long for a comment points at the artifact, and the run still stops cleanly.
new_case; mkdir -p "$T/out"; { echo 'diff --git a/x b/x'; for i in $(seq 4000); do echo "+line $i padding padding padding"; done; } > "$T/out/workflow-changes.diff"
publish success
expect "huge diff: artifact pointer, still blocked" '[ "$rc" = 0 ] && grep -q "too long for a comment" "$T/changes.md" && grep -q needs-human:blocked "$CALLS"'

# A lost runner and a timeout are named, from the agent job's annotations.
new_case
fx "repos/o/r/check-runs/102/annotations" '[{"message":"The self-hosted runner: agent-7 lost communication with the server. Verify the machine is running."}]'
publish failure
expect "lost runner: named, no log to read" 'grep -q "lost its runner part way" "$CALLS" && grep -q "agent-7 lost communication" "$CALLS" && ! grep -q "Read the run.s log" "$CALLS"'
new_case
fx "repos/o/r/check-runs/102/annotations" '[{"message":"The job running on runner x has exceeded the maximum execution time of 60 minutes."}]'
publish cancelled
expect "timeout: named" 'grep -q "hit its time limit" "$CALLS"'
# A cancel can carry "received a shutdown signal" too: not a lost runner.
new_case
fx "repos/o/r/check-runs/102/annotations" '[{"message":"The runner has received a shutdown signal."}]'
publish cancelled
expect "cancel with a shutdown signal: generic" 'grep -q "ended: cancelled" "$CALLS" && ! grep -q "lost its runner" "$CALLS"'
# Annotations that can't be read: the generic text, and the run still stops.
new_case
publish failure
expect "unreadable annotations: generic, still blocked" '[ "$rc" = 0 ] && grep -q "ended: failure. Read the run.s log" "$CALLS" && grep -q needs-human:blocked "$CALLS"'

[ "$fail" = 0 ] && echo "builder publish: all cases pass"
exit "$fail"
