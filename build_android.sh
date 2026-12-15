#!/bin/sh
# Androidの配布用APKを export/ に書き出す。
set -eu

project_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
sdk=${ANDROID_HOME:-$HOME/Android/Sdk}
engine=${GODOT_BIN:-godot3}
templates=${GODOT_TEMPLATES:-$HOME/.local/share/godot/templates/3.6.stable}
# 署名鍵。なくすと、配布済みのアプリを上書き更新できなくなる。
key_dir=${DEEP_RELAY_KEY_DIR:-$HOME/.config/deep-relay}
# バージョンは project.godot の config/version と同じ値にする。ゲーム画面にも表示される。
project_version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$project_dir/project.godot")
version=${1:-$project_version}
# PC上のエミュレーターで試す場合は X86_64=true を付ける。
x86_64=${X86_64:-false}

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

case "$version" in
    *[!0-9.]*|.*|*.|*..*|*.*.*.*) fail 'バージョンは 0.1.0 の形で指定してください。' ;;
    *.*.*) ;;
    *) fail 'バージョンは 0.1.0 の形で指定してください。' ;;
esac
[ "$version" = "$project_version" ] || fail "バージョン $version が project.godot の config/version ($project_version) と違います。先に project.godot を書き換えてください。"
code=$(printf '%s' "$version" | awk -F. '{ print $1 * 10000 + $2 * 100 + $3 }')

if [ ! -x "${JAVA_HOME:-}/bin/keytool" ]; then
    for candidate in "$HOME"/ORIGINAL/android-studio*/jbr "$HOME"/android-studio*/jbr /opt/android-studio*/jbr /usr/lib/jvm/default-java; do
        if [ -x "$candidate/bin/keytool" ]; then
            JAVA_HOME=$candidate
            break
        fi
    done
fi
[ -x "${JAVA_HOME:-}/bin/keytool" ] || fail 'JDKが見つかりません。JAVA_HOME で指定してください。'
[ -d "$sdk/build-tools" ] || fail 'Android SDKが見つかりません。ANDROID_HOME で指定してください。'
[ -f "$templates/android_release.apk" ] || fail "Godot 3.6のAndroid用テンプレートが見つかりません。$templates に置いてください。"
export JAVA_HOME
PATH=$JAVA_HOME/bin:$PATH
export PATH

umask 077
if [ ! -f "$key_dir/release.keystore" ]; then
    mkdir -p "$key_dir"
    od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > "$key_dir/password"
    keytool -genkeypair -keystore "$key_dir/release.keystore" -alias deeprelay -keyalg RSA -keysize 2048 \
        -validity 10000 -dname 'CN=Kaisen' -storetype PKCS12 \
        -storepass:file "$key_dir/password" >/dev/null 2>&1
    printf '署名鍵を作成しました。バックアップしてください。 %s\n' "$key_dir"
fi
password=$(cat "$key_dir/password")

# Godotが作る一時ファイルと署名のパスワードを、プロジェクトに残さないための作業場所。
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
mkdir -p "$work/project" "$work/config/godot"
cp -R "$project_dir/project.godot" "$project_dir/main.tscn" "$project_dir/scripts" "$project_dir/assets" "$work/project/"

cat > "$work/config/godot/editor_settings-3.tres" <<EOF
[gd_resource type="EditorSettings" format=2]

[resource]
export/android/android_sdk_path = "$sdk"
export/android/debug_keystore = "$key_dir/release.keystore"
export/android/debug_keystore_user = "deeprelay"
export/android/debug_keystore_pass = "$password"
EOF

cat > "$work/project/export_presets.cfg" <<EOF
[preset.0]

name="Android"
platform="Android"
runnable=true
custom_features=""
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path=""
script_export_mode=1
script_encryption_key=""

[preset.0.options]

custom_template/debug="$templates/android_debug.apk"
custom_template/release="$templates/android_release.apk"
custom_build/use_custom_build=false
architectures/armeabi-v7a=true
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=$x86_64
keystore/release="$key_dir/release.keystore"
keystore/release_user="deeprelay"
keystore/release_password="$password"
version/code=$code
version/name="$version"
package/unique_name="org.deeprelay.game"
package/name="Kaisen"
package/signed=true
launcher_icons/main_192x192="res://assets/android/icon_192.png"
launcher_icons/adaptive_foreground_432x432="res://assets/android/icon_foreground_432.png"
launcher_icons/adaptive_background_432x432="res://assets/android/icon_background_432.png"
screen/immersive_mode=true
screen/support_small=true
screen/support_normal=true
screen/support_large=true
screen/support_xlarge=true
permissions/internet=true
permissions/access_network_state=true
EOF

install -d -m 755 "$project_dir/export"
# export/ はGitの管理外。Godotにも読み込ませない。
touch "$project_dir/export/.gdignore"
suffix=
[ "$x86_64" = true ] && suffix=-emulator
output="$project_dir/export/kaisen-$version$suffix.apk"
log="$work/log"
XDG_CONFIG_HOME=$work/config "$engine" --no-window --path "$work/project" --editor --quit > "$log" 2>&1 || true
XDG_CONFIG_HOME=$work/config "$engine" --no-window --path "$work/project" --export Android "$work/out.apk" >> "$log" 2>&1 || true
if [ ! -s "$work/out.apk" ]; then
    sed "s/$password/****/g" "$log" >&2
    fail '書き出しに失敗しました。'
fi
signer=$(find "$sdk/build-tools" -name apksigner | sort -V | tail -n 1)
"$signer" verify "$work/out.apk" || fail 'APKの署名を確認できません。'
install -m 644 "$work/out.apk" "$output"
printf 'APKを書き出しました。 %s\n' "$output"
