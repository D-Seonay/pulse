#!/bin/sh
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"
# SwiftLint à la version figée dans .swiftlint-version, la même que la CI GitHub : `brew install swiftlint` prenait la dernière.
tools="$HOME/.pulse-ci-tools"
scripts/install-swiftlint.sh "$tools"
"$tools/swiftlint" lint --strict
