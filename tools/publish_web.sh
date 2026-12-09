#!/bin/sh
# Exports the web version and publishes it on GitHub Pages. The gh-pages branch
# holds a single commit with the exported files, replaced on each publish, so
# old builds do not pile up in the repository.
#   tools/publish_web.sh [path/to/godot]
# Needs a clean working tree, so the published build matches a commit.
set -eu
cd "$(dirname "$0")/.."
GODOT="${1:-${GODOT:-godot}}"

if [ -n "$(git status --porcelain)" ]; then
	echo "Commit your changes first: the published build should match a commit." >&2
	exit 1
fi
rev=$(git rev-parse --short HEAD)

rm -rf build/web
mkdir -p build/web
"$GODOT" --headless --path . --export-release "Web" build/web/index.html

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
cp build/web/* "$out"/
# Serve the files as they are, without a Jekyll build.
touch "$out/.nojekyll"
git -C "$out" init -q -b gh-pages
git -C "$out" add -A
git -C "$out" commit -q -m "Web build of $rev"
git -C "$out" push -q --force "$(git remote get-url origin)" gh-pages
echo "Published the web build of $rev to the gh-pages branch."
