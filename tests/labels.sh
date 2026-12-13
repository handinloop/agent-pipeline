#!/usr/bin/env bash
# Every starter label must be one GitHub accepts. GitHub refuses a description over 100
# characters, and scripts/create-labels.sh stops at the first label it can't create, so one
# long description left that label and every label after it uncreated. v0.8.0's
# resolve-conflict description was 107.
# Usage: tests/labels.sh [labels.json]   (default: this repository's starter/labels.json)
set -euo pipefail
file="${1:-$(cd "$(dirname "$0")/.." && pwd)/starter/labels.json}"
[ -f "$file" ] || { echo "FAIL: no such file: $file"; exit 1; }
# A malformed file must fail, not pass as "nothing too long": a missing name or description
# reads as null, whose length is 0, and create-labels.sh would then create a label called
# "null". An empty file, [] or an object of labels would pass the size check below too.
jq -e 'type == "array" and length > 0
  and all(.[]; type == "object" and ([.name, .description, .color] | all(type == "string")))' \
  "$file" > /dev/null 2>&1 || {
  echo "FAIL: $file must be a non-empty JSON array of labels, each with a string name, description and color"
  exit 1
}
# jq counts characters, as GitHub does, not bytes.
bad=$(jq -r '.[] | select((.description | length) > 100 or (.name | length) > 50
  or (.color | test("^[0-9a-fA-F]{6}$") | not))
  | "\(.name): name \(.name | length), description \(.description | length), color \(.color)"' "$file")
if [ -n "$bad" ]; then
  echo "FAIL: labels GitHub would refuse (name over 50, description over 100, or a color that isn't 6 hex digits):"
  echo "$bad"
  exit 1
fi
echo "labels: $(jq length "$file") ok"
