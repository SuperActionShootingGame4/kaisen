#!/bin/sh
set -eu

usage() {
    cat <<'USAGE'
使い方
  ./run.sh                       ゲームを起動
  ./run.sh --server [PORT] [CODE]  対戦サーバーを起動
  ./run.sh --enemy-editor        敵キャラエディタを起動
  ./run.sh --help                 使い方を表示

サーバーの既定ポートは 24636/UDP です。CODE を省略すると自動生成されます。
Godot 3.6 の実行ファイルを指定する場合は GODOT_BIN を設定してください。
USAGE
}

project_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
mode=game

case "${1:-}" in
    --help|-h)
        usage
        exit 0
        ;;
    --enemy-editor)
        shift
        set -- res://tools/enemy_editor/enemy_editor.tscn "$@"
        ;;
    --server)
        shift
        mode=server
        if [ "$#" -gt 2 ]; then
            usage >&2
            exit 2
        fi
        port=${1:-24636}
        code=${2:-}
        case "$port" in
            *[!0-9]*|??????*)
                printf '%s\n' 'ポートは 1〜65535 の整数で指定してください。' >&2
                exit 2
                ;;
        esac
        if [ "$port" -lt 1 ] || [ "$port" -gt 65535 ]; then
            printf '%s\n' 'ポートは 1〜65535 の整数で指定してください。' >&2
            exit 2
        fi
        case "$code" in
            *[!a-zA-Z0-9]*|?????????????????*)
                printf '%s\n' '招待コードは16文字以内の半角英数字で指定してください。' >&2
                exit 2
                ;;
        esac
        set -- -- "--relay-server=$port,$code"
        ;;
esac

if [ -n "${GODOT_BIN:-}" ]; then
    set_engine=$GODOT_BIN
elif [ "$mode" = server ]; then
    set_engine=
    for candidate in godot3.6-server godot3-server godot-server; do
        candidate_version=$("$candidate" --version 2>/dev/null) || continue
        case "$candidate_version" in
            3.6|3.6.*|3.6-*) set_engine=$candidate; break ;;
        esac
    done
else
    set_engine=
    for candidate in godot3.6 godot3 godot; do
        candidate_version=$("$candidate" --version 2>/dev/null) || continue
        case "$candidate_version" in
            3.6|3.6.*|3.6-*) set_engine=$candidate; break ;;
        esac
    done
fi

if [ -z "$set_engine" ]; then
    printf '%s\n' 'Godot 3.6 の実行ファイルが見つかりません。GODOT_BIN で指定してください。' >&2
    exit 1
fi

engine_version=$("$set_engine" --version 2>/dev/null) || {
    printf 'Godot を起動できません。実行ファイルを確認してください。 %s\n' "$set_engine" >&2
    exit 1
}
case "$engine_version" in
    3.6|3.6.*|3.6-*) ;;
    *)
        printf 'Godot 3.6 が必要です。指定されたバージョンは %s です。\n' "$engine_version" >&2
        exit 1
        ;;
esac

exec "$set_engine" --path "$project_dir" "$@"
