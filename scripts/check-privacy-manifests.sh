#!/bin/sh
# Checks what the build declares to Apple before an upload (issues #212 and #213):
# - both privacy manifests declare, for UserDefaults, CA92.1 (the app's preferences) and 1C8F.1 (the preferences of the
#   app group, which the app and the widget extension share: theme and weight unit);
# - the app's entitlements carry aps-environment, without which CloudKit's silent notifications do not arrive;
# - they claim the site's domain (applinks:pulserecovery.app), without which the link of a shared program opens the
#   site instead of the app.
# Usage: scripts/check-privacy-manifests.sh, from the repository root. Exits 1 as soon as a gap is found, each with its
# message.

buddy=/usr/libexec/PlistBuddy
status=0

# The reasons a manifest declares for an API category, one per line.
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
		echo "error: $manifest was not found." >&2
		status=1
		continue
	fi
	declared=$(reasons "$manifest" NSPrivacyAccessedAPICategoryUserDefaults)
	for reason in CA92.1 1C8F.1; do
		if ! printf '%s\n' "$declared" | grep -qx "$reason"; then
			echo "error: $manifest does not declare the reason $reason for UserDefaults." >&2
			status=1
		fi
	done
done

entitlements=Pulse/Pulse.entitlements
environment=$("$buddy" -c "Print :aps-environment" "$entitlements" 2>/dev/null)
case "$environment" in
development | production) ;;
"")
	echo "error: $entitlements lacks the aps-environment entitlement (CloudKit push)." >&2
	status=1
	;;
*)
	echo "error: aps-environment is '$environment' in $entitlements; expected development or production." >&2
	status=1
	;;
esac

# The other half is on the site, which names the app at /.well-known/apple-app-site-association
# (site/src/app/.well-known/apple-app-site-association/route.ts).
domains=$("$buddy" -c "Print :com.apple.developer.associated-domains" "$entitlements" 2>/dev/null \
	| sed -e '1d' -e '$d' -e 's/^[[:space:]]*//')
if ! printf '%s\n' "$domains" | grep -qx "applinks:pulserecovery.app"; then
	echo "error: $entitlements does not claim applinks:pulserecovery.app (a program link would open the site, not the app)." >&2
	status=1
fi

exit $status
