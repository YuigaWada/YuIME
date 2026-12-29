#!/bin/bash
set -eu
dst=.build/Yui.app/Contents
res="$dst/Resources"
mkdir -p "$dst/MacOS" "$res/ja.lproj" "$res/en.lproj" .build/Yui.iconset
cp .build/release/Yui "$dst/MacOS/"
cp Resources/Info.plist "$dst/"
cp -L .build/data/{model.gguf,costs.bin,roman.tsv,emoji.tsv,lex.db,README.txt,*-LICENSE} "$res/"
cp /opt/homebrew/opt/zstd/LICENSE "$res/Zstd-LICENSE"
cp Resources/Credits.txt "$res/"
for lang in ja en; do
    name="Hiragana (Yui)"
    if [[ $lang == ja ]]; then name="ひらがな（Yui）"; fi
    cat > "$res/$lang.lproj/InfoPlist.strings" <<EOF
"dev.yuiga.inputmethod.YuiMac" = "Yui";
"dev.yuiga.inputmethod.YuiMac.Japanese" = "$name";
EOF
done
for size in 16 32 128 256 512; do
    name=".build/Yui.iconset/icon_${size}x${size}"
    sips -s format png -z "$size" "$size" Resources/icon.webp --out "$name.png" >/dev/null
    sips -s format png -z "$((size*2))" "$((size*2))" Resources/icon.webp --out "$name@2x.png" >/dev/null
done
iconutil -c icns .build/Yui.iconset -o "$res/Yui.icns"
sips -s format tiff -z 18 18 Resources/icon.webp --out "$res/menu.tiff" >/dev/null
plutil -lint "$dst/Info.plist"
codesign --force --sign - .build/Yui.app
codesign --verify --strict .build/Yui.app
