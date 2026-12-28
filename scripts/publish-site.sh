#!/bin/bash
# Puts the committed site/ folder on https://animcursor.noomz.space.
#
#   scripts/publish-site.sh
#
# GitHub Pages serves the gh-pages branch, which holds nothing but that folder.
set -euo pipefail
cd "$(dirname "$0")/.."

check() {
  local changes
  changes="$(git status --porcelain -- site)"
  [[ -z "$changes" ]] || { printf 'Commit these changes in site/ first:\n%s\n' "$changes" >&2; exit 1; }
}
check
scripts/site-shader.py
check # The committed shader may be out of date.

parent=()
found=0
git ls-remote --exit-code --heads origin refs/heads/gh-pages >/dev/null || found=$?
case $found in
  0) git fetch --quiet origin refs/heads/gh-pages; parent=(-p "$(git rev-parse FETCH_HEAD)") ;;
  2) ;; # The first time, there is no such branch.
  *) echo "Cannot reach origin." >&2; exit 1 ;;
esac
commit="$(git commit-tree "HEAD:site" ${parent[@]+"${parent[@]}"} -m "Publish the site from $(git rev-parse --short HEAD)")"
git push origin "$commit:refs/heads/gh-pages"
