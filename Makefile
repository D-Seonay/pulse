DEST = platform=iOS Simulator,name=iPhone 17
.PHONY: test test-packages test-app build-app build-watch check-versions build-release lint
test: lint test-packages test-app
test-packages:
	swift test --package-path Packages/PulseDomain
	swift test --package-path Packages/PulseRecoveryEngine
	swift test --package-path Packages/PulseContent
	swift test --package-path Packages/PulsePersistence
	swift test --package-path Packages/PulseDesignSystem
	swift test --package-path Packages/PulseFeatures
	swift test --package-path Packages/PulseWatchLink
build-app:
	xcodebuild build-for-testing -scheme Pulse -destination 'generic/platform=iOS Simulator' -quiet
build-watch:
	xcodebuild build -scheme PulseWatch -destination 'generic/platform=watchOS Simulator' -quiet
check-versions:
	@for key in CFBundleShortVersionString CFBundleVersion; do \
		app=$$(/usr/libexec/PlistBuddy -c "Print :$$key" Pulse/Info.plist) || exit 1; \
		for plist in PulseWidgets/Info.plist PulseWatch/Info.plist; do \
			other=$$(/usr/libexec/PlistBuddy -c "Print :$$key" $$plist) || exit 1; \
			if [ "$$app" != "$$other" ]; then \
				echo "error: $$key differs: Pulse/Info.plist=$$app, $$plist=$$other" >&2; \
				exit 1; \
			fi; \
		done; \
	done
build-release: check-versions
	swift build -c release --package-path Packages/PulseDesignSystem
	swift build -c release --package-path Packages/PulseFeatures
	swift build -c release --package-path Packages/PulseWatchLink
	xcodebuild build -scheme Pulse -configuration Release -destination 'generic/platform=iOS Simulator' -quiet
test-app:
	xcodebuild build-for-testing -scheme Pulse -destination '$(DEST)' -quiet
	xcodebuild test-without-building -scheme Pulse -destination '$(DEST)' -quiet
lint:
	swiftlint lint --strict
	scripts/check-info-plist.sh
	scripts/check-localizations.py
