# Each case starts in a fresh isolated save. Invoke from any directory.
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$EvidenceDirectory
)
$ErrorActionPreference = 'Stop'
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$project = Split-Path $PSScriptRoot
if (Test-Path -LiteralPath $EvidenceDirectory) { throw "Choose a new evidence directory." }
$root = (New-Item -ItemType Directory -Path $EvidenceDirectory).FullName
$settings = @{
    OUTPOST_REGIONAL_SAVES='1'; OUTPOST_LIVE_ISLAND_OWNER='1'
    OUTPOST_SURFACE_EXCHANGE='1'; OUTPOST_NATIVE_SECTION_COLLISION='1'
    OUTPOST_RECOVERY_RELEASE='1'; APPDATA=(Join-Path $root 'baseline')
}
$original = @{}
function RunFixture($label,[string[]]$arguments,$marker,[switch]$Crash) {
    $log = Join-Path $root "$label.log"
    # Console wrapper delegates to the engine. The injection marker and the
    # independently restarted verifier establish the boundary on Windows.
    $ErrorActionPreference = 'Continue'
    & $Godot --headless --path $project --quit-after 3600 --script res://tests/outpost_recovery_v2.gd -- @arguments *> $log
    $exitCode = $LASTEXITCODE
    if ((!$Crash -and $exitCode -ne 0) -or
        !(Select-String -LiteralPath $log -SimpleMatch $marker -Quiet) -or
        (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|FAIL|ERROR:' -Quiet)) {
        throw "Failed $label (exit $exitCode). Inspect $log"
    }
    Write-Output "$label passed"
}
try {
    foreach ($name in $settings.Keys) {
        $original[$name] = [Environment]::GetEnvironmentVariable($name)
        [Environment]::SetEnvironmentVariable($name,$settings[$name])
    }
    New-Item -ItemType Directory -Path $env:APPDATA | Out-Null
    RunFixture 'baseline' @('exchange') 'LIVE EXCHANGE PASS'
    foreach ($material in 'sand','stone_tool') {
        foreach ($action in 'place','break') {
            foreach ($stage in 'staged','published','after') {
                $label = "$material-$action-$stage"
                $env:APPDATA = Join-Path $root $label
                $source = if ($action -eq 'place') { $settings.APPDATA } else { Join-Path $root "$material-place-after" }
                Copy-Item -LiteralPath $source -Destination $env:APPDATA -Recurse
                $arguments = @('exchange_reload','edit_crash',$action,$stage)
                if ($material -eq 'stone_tool') { $arguments += $material }
                RunFixture "$label-kill" $arguments "EDIT TERMINATING $stage" -Crash
                RunFixture "$label-restart" ($arguments + 'verify') 'EDIT CRASH VERIFY PASS'
            }
        }
    }
} finally {
    foreach ($name in $original.Keys) { [Environment]::SetEnvironmentVariable($name,$original[$name]) }
}