#!/usr/bin/env bash
# Create or update the pipeline's labels on a repository.
# Usage: scripts/create-labels.sh owner/repo [labels.json]
set -euo pipefail
repo=${1:?usage: create-labels.sh owner/repo [labels.json]}
file=${2:-"$(dirname "$0")/../starter/labels.json"}
jq -c '.[]' "$file" | while read -r l; do
  name=$(jq -r .name <<< "$l"); color=$(jq -r .color <<< "$l"); desc=$(jq -r .description <<< "$l")
  gh label create "$name" -R "$repo" --color "$color" --description "$desc" --force
done
