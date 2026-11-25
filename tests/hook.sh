#!/usr/bin/env bash
# The guard hook blocks risk:2 edits unless ALLOW_RISK2=1, and allows everything else.
set -uo pipefail
root="$(cd "$(dirname "$0")/../starter" && pwd)"
hook="$root/.claude/hooks/guard-paths.sh"
fail=0
run() { # path allow expected-exit
  out=$(jq -n --arg p "$root/$1" '{tool_input: {file_path: $p}}' | CLAUDE_PROJECT_DIR="$root" ALLOW_RISK2="$2" bash "$hook" 2>&1)
  code=$?
  if [ "$code" != "$3" ]; then echo "FAIL $1 (ALLOW_RISK2=$2): exit $code, want $3: $out"; fail=1; fi
}
run src/payments/charge.go 0 2
run src/payments/charge.go 1 0
run .github/workflows/ci.yml 0 2
run src/app/main.go 0 0
run docs/specs/issue-1.md 0 0
[ "$fail" = 0 ] && echo "guard hook: all cases pass"
exit "$fail"
