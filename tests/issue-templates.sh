#!/usr/bin/env bash
# shellcheck disable=SC2016  # backticks in the sample templates are Markdown, not command substitution
# The issue templates name no release (`vX.Y.Z`): nothing rewrites them at a release, so an
# example version goes stale. The bug report's "Release" example was bumped by hand from
# v0.3.0 to v0.5.0 to v0.6.0, and was stale again by v0.7.0. Kept out of tests/release.sh,
# which release.yml runs on a release commit: a form's example shouldn't stop a tag.
# Usage: tests/issue-templates.sh [root]   (root: the tree to check; default this repository)
set -euo pipefail
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
dir="$root/.github/ISSUE_TEMPLATE"
[ -d "$dir" ] || { echo "issue templates: none to check"; exit 0; }
fail=0
while IFS= read -r hit; do
  echo "FAIL: names a release, which goes stale: ${hit#"$root/"} (describe the form instead, e.g. \`vX.Y.Z\`)"; fail=1
done < <(grep -rnE '\bv[0-9]+\.[0-9]+\.[0-9]+\b' "$dir" || true)
# The check itself: a template that names a release must fail, and the form `vX.Y.Z` must not.
if [ -z "${1:-}" ]; then
  t=$(mktemp -d); mkdir -p "$t/.github/ISSUE_TEMPLATE"
  printf 'description: e.g. `v1.2.3`\n' > "$t/.github/ISSUE_TEMPLATE/a.yml"
  if bash "$0" "$t" > /dev/null; then echo "FAIL: the check passes a template naming v1.2.3"; fail=1; fi
  printf 'description: e.g. `vX.Y.Z` or a SHA\n' > "$t/.github/ISSUE_TEMPLATE/a.yml"
  bash "$0" "$t" > /dev/null || { echo "FAIL: the check fails the form vX.Y.Z"; fail=1; }
  rm -rf "$t"
fi
[ "$fail" = 0 ] && echo "issue templates: all cases pass"
exit "$fail"
