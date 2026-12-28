#!/bin/bash
# Puts the committed site/ folder on https://animcursor.noomz.space.
#
#   scripts/publish-site.sh
#
# GitHub Pages serves the gh-pages branch, which holds nothing but that folder.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ -z "$(git status --porcelain -- site)" ]] || { echo "Commit your changes in site/ first." >&2; exit 1; }
scripts/site-shader.py
git diff --quiet -- site || { echo "site/toys/shader.js was out of date. Commit the new one first." >&2; exit 1; }

parent=()
if git fetch --quiet origin gh-pages 2>/dev/null; then parent=(-p FETCH_HEAD); fi
commit="$(git commit-tree "HEAD:site" ${parent[@]+"${parent[@]}"} -m "Publish the site from $(git rev-parse --short HEAD)")"
git push origin "$commit:refs/heads/gh-pages"
