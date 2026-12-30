#!/bin/sh
# Keeps a TestFlight build from locking the maintainer's store. SwiftData refuses to open a store written by a schema
# version that the installed build does not list: after a build with a newer schema (or with another schema under the
# same number), the app shows « Pulse n'arrive pas à ouvrir tes données » until that build is reinstalled. It happened
# on 28 December 2026: two branches had each claimed V22, and a build from master (V21) followed a branch build (V23).
#
# Usage:
#   scripts/testflight-schema.sh check    before archiving: exits 1 if a build that may be on his iPhone knows a schema
#                                         version that this checkout lacks, or knows the same number with other content.
#   scripts/testflight-schema.sh record   right after the upload: tags the uploaded commit `testflight/<date>-<sha>`
#                                         and pushes the tag, so the check still knows it once its branch is gone.
#
# What may be on his iPhone: every commit tagged `testflight/*`, and the tip of every branch of origin (each finished lot
# is uploaded from its branch, sometimes before the tag existed). The comparison uses the fingerprints of
# `Packages/PulsePersistence/Tests/PulsePersistenceTests/Fixtures/schema-v<n>.txt`, which the fingerprint tests keep
# true to each `PulseSchemaV<n>`.

schema_dir=Packages/PulsePersistence/Sources/PulsePersistence/Schema
fixture_dir=Packages/PulsePersistence/Tests/PulsePersistenceTests/Fixtures

# The schema version numbers of a commit, one per line, from its `PulseSchemaV<n>.swift` files.
versions_of() {
	git ls-tree --name-only "$1" "$schema_dir/" | sed -n 's|.*/PulseSchemaV\([0-9][0-9]*\)\.swift$|\1|p' | sort -n
}

# This checkout, read from the working tree (an uncommitted schema counts): `schema <n>` for each version, then
# `fixture <n> <blob>` for each fingerprint.
local_table() {
	ls "$schema_dir" | sed -n 's|^PulseSchemaV\([0-9][0-9]*\)\.swift$|schema \1|p'
	for fixture in "$fixture_dir"/schema-v*.txt; do
		[ -f "$fixture" ] || continue
		# Only `schema-v<n>.txt`: `schema-v22-activities.txt` is the other V22, which no build of the plan writes.
		case "$(basename "$fixture")" in schema-v*[!0-9]*.txt) continue ;; esac
		printf 'fixture %s %s\n' "$(basename "$fixture" | sed 's/[^0-9]//g')" "$(git hash-object "$fixture")"
	done
}

# Compares one ref (its `git ls-tree -r` on stdin) to the local table; prints one line per gap.
compare_ref() {
	awk -v ref="$1" -v table="$2" '
		BEGIN {
			while ((getline line < table) > 0) {
				split(line, f, " ")
				if (f[1] == "schema") { known[f[2]] = 1; if (f[2] + 0 > highest) highest = f[2] + 0 }
				else ours[f[2]] = f[3]
			}
		}
		{
			blob = $3; path = $4
			if (match(path, /PulseSchemaV[0-9]+\.swift$/)) {
				version = substr(path, RSTART + 12, RLENGTH - 18)
				if (!(version in known)) print "error: " ref " has schema V" version ", this checkout stops at V" highest "."
			} else if (match(path, /schema-v[0-9]+\.txt$/)) {
				version = substr(path, RSTART + 8, RLENGTH - 12)
				if ((version in known) && (version in ours) && ours[version] != blob)
					print "error: schema V" version " of " ref " is not the V" version " of this checkout (its fingerprint differs)."
			}
		}'
}

check() {
	if ! { git fetch --quiet --prune origin && git fetch --quiet --tags origin; }; then
		echo "error: cannot fetch origin; the check needs every branch and every testflight tag." >&2
		exit 1
	fi
	table=$(mktemp) && gaps=$(mktemp) || exit 1
	trap 'rm -f "$table" "$gaps"' EXIT
	local_table > "$table"
	highest=$(sed -n 's/^schema //p' "$table" | sort -n | tail -n 1)
	refs=$(git for-each-ref --format='%(refname:short)' refs/tags/testflight refs/remotes/origin | grep -v '^origin$' | grep -v '^origin/HEAD$')
	for ref in $refs; do
		git ls-tree -r "$ref" -- "$schema_dir" "$fixture_dir" | tr '\t' ' ' | compare_ref "$ref" "$table" >> "$gaps"
	done
	if [ -s "$gaps" ]; then
		cat "$gaps" >&2
		cat >&2 <<-EOF

		A build with this schema would not open a store already migrated by one of these builds: the app would show
		« Pulse n'arrive pas à ouvrir tes données ». Merge the branch that holds the newer schema first (or give this lot
		the next free version number), then check again. A remote branch that was never uploaded and is abandoned can be
		deleted from origin.
		EOF
		exit 1
	fi
	echo "Schema V$highest: every build that may be on the iPhone is known to this checkout."
}

record() {
	if [ -n "$(git status --porcelain -- Packages Pulse PulseWidgets)" ]; then
		echo "error: uncommitted app changes; the tag must point at the commit that was uploaded." >&2
		exit 1
	fi
	tag="testflight/$(date -u +%Y%m%d-%H%M%S)-$(git rev-parse --short HEAD)"
	git tag "$tag" HEAD && git push --quiet origin "refs/tags/$tag" || exit 1
	echo "Recorded $tag (schema V$(versions_of HEAD | tail -n 1))."
}

case "$1" in
check) check ;;
record) record ;;
*)
	echo "usage: $0 check|record" >&2
	exit 2
	;;
esac
