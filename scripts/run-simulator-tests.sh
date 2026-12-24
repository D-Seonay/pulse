#!/bin/bash
# Runs a test plan of the Pulse scheme on an iOS simulator, for CI (#97).
#
#   scripts/run-simulator-tests.sh <test plan> <output directory> [extra xcodebuild arguments]
#
# CI only: no simulator is ever launched on the maintainer's Mac (see AGENTS.md).
#
# The simulator is booted and awaited before the tests start: on a fresh machine its first boot outlasts the patience of
# the test runner ("operation never finished bootstrapping"). The console only shows what failed; the full xcodebuild
# logs and the result bundle stay in the output directory, so that a failed job can upload them.
set -euo pipefail

if [ "${CI:-}" != "true" ]; then
    echo "error: this script launches a simulator and only runs in CI." >&2
    exit 2
fi

plan=${1:?usage: run-simulator-tests.sh <test plan> <output directory> [xcodebuild arguments]}
output=${2:?usage: run-simulator-tests.sh <test plan> <output directory> [xcodebuild arguments]}
shift 2
device=${SIMULATOR_NAME:-iPhone 17}
mkdir -p "$output"

# The newest iOS runtime that has the device: the choice xcodebuild makes for a destination given by name.
udid=$(xcrun simctl list devices available -j | python3 -c '
import json
import re
import sys

name = sys.argv[1]
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    match = re.search(r"SimRuntime\.iOS-(\d+)-(\d+)(?:-(\d+))?$", runtime)
    if not match:
        continue
    version = tuple(int(part or 0) for part in match.groups())
    for entry in devices:
        if entry["name"] == name and (best is None or version > best[0]):
            best = (version, entry["udid"])
if best is None:
    sys.exit("error: no available simulator named " + name)
print(best[1])
' "$device")
echo "Simulator: $device ($udid)"

echo "::group::Boot the simulator"
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b
echo "::endgroup::"

destination="id=$udid"

echo "::group::Build for testing ($plan)"
if ! xcodebuild build-for-testing -scheme Pulse -testPlan "$plan" -destination "$destination" "$@" \
    > "$output/build.log" 2>&1; then
    grep -E "error:|\*\* " "$output/build.log" | head -60 || true
    echo "error: the build failed, the full log is in build.log." >&2
    exit 1
fi
echo "Build succeeded."
echo "::endgroup::"

# Failures, run totals and xcodebuild verdicts only: the passed tests are in test.log.
set +e
xcodebuild test-without-building -scheme Pulse -testPlan "$plan" -destination "$destination" \
    -resultBundlePath "$output/$plan.xcresult" "$@" 2>&1 | tee "$output/test.log" \
    | grep --line-buffered -E "✘|recorded an issue|Test run with|Executed [0-9]+ tests?|^\*\*|error:|Testing (failed|started)|\) failed \("
status=${PIPESTATUS[0]}
set -e

if [ "$status" -ne 0 ]; then
    echo "::group::Failure summary"
    xcrun xcresulttool get test-results summary --path "$output/$plan.xcresult" > "$output/summary.json" 2> /dev/null || true
    python3 - "$output/summary.json" << 'PYTHON' || true
import json
import sys

try:
    summary = json.load(open(sys.argv[1]))
except (OSError, ValueError):
    sys.exit("No readable summary in the result bundle.")
for key in ("result", "totalTestCount", "passedTests", "failedTests", "skippedTests"):
    print(f"{key}: {summary.get(key)}")
for failure in summary.get("testFailures", []):
    text = " ".join(str(failure.get("failureText", "")).split())
    print(f"- [{failure.get('targetName')}] {failure.get('testName')}: {text}")
PYTHON
    echo "Last lines of the test log:"
    tail -30 "$output/test.log"
    echo "::endgroup::"
fi
exit "$status"
