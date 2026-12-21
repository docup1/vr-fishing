#!/bin/sh
# Usage: sh tests/run_checks.sh /path/to/Godot
set -u
godot=${1:-godot}
if ! command -v "$godot" >/dev/null 2>&1; then
    printf 'Godot executable not found: %s\n' "$godot" >&2
    exit 1
fi
project_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
log_file=$(mktemp "${TMPDIR:-/tmp}/boxfish-check.XXXXXXXX") || exit 1
trap 'rm -f -- "$log_file"' EXIT HUP INT TERM
failures=0
for test in story_playthrough.gd story_playthrough_vr.gd story_vr_layout.gd story_fish_contract.gd dialogue_lines.gd fish_presentation.gd lake_routes.gd flow.gd vr_flow.gd simulator_flow.gd vr_trip.gd vr_fishing_playthrough.gd vr_rod_hands.gd tuning_flow.gd persistence_flow.gd vr_gestures.gd narrative_flow.gd model_contract.gd desktop_model_contract.gd model_alignment.gd world_flow.gd story_content.gd story_layout.gd boss_zones.gd gui_controller_guide.gd remote_tuning_flow.gd rokid_flow.gd; do
    if [ "$test" = story_vr_layout.gd ] || [ "$test" = story_playthrough_vr.gd ] || [ "$test" = simulator_flow.gd ] || [ "$test" = vr_trip.gd ] || [ "$test" = gui_controller_guide.gd ] || [ "$test" = remote_tuning_flow.gd ]; then
        "$godot" --headless --path "$project_root" --xr-mode off --script "res://tests/$test" -- --simulate-vr >"$log_file" 2>&1
    elif [ "$test" = rokid_flow.gd ]; then
        "$godot" --headless --path "$project_root" --xr-mode off --script "res://tests/$test" -- --rokid >"$log_file" 2>&1
    else
        "$godot" --headless --path "$project_root" --xr-mode off --script "res://tests/$test" >"$log_file" 2>&1
    fi
    status=$?
    if [ "$status" -ne 0 ] || grep -Eq '^(SCRIPT ERROR|ERROR):' "$log_file"; then
        printf 'FAIL %s (exit %s)\n' "$test" "$status"
        cat "$log_file"
        failures=$((failures + 1))
    else
        printf 'PASS %s\n' "$test"
    fi
done
[ "$failures" -eq 0 ] || exit 1
printf 'All headless checks passed.\n'
