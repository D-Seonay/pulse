#!/bin/sh
# Vérifie ce que le build déclare à Apple avant un envoi (issues #212 et #213) :
# - les deux manifestes de confidentialité déclarent, pour UserDefaults, CA92.1 (préférences de l'app) et 1C8F.1 (préférences
#   du groupe d'apps, que l'app et l'extension des widgets partagent : thème et unité de poids) ;
# - le manifeste de l'app montre déclare CA92.1 (ses seules préférences : les suppressions en attente) ; elle n'a pas de groupe
#   d'apps, donc pas de 1C8F.1, qui devient obligatoire le jour où ses droits en portent un ;
# - les droits de l'app portent aps-environment, sans lequel les notifications silencieuses de CloudKit n'arrivent pas.
# Usage : scripts/check-privacy-manifests.sh, depuis la racine du dépôt. Code 1 dès qu'un écart est trouvé, chacun avec son message.

buddy=/usr/libexec/PlistBuddy
status=0

# Les raisons déclarées pour une catégorie d'API d'un manifeste, une par ligne.
reasons() {
	manifest="$1"
	category="$2"
	index=0
	while type=$("$buddy" -c "Print :NSPrivacyAccessedAPITypes:$index:NSPrivacyAccessedAPIType" "$manifest" 2>/dev/null); do
		if [ "$type" = "$category" ]; then
			"$buddy" -c "Print :NSPrivacyAccessedAPITypes:$index:NSPrivacyAccessedAPITypeReasons" "$manifest" 2>/dev/null \
				| sed -e '1d' -e '$d' -e 's/^[[:space:]]*//'
		fi
		index=$((index + 1))
	done
}

for manifest in Pulse/PrivacyInfo.xcprivacy PulseWidgets/PrivacyInfo.xcprivacy; do
	if [ ! -f "$manifest" ]; then
		echo "erreur : $manifest est introuvable." >&2
		status=1
		continue
	fi
	declared=$(reasons "$manifest" NSPrivacyAccessedAPICategoryUserDefaults)
	for reason in CA92.1 1C8F.1; do
		if ! printf '%s\n' "$declared" | grep -qx "$reason"; then
			echo "erreur : $manifest ne déclare pas la raison $reason pour UserDefaults." >&2
			status=1
		fi
	done
done

watch_manifest=PulseWatch/PrivacyInfo.xcprivacy
watch_entitlements=PulseWatch/PulseWatch.entitlements
if [ ! -f "$watch_manifest" ]; then
	echo "erreur : $watch_manifest est introuvable." >&2
	status=1
else
	declared=$(reasons "$watch_manifest" NSPrivacyAccessedAPICategoryUserDefaults)
	wanted=CA92.1
	if "$buddy" -c "Print :com.apple.security.application-groups" "$watch_entitlements" >/dev/null 2>&1; then
		wanted="CA92.1 1C8F.1"
	fi
	for reason in $wanted; do
		if ! printf '%s\n' "$declared" | grep -qx "$reason"; then
			echo "erreur : $watch_manifest ne déclare pas la raison $reason pour UserDefaults." >&2
			status=1
		fi
	done
fi

entitlements=Pulse/Pulse.entitlements
environment=$("$buddy" -c "Print :aps-environment" "$entitlements" 2>/dev/null)
case "$environment" in
development | production) ;;
"")
	echo "erreur : $entitlements n'a pas le droit aps-environment (push CloudKit)." >&2
	status=1
	;;
*)
	echo "erreur : aps-environment vaut « $environment » dans $entitlements ; attendu : development ou production." >&2
	status=1
	;;
esac

exit $status
