#!/bin/sh
# Checks the app's Info.plist before an upload: every permission text is present and not empty, the privacy policy URL
# is https, and the workout-processing background mode, which App Store Connect rejects, is absent.
# Usage: scripts/check-info-plist.sh [path], Pulse/Info.plist by default. Exits 1 as soon as a gap is found, each with
# its message.

plist="${1:-Pulse/Info.plist}"
buddy=/usr/libexec/PlistBuddy

if [ ! -f "$plist" ]; then
	echo "error: $plist was not found." >&2
	exit 1
fi

status=0
for key in NSCameraUsageDescription NSFaceIDUsageDescription NSPhotoLibraryAddUsageDescription \
	NSHealthShareUsageDescription NSHealthUpdateUsageDescription NSLocationWhenInUseUsageDescription; do
	value=$("$buddy" -c "Print :$key" "$plist" 2>/dev/null)
	if [ -z "$(printf '%s' "$value" | tr -d '[:space:]')" ]; then
		echo "error: the key $key is missing or empty in $plist." >&2
		status=1
	fi
done

# The privacy policy URL (French page; the English page comes from Pulse/InfoPlist.xcstrings, #270).
policy=$("$buddy" -c "Print :PulsePrivacyPolicyURL" "$plist" 2>/dev/null)
case "$policy" in
https://*) ;;
*)
	echo "error: PulsePrivacyPolicyURL is missing in $plist or is not an https URL." >&2
	status=1
	;;
esac

# One entry per line between PlistBuddy's braces; when the key is absent, the list is empty.
modes=$("$buddy" -c "Print :UIBackgroundModes" "$plist" 2>/dev/null)
if printf '%s\n' "$modes" | grep -qx '[[:space:]]*workout-processing[[:space:]]*'; then
	echo "error: UIBackgroundModes contains workout-processing, which App Store Connect rejects." >&2
	status=1
fi

exit $status
