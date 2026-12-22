#!/bin/sh
# Windows 64ビット向けにゲームデータ内蔵の実行ファイルを作成する。Linux上で実行する。
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
engine=${GODOT_BIN:-godot3}
templates=${GODOT_TEMPLATES:-$HOME/.local/share/godot/templates/3.6.stable}
command -v zip > /dev/null || { echo 'zip をインストールしてください。' >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ -f "$templates" ]; then
    unzip -p "$templates" templates/windows_64_release.exe > "$work/template.exe"
    template=$work/template.exe
else
    template=$templates/windows_64_release.exe
fi
if [ ! -s "$template" ]; then
    echo 'GODOT_TEMPLATES に Godot 3.6 の .tpz または windows_64_release.exe のあるディレクトリを指定してください。' >&2
    exit 1
fi
mkdir -p "$work/game" "$work/home" "$root/export"
# export/ はGitの管理外。Godotにも読み込ませない。
touch "$root/export/.gdignore"
cp -R "$root/project.godot" "$root/main.tscn" "$root/scripts" "$root/assets" "$work/game/"
# アイコンや製品情報の書き換えには rcedit と Wine が必要なため、modify_resources は無効にする。
cat > "$work/game/export_presets.cfg" <<PRESET
[preset.0]
name="Windows"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="assets/*-LICENSE.txt"
exclude_filter="assets/android/*"
script_export_mode=1

[preset.0.options]
custom_template/release="$template"
binary_format/64_bits=true
binary_format/embed_pck=true
texture_format/bptc=false
texture_format/s3tc=true
texture_format/etc=false
texture_format/etc2=false
codesign/enable=false
application/modify_resources=false
PRESET

export HOME="$work/home" XDG_CONFIG_HOME="$work/home/config" XDG_DATA_HOME="$work/home/data" XDG_CACHE_HOME="$work/home/cache"
output=kaisen-windows-amd64
build() {
    "$engine" --no-window --audio-driver Dummy --path "$work/game" --editor --quit &&
    "$engine" --no-window --audio-driver Dummy --path "$work/game" --export Windows "$work/$output.exe"
}
if ! build > "$work/build.log" 2>&1 || [ ! -s "$work/$output.exe" ] || grep -qE 'SCRIPT ERROR|^ERROR:' "$work/build.log"; then
    cat "$work/build.log" >&2
    exit 1
fi
objdump -h "$work/$output.exe" | grep -q ' pck ' || { echo 'PCKが埋め込まれていません。' >&2; exit 1; }
install -m 755 "$work/$output.exe" "$root/export/$output.exe"
printf '出力先  %s/export/%s.exe\n' "$root" "$output"
mkdir -p "$work/$output/licenses"
cp "$work/$output.exe" "$root/document/manual.md" "$root/document/bestiary.md" "$root/document/enemies.png" "$work/$output/"
cp "$root"/assets/*-LICENSE.txt "$work/$output/licenses/"
(cd "$work" && zip -qr "$output.zip" "$output")
install -m 644 "$work/$output.zip" "$root/export/$output.zip"
printf '配布用  %s/export/%s.zip\n' "$root" "$output"
