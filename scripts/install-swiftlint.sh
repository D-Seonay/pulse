#!/bin/sh
# Installe SwiftLint à la version figée dans .swiftlint-version, sans Homebrew : `brew install swiftlint` prend la dernière
# version, et une règle ajoutée par une nouvelle version casse `swiftlint lint --strict` sans qu'une ligne du dépôt ait
# changé. Sert à la CI GitHub (.github/workflows/ci.yml) et à Xcode Cloud (ci_scripts/ci_post_clone.sh).
#
# Usage : scripts/install-swiftlint.sh <dossier>
# Télécharge le binaire universel publié par SwiftLint, vérifie son empreinte, et pose `swiftlint` dans <dossier>.
# Pour changer de version : mets-la dans .swiftlint-version et remplace l'empreinte ci-dessous par celle de
# portable_swiftlint.zip (champ « digest » de `gh api repos/realm/SwiftLint/releases/tags/<version>`), puis installe la
# même version sur ton poste (`make lint` prévient si elle diffère).
set -eu

# Empreinte SHA-256 de portable_swiftlint.zip pour la version de .swiftlint-version (0.65.1).
SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0

root=$(cd "$(dirname "$0")/.." && pwd)
version=$(tr -d '[:space:]' < "$root/.swiftlint-version")
destination="${1:?usage : scripts/install-swiftlint.sh <dossier>}"

if [ -x "$destination/swiftlint" ] && [ "$("$destination/swiftlint" version)" = "$version" ]; then
	echo "SwiftLint $version est déjà dans $destination."
	exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl --fail --silent --show-error --location --retry 3 \
	--output "$work/swiftlint.zip" \
	"https://github.com/realm/SwiftLint/releases/download/$version/portable_swiftlint.zip"

found=$(shasum -a 256 "$work/swiftlint.zip" | cut -d ' ' -f 1)
if [ "$found" != "$SHA256" ]; then
	echo "erreur : empreinte inattendue pour SwiftLint $version ($found au lieu de $SHA256)." >&2
	exit 1
fi

mkdir -p "$destination"
unzip -q -o "$work/swiftlint.zip" swiftlint -d "$destination"
chmod +x "$destination/swiftlint"

installed=$("$destination/swiftlint" version)
if [ "$installed" != "$version" ]; then
	echo "erreur : le binaire installé est en version $installed, pas $version." >&2
	exit 1
fi
echo "SwiftLint $version installé dans $destination."
