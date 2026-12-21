param(
    [string]$Godot = "godot"
)

$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    Write-Host "Godot executable not found: $Godot"
    exit 1
}
$tests = @(
    "story_playthrough.gd", "story_playthrough_vr.gd", "story_vr_layout.gd", "story_fish_contract.gd", "dialogue_lines.gd", "fish_presentation.gd", "lake_routes.gd", "flow.gd", "vr_flow.gd", "simulator_flow.gd", "vr_trip.gd", "vr_fishing_playthrough.gd", "vr_rod_hands.gd", "tuning_flow.gd",
    "persistence_flow.gd", "vr_gestures.gd", "narrative_flow.gd",
    "model_contract.gd", "desktop_model_contract.gd", "model_alignment.gd", "world_flow.gd",
    "story_content.gd", "story_layout.gd", "boss_zones.gd", "gui_controller_guide.gd", "remote_tuning_flow.gd", "rokid_flow.gd"
)
$failures = 0
foreach ($test in $tests) {
    $arguments = @("--headless", "--path", $projectRoot, "--xr-mode", "off", "--script", "res://tests/$test")
    if ($test -in @("story_vr_layout.gd", "story_playthrough_vr.gd", "simulator_flow.gd", "vr_trip.gd", "gui_controller_guide.gd", "remote_tuning_flow.gd")) { $arguments += @("--", "--simulate-vr") }
    if ($test -eq "rokid_flow.gd") { $arguments += @("--", "--rokid") }
    $output = & $Godot @arguments 2>&1 | ForEach-Object { "$_" }
    $exitCode = $LASTEXITCODE
    $errorsFound = @($output | Where-Object { $_ -match '^(SCRIPT ERROR|ERROR):' })
    if ($exitCode -ne 0 -or $errorsFound.Count -gt 0) {
        $failures++
        Write-Host "FAIL $test (exit $exitCode)"
        $output | ForEach-Object { Write-Host $_ }
    } else {
        Write-Host "PASS $test"
    }
}
if ($failures -gt 0) { exit 1 }
Write-Host "All $($tests.Count) headless checks passed."
