#!/usr/bin/env bash
set -euo pipefail

destination=$1
pattern=$2
endpoint="repos/$GITHUB_REPOSITORY/actions"
files=$(gh api --paginate "$endpoint/runs/$GITHUB_RUN_ID/artifacts" \
  --jq '.artifacts[] | select(.expired == false) | [.name, .id, .digest] | @tsv')
archive=$(mktemp)
trap 'unlink "$archive"' EXIT
found=false

while IFS=$'\t' read -r name id digest; do
  [[ "$name" == $pattern ]] || continue
  [[ "$name" =~ ^[a-z0-9-]+$ && "$digest" =~ ^sha256:[a-f0-9]{64}$ ]]
  gh api "$endpoint/artifacts/$id/zip" > "$archive"
  printf '%s  %s\n' "${digest#sha256:}" "$archive" | sha256sum --check --status
  python3 -m zipfile -e "$archive" "$destination/$name"
  found=true
done <<< "$files"

if [[ "$found" == false && "${3:-required}" == required ]]; then
  echo "No workflow artifact matching $pattern" >&2
  exit 1
fi
