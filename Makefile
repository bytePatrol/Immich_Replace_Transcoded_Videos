.PHONY: build run clean release test help

# Default version
VERSION ?= 1.0.0

help:
	@echo "Immich Transcode Replace Build System"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Targets:"
	@echo "  build     - Build the app in Debug configuration"
	@echo "  run       - Build and run the app"
	@echo "  clean     - Remove build artifacts"
	@echo "  release   - Build release DMG (VERSION=x.y.z)"
	@echo "  test      - Run unit tests"
	@echo ""
	@echo "Examples:"
	@echo "  make build"
	@echo "  make release VERSION=1.0.0"

build:
	xcodebuild -project ImmichTranscodeReplace.xcodeproj \
		-scheme ImmichTranscodeReplace \
		-configuration Debug \
		-derivedDataPath build/ \
		build

run: build
	open "build/Build/Products/Debug/Immich Transcode Replace.app"

clean:
	rm -rf build/ dist/
	xcodebuild -project ImmichTranscodeReplace.xcodeproj \
		-scheme ImmichTranscodeReplace \
		clean

release:
	./scripts/build-release.sh $(VERSION)

test:
	xcodebuild -project ImmichTranscodeReplace.xcodeproj \
		-scheme ImmichTranscodeReplace \
		-derivedDataPath build/ \
		test
