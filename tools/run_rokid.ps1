param(
    [string]$Godot = "godot",
    [switch]$FullSbs
)

$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    Write-Error "Godot executable not found: $Godot"
    exit 1
}
$gameArguments = @("--path", $projectRoot, "--xr-mode", "off", "--", "--rokid")
if ($FullSbs) { $gameArguments += "--rokid-full-sbs" }
& $Godot @gameArguments
exit $LASTEXITCODE
