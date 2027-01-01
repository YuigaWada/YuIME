#!/bin/bash
set -eu
dst=.build/Yui.app/Contents
res="$dst/Resources"
mkdir -p "$dst/MacOS" "$res/ja.lproj" "$res/en.lproj"
cp .build/release/Yui "$dst/MacOS/"
cp Resources/Info.plist "$dst/"
cp -L .build/data/{model.gguf,costs.bin,roman.tsv,emoji.tsv,lex.db,README.txt,*-LICENSE} "$res/"
cp /opt/homebrew/opt/zstd/LICENSE "$res/Zstd-LICENSE"
cp Resources/Credits.txt Resources/config.json "$res/"
for lang in ja en; do
    cat > "$res/$lang.lproj/InfoPlist.strings" <<EOF
"CFBundleDisplayName" = "YuIME";
"CFBundleName" = "YuIME";
"dev.yuiga.inputmethod.YuiMac" = "YuIME";
"dev.yuiga.inputmethod.YuiMac.Japanese" = "YuIME";
EOF
done
.build/release/Yui --bundle-icons "$res"
plutil -lint "$dst/Info.plist"
codesign --force --sign - .build/Yui.app
codesign --verify --strict .build/Yui.app
