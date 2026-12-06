#!/bin/sh
# Vérifie les Info.plist avant un envoi. Celui de l'app : chaque texte d'autorisation est présent et non vide, et le mode
# d'arrière-plan workout-processing, refusé par App Store Connect pour l'iPhone, n'y est pas. Celui de la montre : les deux textes
# Santé sont présents et non vides, et workout-processing est bien dans ses WKBackgroundModes (obligatoire pour une séance).
# Usage : scripts/check-info-plist.sh [app] [montre], Pulse/Info.plist et PulseWatch/Info.plist par défaut. Code 1 dès qu'un écart
# est trouvé, chacun avec son message.

plist="${1:-Pulse/Info.plist}"
watch="${2:-PulseWatch/Info.plist}"
buddy=/usr/libexec/PlistBuddy

for file in "$plist" "$watch"; do
	if [ ! -f "$file" ]; then
		echo "erreur : $file est introuvable." >&2
		exit 1
	fi
done

status=0

# $1 : le fichier ; ensuite, les clés qui doivent porter un texte non vide.
require_texts() {
	file="$1"
	shift
	for key in "$@"; do
		value=$("$buddy" -c "Print :$key" "$file" 2>/dev/null)
		if [ -z "$(printf '%s' "$value" | tr -d '[:space:]')" ]; then
			echo "erreur : la clé $key manque ou est vide dans $file." >&2
			status=1
		fi
	done
}

# Vrai si le tableau $2 du fichier $1 contient workout-processing. Une entrée par ligne entre les accolades de PlistBuddy ;
# absent, le tableau est vide.
has_workout_processing() {
	"$buddy" -c "Print :$2" "$1" 2>/dev/null | grep -qx '[[:space:]]*workout-processing[[:space:]]*'
}

require_texts "$plist" NSCameraUsageDescription NSFaceIDUsageDescription NSPhotoLibraryAddUsageDescription \
	NSHealthShareUsageDescription NSHealthUpdateUsageDescription NSLocationWhenInUseUsageDescription
if has_workout_processing "$plist" UIBackgroundModes; then
	echo "erreur : UIBackgroundModes contient workout-processing, qu'App Store Connect refuse." >&2
	status=1
fi

require_texts "$watch" NSHealthShareUsageDescription NSHealthUpdateUsageDescription
if ! has_workout_processing "$watch" WKBackgroundModes; then
	echo "erreur : WKBackgroundModes de $watch ne contient pas workout-processing, nécessaire à la séance sur la montre." >&2
	status=1
fi

exit $status
