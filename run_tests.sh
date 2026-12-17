#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Sprite generation and profile saves must never touch the working tree or user data.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -R project.godot main.tscn assets scripts tests tools "$work/"
export XDG_DATA_HOME="$work/user"
run_test() {
    echo "Running $*"
    if ! timeout 600 "${GODOT_BIN:-godot3}" --path "$work" --no-window --audio-driver Dummy -s "$@" >"$work/log" 2>&1 ||
            grep -Eq 'SCRIPT ERROR|ERROR:' "$work/log"; then
        cat "$work/log" >&2
        exit 1
    fi
}
for test in tests/*.gd; do
    run_test "$test"
done
run_test tests/shared_ui.gd --touch
echo 'All tests passed'
