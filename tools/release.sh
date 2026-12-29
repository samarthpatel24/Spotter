#!/bin/sh
# Usage: tools/release.sh VERSION   (like 0.2.0)
# Cuts a release on this Mac: sets the version, turns "## Unreleased" in CHANGELOG.md into the version and date,
# rebuilds the site, runs the checks, builds and zips the app, then commits and tags. Nothing leaves this Mac: at the
# end it prints the commands that publish it (push, GitHub release, Homebrew tap), for you to run.
set -eu
V=${1:?"say the version: tools/release.sh 0.2.0"}
echo "$V" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "the version looks like 0.2.0"; exit 1; }
cd "$(dirname "$0")/.."
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "commit or stash your changes first"; exit 1; }
! git rev-parse -q --verify "refs/tags/v$V" >/dev/null || { echo "v$V is already tagged"; exit 1; }
grep -q '^## Unreleased$' CHANGELOG.md || { echo "CHANGELOG.md has no \"## Unreleased\" section to release"; exit 1; }

sed -i '' "s/static let current = \"[^\"]*\"/static let current = \"$V\"/" Sources/SpotterCore/Updates.swift
sed -i '' "s/^## Unreleased$/## $V ($(date +%Y-%m-%d))/" CHANGELOG.md
# the release notes: this version's section of the changelog
awk -v h="## $V " 'index($0, h) == 1 { on = 1; next } on && /^## / { exit } on' CHANGELOG.md > ".build/notes-$V.md"
node tools/build-site.mjs >/dev/null
swift test >/dev/null && echo "tests pass"
node tools/check-pages.mjs
tools/build-app.sh release no-install >/dev/null && echo "app built"
rm -f ".build/Spotter-$V.zip"
ditto -c -k --keepParent .build/Spotter.app ".build/Spotter-$V.zip"
git commit -qam "Spotter $V"
git tag "v$V"

R=samarthpatel24/Spotter
cat <<EOF

Spotter $V is committed and tagged here. To publish it:
  git push origin HEAD:main && git push origin v$V
  gh release create v$V .build/Spotter-$V.zip --repo $R --title "Spotter $V" --notes-file .build/notes-$V.md
Then the Homebrew tap (samarthpatel24/homebrew-spotter): set the formula's url to
  https://github.com/$R/archive/refs/tags/v$V.tar.gz
and its sha256 to what this prints:
  curl -sL https://github.com/$R/archive/refs/tags/v$V.tar.gz | shasum -a 256
EOF
