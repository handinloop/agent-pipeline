#!/usr/bin/env bash
# The starter callers and README's example pin the newest release in CHANGELOG.md (the
# first `## X.Y.Z` heading), so a tagged release's starter pins itself. v0.4.0 and v0.5.0
# shipped a starter pinning @v0.3.0.
set -euo pipefail
# Usage: tests/release.sh [root]   (root: the tree to check; default this repository)
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
# A suffix such as `## 0.6.0-rc1` is not a release heading; `## 0.1.0 (note)` is.
ver=$({ grep -m1 -oE '^## [0-9]+\.[0-9]+\.[0-9]+( |$)' "$root/CHANGELOG.md" || true; } | cut -c4- | tr -d ' ')
[ -n "$ver" ] || { echo "FAIL: no '## X.Y.Z' heading in CHANGELOG.md"; exit 1; }
v="${ver//./\\.}"   # for a regex
fail=0
while IFS= read -r line; do
  echo "FAIL: pins something other than @v$ver: $line"; fail=1
done < <(grep -rnoE 'handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml@[^ ]+' \
          "$root/starter/.github/workflows" "$root/README.md" | { grep -v "@v$v\$" || true; })
n=$({ grep -rlE "handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml@v$v\b" "$root/starter/.github/workflows" || true; } | wc -l)
total=$({ grep -rlE 'handinloop/agent-pipeline/\.github/workflows/' "$root/starter/.github/workflows" || true; } | wc -l)
[ "$n" = "$total" ] && [ "$total" -gt 0 ] || { echo "FAIL: $n of $total starter callers pin @v$ver"; fail=1; }
grep -qF "such as \`@v$ver\`" "$root/README.md" || { echo "FAIL: README's pinning sentence doesn't name @v$ver"; fail=1; }
[ "$fail" = 0 ] && echo "release pins: all cases pass (v$ver)"
exit "$fail"
