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

LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

install: app
	@mkdir -p ~/Applications
	@-$(LSREGISTER) -u build/AnotAI.app >/dev/null 2>&1 || true
	@rm -rf ~/Applications/AnotAI.app
	@mv build/AnotAI.app ~/Applications/AnotAI.app
	@-$(LSREGISTER) -f ~/Applications/AnotAI.app >/dev/null 2>&1 || true
	@echo "Installed to ~/Applications/AnotAI.app"

clean:
	@rm -rf .build build
