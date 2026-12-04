#!/bin/sh
set -eu

project_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
godot_bin=${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}
bridge_dir="$project_root/tools/rokid_mac_bridge"

if [ ! -x "$godot_bin" ]; then
    printf 'Godot not found: %s\nSet GODOT_BIN to its executable path.\n' "$godot_bin" >&2
    exit 1
fi

(cd "$bridge_dir" && swift build -c release --product RokidGodotBridge)
"$bridge_dir/.build/release/RokidGodotBridge" &
bridge_pid=$!
trap 'kill "$bridge_pid" 2>/dev/null || true' EXIT HUP INT TERM
"$godot_bin" --path "$project_root" --xr-mode off -- --rokid
