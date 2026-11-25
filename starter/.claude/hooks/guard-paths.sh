#!/usr/bin/env bash
# Early warning only: blocks Edit/Write on risk:2 paths unless the workflow exported
# ALLOW_RISK2=1 (the builder does so when the issue carries the human-set allow:risk-2).
# Changes made through Bash (make, git, npm) bypass this hook; the required
# protected-paths check catches those.
set -uo pipefail
input=$(cat)
path=$(jq -r '.tool_input.file_path // empty' <<< "$input")
[ -n "$path" ] || exit 0
rel=${path#"$CLAUDE_PROJECT_DIR"/}
list="$CLAUDE_PROJECT_DIR/.claude/risk2-paths.txt"
[ -f "$list" ] || exit 0
if [ "${ALLOW_RISK2:-0}" != "1" ] && grep -Eqf "$list" <<< "$rel"; then
  echo "Blocked: $rel is a risk:2 path. Write the escalation file and ask a person for allow:risk-2." >&2
  exit 2   # exit code 2 blocks the tool call and returns this message to the agent
fi
exit 0
