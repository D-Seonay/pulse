#!/bin/sh
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"
# SwiftLint at the version pinned in .swiftlint-version, the same as the GitHub CI: `brew install swiftlint` used to
# take the latest.
tools="$HOME/.pulse-ci-tools"
scripts/install-swiftlint.sh "$tools"
"$tools/swiftlint" lint --strict
