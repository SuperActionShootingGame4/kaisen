#!/bin/sh
# Debian 13 amd64向けにゲームデータ内蔵の実行ファイルを作成する。
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
engine=${GODOT_BIN:-godot3}
templates=${GODOT_TEMPLATES:-$HOME/.local/share/godot/templates/3.6.stable}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ -f "$templates" ]; then
    unzip -p "$templates" templates/linux_x11_64_release > "$work/template"
    template=$work/template
else
    template=$templates/linux_x11_64_release
fi
if [ ! -s "$template" ]; then
    echo 'GODOT_TEMPLATES に Godot 3.6 の .tpz またはテンプレートのディレクトリを指定してください。' >&2
    exit 1
fi
mkdir -p "$work/game" "$work/home" "$root/export"
# export/ はGitの管理外。Godotにも読み込ませない。
touch "$root/export/.gdignore"
cp -R "$root/project.godot" "$root/main.tscn" "$root/scripts" "$root/assets" "$work/game/"
cat > "$work/game/export_presets.cfg" <<PRESET
[preset.0]
name="Linux"
platform="Linux/X11"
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
PRESET

export HOME="$work/home" XDG_CONFIG_HOME="$work/home/config" XDG_DATA_HOME="$work/home/data" XDG_CACHE_HOME="$work/home/cache"
output=kaisen-debian13-amd64
build() {
    "$engine" --no-window --audio-driver Dummy --path "$work/game" --editor --quit &&
    "$engine" --no-window --audio-driver Dummy --path "$work/game" --export Linux "$work/$output"
}
if ! build > "$work/build.log" 2>&1 || [ ! -s "$work/$output" ] || grep -qE 'SCRIPT ERROR|^ERROR:' "$work/build.log"; then
    cat "$work/build.log" >&2
    exit 1
fi
readelf -SW "$work/$output" | grep -q ' pck ' || { echo 'PCKが埋め込まれていません。' >&2; exit 1; }
install -m 755 "$work/$output" "$root/export/$output"
printf '出力先  %s/export/%s\n' "$root" "$output"
mkdir -p "$work/$output-bundle/licenses"
install -m 755 "$work/$output" "$work/$output-bundle/$output"
cp "$root/document/manual.md" "$root/document/bestiary.md" "$root/document/enemies.png" "$work/$output-bundle/"
cp "$root"/assets/*-LICENSE.txt "$work/$output-bundle/licenses/"
tar -C "$work" -czf "$root/export/$output.tar.gz" "$output-bundle"
