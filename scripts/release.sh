#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
name="YuIME-$version-arm64"
# Pass both Developer ID identities for distribution. Keep local builds separate.
app_id=${APP_SIGN_IDENTITY:-}
pkg_id=${INSTALLER_SIGN_IDENTITY:-}
out="$PWD/.build/local-assets"
pkg_args=()
if [[ -n "$app_id" || -n "$pkg_id" ]]; then
  [[ "$app_id" == "Developer ID Application: "* && "$pkg_id" == "Developer ID Installer: "* ]] || exit 2
  out="$PWD/.build/release-assets"
  pkg_args=(--sign "$pkg_id" --timestamp)
fi
tmp=$(mktemp -d "$PWD/.build/pkg.XXXXXXXX")
trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$tmp"' EXIT
mkdir -p "$tmp/root" "$out"
app="$tmp/root/YuiMac.app"
ditto --norsrc --noextattr .build/Yui.app "$app"
codesign --verify --strict "$app"
cmp Resources/config.json "$app/Contents/Resources/config.json"
[[ $(lipo -archs "$app/Contents/MacOS/Yui") == arm64 ]]
if [[ -n "$app_id" ]]; then
  /usr/libexec/PlistBuddy -c 'Add :YuIMEFixedBundleIcon bool true' "$app/Contents/Info.plist"
  codesign --force --timestamp --options runtime --sign "$app_id" "$app"
  codesign --verify --strict --verbose "$app"
fi
pkgbuild --analyze --root "$tmp/root" "$tmp/components.plist"
/usr/libexec/PlistBuddy -c 'Set :0:BundleIsRelocatable false' "$tmp/components.plist"
/usr/libexec/PlistBuddy -c 'Set :0:BundleOverwriteAction upgrade' "$tmp/components.plist"
pkgbuild --root "$tmp/root" --component-plist "$tmp/components.plist" \
  --identifier dev.yuiga.inputmethod.YuiMac.pkg --version "$version" \
  --install-location "/Library/Input Methods" "$tmp/YuIME.pkg"
cat > "$tmp/Distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>YuIME $version</title>
  <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
  <domains enable_anywhere="false" enable_currentUserHome="true" enable_localSystem="false"/>
  <volume-check><allowed-os-versions><os-version min="15.0"/></allowed-os-versions></volume-check>
  <conclusion file="Finish.html" mime-type="text/html"/>
  <choices-outline><line choice="yuime"/></choices-outline>
  <choice id="yuime" title="YuIME" visible="false"><pkg-ref id="dev.yuiga.inputmethod.YuiMac.pkg"/></choice>
  <pkg-ref id="dev.yuiga.inputmethod.YuiMac.pkg" version="$version" auth="none">YuIME.pkg</pkg-ref>
</installer-gui-script>
EOF
mkdir "$tmp/resources"
cat > "$tmp/resources/Finish.html" <<'EOF'
<!doctype html><html lang="ja"><meta charset="utf-8">
<style>body{font:14px/1.7 -apple-system,sans-serif}</style>
<h2>YuIME を入力ソースに追加</h2>
<p>システム設定 → キーボード → テキスト入力 → 編集 → ＋ → 日本語 → YuIME を選びます。</p>
<p>一覧に表示されない場合やアップデート後は、一度ログアウトして再ログインしてください。</p>
<p>設定はメニューバーの入力メニューから「YuIME の設定…」を開いて変更できます。</p></html>
EOF
productbuild --distribution "$tmp/Distribution.xml" --resources "$tmp/resources" \
  --package-path "$tmp" ${pkg_args[@]+"${pkg_args[@]}"} "$tmp/$name.pkg"
if [[ -n "$app_id" ]]; then
  pkgutil --check-signature "$tmp/$name.pkg"
  xcrun notarytool submit "$tmp/$name.pkg" --keychain-profile "${NOTARY_PROFILE:-YuIME}" --wait
  for item in "$tmp/$name.pkg" "$app"; do
    xcrun stapler staple "$item"
    xcrun stapler validate "$item"
  done
  spctl --assess --type install -vv "$tmp/$name.pkg"
  spctl --assess --type execute -vv "$app"
fi
ditto -c -k --keepParent --sequesterRsrc "$app" "$tmp/$name.zip"
mv "$tmp/$name.zip" "$tmp/$name.pkg" "$out/"
cd "$out"
shasum -a 256 "$name.pkg" "$name.zip" > SHA256SUMS
cat SHA256SUMS
