#!/usr/bin/env bash
set -euo pipefail

git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'

case "$1" in
  checkout)
    if git ls-remote --exit-code origin refs/heads/gh-pages >/dev/null; then
      git fetch origin gh-pages
      git worktree add --detach "$SITE" FETCH_HEAD
    else
      git worktree add --orphan -b gh-pages "$SITE"
    fi
    ;;
  push)
    [[ "$GITHUB_REF_NAME" == main ]] || exit 0
    git -C "$SITE" add --all
    if ! git -C "$SITE" diff --cached --quiet; then
      git -C "$SITE" commit -m "$2"
      git -C "$SITE" push origin HEAD:refs/heads/gh-pages
    fi
    ;;
esac
