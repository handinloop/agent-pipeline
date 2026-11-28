#!/usr/bin/env bash
# The starter callers and README's example pin the newest release in CHANGELOG.md (the
# first `## X.Y.Z` heading), so a tagged release's starter pins itself. v0.4.0 and v0.5.0
# shipped a starter pinning @v0.3.0.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
ver=$(grep -m1 -oE '^## [0-9]+\.[0-9]+\.[0-9]+' "$root/CHANGELOG.md" | cut -c4-)
[ -n "$ver" ] || { echo "FAIL: no '## X.Y.Z' heading in CHANGELOG.md"; exit 1; }
fail=0
while IFS= read -r line; do
  echo "FAIL: pins something other than @v$ver: $line"; fail=1
done < <(grep -rnoE 'handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml@[^ ]+' \
          "$root/starter/.github/workflows" "$root/README.md" | grep -v "@v$ver\$" || true)
n=$(grep -rlE "handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml@v$ver" "$root/starter/.github/workflows" | wc -l)
total=$(grep -rlE 'handinloop/agent-pipeline/\.github/workflows/' "$root/starter/.github/workflows" | wc -l)
[ "$n" = "$total" ] && [ "$total" -gt 0 ] || { echo "FAIL: $n of $total starter callers pin @v$ver"; fail=1; }
grep -q "such as \`@v$ver\`" "$root/README.md" || { echo "FAIL: README's pinning sentence doesn't name @v$ver"; fail=1; }
[ "$fail" = 0 ] && echo "release pins: all cases pass (v$ver)"
exit "$fail"
