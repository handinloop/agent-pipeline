#!/usr/bin/env bash
# Every agent workflow pins the same claude-code-action commit, with the same comment: the
# default models need the Claude Code version that commit installs, so one workflow left on
# an older pin would run a model its Claude Code doesn't know.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
pins=$(grep -rhoE 'anthropics/claude-code-action@.*' "$root/.github/workflows" | sort | uniq -c)
fail=0
if [ "$(wc -l <<< "$pins")" != 1 ]; then
  echo "FAIL: the workflows pin claude-code-action differently:"; echo "$pins"; fail=1
fi
if grep -vqE '@[0-9a-f]{40} # .+' <<< "$pins"; then
  echo "FAIL: a claude-code-action pin isn't a full commit SHA with its version in a comment:"; echo "$pins"; fail=1
fi
[ "$fail" = 0 ] || exit 1
echo "action pin: all cases pass"
