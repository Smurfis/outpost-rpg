param(
    [Parameter(Mandatory=$true)][string]$Godot,
    [string]$Repo = (Split-Path -Parent $PSScriptRoot),
    [switch]$Live,
    [switch]$FullCity,
    [switch]$CrashPairs
)
$ErrorActionPreference = "Stop"
$Godot = (Resolve-Path $Godot).Path
$Repo = (Resolve-Path $Repo).Path
$run = Join-Path ([System.IO.Path]::GetTempPath()) ("outpost-phase5-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $run | Out-Null
$oldAppData = $env:APPDATA
$oldLocal = $env:LOCALAPPDATA
$oldXdg = $env:XDG_DATA_HOME
$oldFlags = @{}
$flags = @("OUTPOST_CONNECTED_WATER","OUTPOST_PHYSICAL_CITY_VIEW","OUTPOST_NATIVE_SECTION_COLLISION","OUTPOST_NATIVE_CAVE_PRESENTATION","OUTPOST_DEEP_EXCAVATION","OUTPOST_REGIONAL_SAVES","OUTPOST_MULTI_OWNER_ACQUIRE","OUTPOST_MULTI_OWNER_STREAMING","OUTPOST_CAVE_OWNER_CANDIDATE","OUTPOST_GOBLIN_ENCOUNTERS")
foreach ($flag in $flags) { $oldFlags[$flag] = [Environment]::GetEnvironmentVariable($flag,"Process") }
$results = [System.Collections.Generic.List[object]]::new()
function Slot([string]$name) {
    $slot = Join-Path $run $name
    New-Item -ItemType Directory -Force -Path $slot | Out-Null
    $env:APPDATA = $slot
    $env:LOCALAPPDATA = $slot
    $env:XDG_DATA_HOME = $slot
}
function Run-Test([string]$name,[string]$script,[string[]]$extra=@(),[switch]$Killed) {
    $log = Join-Path $run ($name + ".log")
    $argv = @("--headless","--path",$Repo,"--script","res://tests/$script")
    if ($extra.Count -gt 0) { $argv += @("--"); $argv += $extra }
    # Process termination is expected only for explicit crash injection.
    # The following verify invocation must still exit zero.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & $Godot @argv 2>&1 | Out-File -Encoding utf8 $log
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    $output = Get-Content $log -Raw
    $ok = ($code -eq 0)
    if ($Killed) { $ok = ($code -ne 0 -and $output -match "PHASE5C INJECTED|PHASE5C COMMIT PASS") }
    if ($output -match "SCRIPT ERROR|Parse Error|Failed to load script|PHASE5[A-G].*failures;|PHASE5[A-G].*: [1-9][0-9]* failures") { $ok = $false }
    $results.Add([pscustomobject]@{name=$name;exit=$code;pass=$ok;log=$log})
    Write-Host "$name exit=$code pass=$ok"
    if (-not $ok) { throw "Acceptance failed: $name. See $log" }
}
try {
    foreach ($flag in $flags) { [Environment]::SetEnvironmentVariable($flag,$null,"Process") }
    $env:OUTPOST_NATIVE_SECTION_COLLISION="1"
    Slot "policy"
    Run-Test "5c-policy" "phase5c_excavation_policy_test.gd"
    Run-Test "5d-nav" "phase5d_native_navigation_test.gd"
    Run-Test "5e-access" "phase5e_settlement_access_test.gd"
    Run-Test "5f-water" "phase5f_connected_water_test.gd"
    Run-Test "5g-stratum" "phase5g_cave_stratum_test.gd"
    Run-Test "5a-cave" "phase5_native_cave_presentation_test.gd"
    Run-Test "5b-owner-candidate" "phase5b_cave_ownership_test.gd"
    if ($Live -or $CrashPairs) {
        Slot "excavation-nav"
        Run-Test "5c-prepare" "phase5c_excavation_live.gd" @("prepare")
        Run-Test "5d-live" "phase5c_excavation_live.gd" @("navigate")
        Slot "city-short"
        Run-Test "5e-entrance" "phase5e_settlement_live.gd"
        Slot "city-population"
        Run-Test "5e-population" "phase5e_settlement_live.gd" @("population")
        Slot "combined-preview"
        $env:OUTPOST_CONNECTED_WATER="1"
        $env:OUTPOST_PHYSICAL_CITY_VIEW="1"
        Run-Test "5fg-combined-city" "phase5e_settlement_live.gd"
        $env:OUTPOST_CONNECTED_WATER="0"
        $env:OUTPOST_PHYSICAL_CITY_VIEW="0"
    }
    if ($FullCity) {
        Slot "city-full"
        Run-Test "5e-full" "phase5e_settlement_live.gd" @("full")
        Run-Test "5e-resume" "phase5e_settlement_live.gd" @("resume")
        Slot "city-return"
        Run-Test "5e-return" "phase5e_settlement_live.gd" @("full","return")
    }
    if ($CrashPairs) {
        Slot "excavation-crash"
        Run-Test "crash-prepare" "phase5c_excavation_live.gd" @("prepare")
        foreach ($op in @("break","place")) {
            Run-Test "$op-timeout" "phase5c_excavation_live.gd" @($op,"timeout")
            foreach ($stage in @("staged","published","after")) {
                Run-Test "$op-$stage" "phase5c_excavation_live.gd" @($op,$stage) -Killed
                Run-Test "$op-$stage-verify" "phase5c_excavation_live.gd" @($op,"verify",$stage)
            }
        }
    }
} finally {
    $env:APPDATA=$oldAppData
    $env:LOCALAPPDATA=$oldLocal
    $env:XDG_DATA_HOME=$oldXdg
    foreach ($flag in $flags) { [Environment]::SetEnvironmentVariable($flag,$oldFlags[$flag],"Process") }
    $results | ConvertTo-Json -Depth 4 | Out-File -Encoding utf8 (Join-Path $run "results.json")
    Write-Host "Phase 5 logs and isolated saves: $run"
}
