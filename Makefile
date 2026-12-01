.PHONY: app run debug test icon install clean

app:
	@bash Scripts/build-app.sh release $(SWIFT_BUILD_FLAGS)

run: app
	@open build/AnotAI.app

debug:
	@swift build

test:
	@swift test

icon:
	@swift Scripts/make-icon.swift
	@echo "Wrote Support/AppIcon.icns"

install: app
	@bash Scripts/install-app.sh

clean:
	@rm -rf .build build
