#!/bin/sh
# LinuxではXcodeプロジェクト、Macではさらに実機開発用のIPAを生成する。
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

team=${IOS_TEAM_ID:-}
bundle=${IOS_BUNDLE_ID:-org.deeprelay.game}
case "$team" in
    ''|*[!A-Z0-9]*) fail 'IOS_TEAM_ID にAppleのTeam IDを指定してください。' ;;
esac
case "$bundle" in
    *[!a-zA-Z0-9.-]*|.*|*.|*..*) fail 'IOS_BUNDLE_ID が不正です。' ;;
    *.*) ;;
    *) fail 'IOS_BUNDLE_ID は com.example.kaisen の形式で指定してください。' ;;
esac
version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$root/project.godot")
printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || fail 'project.godot の config/version を確認してください。'

os=$(uname -s)
engine=${GODOT_BIN:-godot3}
case "$os" in
    Darwin)
        if [ -z "${GODOT_BIN:-}" ] && ! command -v godot3 >/dev/null; then
            engine=/Applications/Godot.app/Contents/MacOS/Godot
        fi
        templates=${GODOT_TEMPLATES:-$HOME/Library/Application Support/Godot/templates/3.6.stable}
        xcrun --sdk iphoneos --show-sdk-path >/dev/null || fail 'XcodeとiOS SDKを確認してください。'
        ;;
    Linux) templates=${GODOT_TEMPLATES:-$HOME/.local/share/godot/templates/3.6.stable} ;;
    *) fail 'macOS または Linux で実行してください。' ;;
esac
case "$("$engine" --version || true)" in
    3.6.*) ;;
    *) fail 'GODOT_BIN に Godot 3.6 のエディターを指定してください。' ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ -f "$templates" ]; then
    unzip -p "$templates" templates/iphone.zip > "$work/iphone.zip" || fail 'テンプレートの展開に失敗しました。'
else
    [ -s "$templates/iphone.zip" ] || fail 'GODOT_TEMPLATES に iphone.zip のあるディレクトリまたは .tpz を指定してください。'
    cp "$templates/iphone.zip" "$work/iphone.zip"
fi

mkdir -p "$work/game" "$root/export"
touch "$root/export/.gdignore"
cp -R "$root/project.godot" "$root/main.tscn" "$root/scripts" "$root/assets" "$work/game/"
# 不透明な既存アイコンを各サイズにリサイズする。
sed '/^\[application\]$/a\
config/icon="res://assets/android/icon_192.png"
/^\[rendering\]$/a\
vram_compression/import_pvrtc=true
' "$root/project.godot" > "$work/game/project.godot"
cat > "$work/game/export_presets.cfg" <<PRESET
[preset.0]
name="iOS"
platform="iOS"
runnable=true
export_filter="all_resources"
include_filter="assets/*-LICENSE.txt"
exclude_filter="assets/android/icon_*432.png"
script_export_mode=1

[preset.0.options]
custom_template/debug="$work/iphone.zip"
custom_template/release="$work/iphone.zip"
application/app_store_team_id="$team"
application/identifier="$bundle"
application/name="Kaisen"
application/short_version="$version"
application/version="$version"
application/targeted_device_family=0
application/export_method_debug=1
PRESET

# Godotが出力先の既存プロジェクトを消すため、毎回空のディレクトリを渡す。
out=$(mktemp -d "$root/export/kaisen-ios-$version.XXXXXX")
printf '出力先  %s\n' "$out"
# 音声デバイスのないCIでは、Dummyを指定しないと音声のエラーが出て失敗と判定される。
build() {
    "$engine" --no-window --audio-driver Dummy --path "$work/game" --editor --quit &&
    "$engine" --no-window --audio-driver Dummy --path "$work/game" --export-debug iOS "$out/Kaisen.ipa"
}
if ! build > "$out/build.log" 2>&1 || grep -Eq 'SCRIPT ERROR|^ERROR:' "$out/build.log" ||
    [ ! -s "$out/Kaisen.xcodeproj/project.pbxproj" ] || [ ! -s "$out/Kaisen.pck" ]; then
    tail -n 40 "$out/build.log" >&2
    # 原因の行が末尾より前にあることもある。
    grep -En -A 2 'SCRIPT ERROR|^ERROR:' "$out/build.log" >&2 || true
    fail "書き出しに失敗しました。$out/build.log を確認してください。"
fi
printf 'Xcodeプロジェクト  %s/Kaisen.xcodeproj\n' "$out"
if [ "$os" = Darwin ]; then
    [ -s "$out/Kaisen.ipa" ] || fail "IPAがありません。署名設定と $out/build.log を確認してください。"
    printf '開発用IPA  %s/Kaisen.ipa\n' "$out"
fi
