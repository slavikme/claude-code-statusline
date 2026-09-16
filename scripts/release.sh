#!/usr/bin/env bash
# Tags and publishes a GitHub release for the version declared in statusline-command.sh.
#
# Preconditions (checked): on main, clean tree, up to date with origin, CHANGELOG has a
# "## [X.Y.Z]" section for the version, tag vX.Y.Z does not exist yet.
# Release notes are the CHANGELOG section for that version.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

GIT="${GIT:-git}"
ver=$(grep -m1 '^STATUSLINE_VERSION=' statusline-command.sh | cut -d'"' -f2)
tag="v$ver"

[ -n "$ver" ] || { echo "could not read STATUSLINE_VERSION" >&2; exit 1; }
[ "$($GIT rev-parse --abbrev-ref HEAD)" = "main" ] || { echo "not on main" >&2; exit 1; }
[ -z "$($GIT status --porcelain)" ] || { echo "working tree not clean" >&2; exit 1; }
$GIT fetch -q origin main
[ "$($GIT rev-parse HEAD)" = "$($GIT rev-parse origin/main)" ] || { echo "main is not in sync with origin/main" >&2; exit 1; }
grep -q "^## \[$ver\]" CHANGELOG.md || { echo "CHANGELOG.md has no section for $ver" >&2; exit 1; }
if $GIT rev-parse -q --verify "refs/tags/$tag" >/dev/null; then echo "tag $tag already exists" >&2; exit 1; fi

notes=$(awk -v v="$ver" '
  $0 ~ "^## \\[" v "\\]" { on=1; next }
  on && /^## \[/ { exit }
  on { print }
' CHANGELOG.md | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')

$GIT tag -a "$tag" -m "Release $tag"
$GIT push origin "$tag"
gh release create "$tag" --title "$tag" --notes "$notes"
echo "Released $tag"
