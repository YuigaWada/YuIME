.PHONY: all test install data
all: data
	swift build -c release
	bash scripts/bundle.sh

data: .build/data/lex.db
.build/data/lex.db: scripts/index.py scripts/data.sh scripts/emoji.py
	bash scripts/data.sh
	python3 scripts/index.py

test: data
	swift test -c release

.PHONY: previews
previews: all
	.build/Yui.app/Contents/MacOS/Yui --preview-settings Resources/preview-settings.png
	@for name in preview-typing preview preview-segment preview-emoji preview-typo preview-latin; do \
		.build/Yui.app/Contents/MacOS/Yui --$$name Resources/$$name.png || exit 1; \
	done
	YUI_PREVIEW_THEME=Standard .build/Yui.app/Contents/MacOS/Yui --preview Resources/theme-standard.png
	YUI_PREVIEW_THEME=Classic .build/Yui.app/Contents/MacOS/Yui --preview Resources/theme-classic.png

install: all
	.build/Yui.app/Contents/MacOS/Yui --install-local
	codesign --verify --strict "$(HOME)/Library/Input Methods/YuiMac.app"
	swift scripts/register.swift --install

.PHONY: release
release: all
	bash scripts/release.sh
