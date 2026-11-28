#!/usr/bin/env bash
# Every git fetch in a workflow goes through its fetch() helper, which sends the job's token:
# the checkouts keep no credentials (persist-credentials: false), and a private repository
# refuses an anonymous fetch. On handinloop/books the builder refused every approval as
# "no branch agent/issue-150" for this. builder-route.sh and ci-fixer-route.sh check the
# token reaches the fetch; this checks no workflow fetches any other way.
# shellcheck disable=SC2016  # the pattern matches the helper's literal text
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fail=0
for wf in "$root"/.github/workflows/*.yml; do
  name=${wf#"$root/"}
  while IFS= read -r line; do
    echo "FAIL: $name fetches without the job's token: $line"; fail=1
  done < <(grep -nE '\bgit +(-[^ ]+ +)*(fetch|pull|clone|ls-remote)\b' "$wf" \
             | grep -vE 'GIT_CONFIG_VALUE_0="AUTHORIZATION: basic \$auth" git fetch "\$@"$|^[0-9]+: *#' || true)
  # A workflow that uses fetch() defines it.
  if grep -qE '^ +fetch --' "$wf" && ! grep -qE '^ +fetch\(\) \{' "$wf"; then
    echo "FAIL: $name calls fetch() without defining it"; fail=1
  fi
done
[ "$fail" = 0 ] && echo "fetch-auth: all cases pass"
exit "$fail"
