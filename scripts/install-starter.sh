#!/usr/bin/env bash
# Copy the starter kit into a repository checkout without overwriting existing files.
# Usage: scripts/install-starter.sh /path/to/your/repo [--no-jira]
set -euo pipefail
target=${1:?usage: install-starter.sh /path/to/your/repo [--no-jira]}
src="$(cd "$(dirname "$0")/../starter" && pwd)"
[ -d "$target/.git" ] || { echo "$target is not a git checkout" >&2; exit 1; }
cd "$src"
find . -type f ! -name labels.json ! -name CLAUDE.agent-rules.md | sort | while read -r f; do
  if [ "${2:-}" = "--no-jira" ] && [ "$f" = "./.github/workflows/agent-jira.yml" ]; then continue; fi
  dest="$target/${f#./}"
  if [ -e "$dest" ]; then echo "skip   ${f#./} (exists)"; continue; fi
  mkdir -p "$(dirname "$dest")"
  cp "$f" "$dest"
  echo "added  ${f#./}"
done
grep -qx '.agent-out/' "$target/.gitignore" 2>/dev/null || { echo '.agent-out/' >> "$target/.gitignore"; echo "added  .agent-out/ to .gitignore"; }
echo
echo "Next: paste starter/CLAUDE.agent-rules.md into CLAUDE.md, run scripts/create-labels.sh,"
echo "and follow docs/setup.md for the Apps, secrets, variables and branch protection."
