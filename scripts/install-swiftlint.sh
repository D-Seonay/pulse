#!/bin/sh
# Installs SwiftLint at the version pinned in .swiftlint-version, without Homebrew: `brew install swiftlint` takes the
# latest version, and a rule added by a new version breaks `swiftlint lint --strict` without a single line of the
# repository having changed. Used by the GitHub CI (.github/workflows/ci.yml) and by Xcode Cloud
# (ci_scripts/ci_post_clone.sh).
#
# Usage: scripts/install-swiftlint.sh <directory>
# Downloads the universal binary published by SwiftLint, checks its digest, and puts `swiftlint` in <directory>.
# To change the version: put it in .swiftlint-version and replace the digest below with the one of
# portable_swiftlint.zip (the "digest" field of `gh api repos/realm/SwiftLint/releases/tags/<version>`), then install
# the same version on your machine (`make lint` warns when it differs).
set -eu

# SHA-256 digest of portable_swiftlint.zip for the version in .swiftlint-version (0.65.1).
SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0

root=$(cd "$(dirname "$0")/.." && pwd)
version=$(tr -d '[:space:]' < "$root/.swiftlint-version")
destination="${1:?usage: scripts/install-swiftlint.sh <directory>}"

if [ -x "$destination/swiftlint" ] && [ "$("$destination/swiftlint" version)" = "$version" ]; then
	echo "SwiftLint $version is already in $destination."
	exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl --fail --silent --show-error --location --retry 3 \
	--output "$work/swiftlint.zip" \
	"https://github.com/realm/SwiftLint/releases/download/$version/portable_swiftlint.zip"

found=$(shasum -a 256 "$work/swiftlint.zip" | cut -d ' ' -f 1)
if [ "$found" != "$SHA256" ]; then
	echo "error: unexpected digest for SwiftLint $version ($found instead of $SHA256)." >&2
	exit 1
fi

mkdir -p "$destination"
unzip -q -o "$work/swiftlint.zip" swiftlint -d "$destination"
chmod +x "$destination/swiftlint"

installed=$("$destination/swiftlint" version)
if [ "$installed" != "$version" ]; then
	echo "error: the installed binary is version $installed, not $version." >&2
	exit 1
fi
echo "SwiftLint $version installed in $destination."
