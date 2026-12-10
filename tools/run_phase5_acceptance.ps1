param(
    [Parameter(Mandatory=$true)][string]$Godot,
    [string]$Repo = (Split-Path -Parent $PSScriptRoot),
    [switch]$Live,
    [switch]$FullCity,
    [switch]$Desktop,
    [switch]$CrashPairs,
    [ValidateRange(30,7200)][int]$TimeoutSeconds = 900,
    [switch]$AllowDirty
)
$ErrorActionPreference = "Stop"
$Godot = (Resolve-Path $Godot).Path
$Repo = (Resolve-Path $Repo).Path
$run = Join-Path ([System.IO.Path]::GetTempPath()) ("outpost-phase5-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $run | Out-Null
# An exact-head report is not valid if the tested working tree changes.
$head = (& git -C $Repo rev-parse HEAD | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $head -notmatch '^[0-9a-f]{40}$') { throw "Cannot identify repository HEAD" }
$dirty = @(git -C $Repo status --porcelain --untracked-files=no)
if ($LASTEXITCODE -ne 0) { throw "Cannot inspect repository status" }
if ($dirty.Count -gt 0 -and -not $AllowDirty) { throw "Tracked working tree is dirty. Commit or use -AllowDirty for diagnostic-only evidence." }
$engineVersion = (& $Godot --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or -not $engineVersion) { throw "Godot version probe failed. Use the console executable." }
$manifest = [ordered]@{head=$head;trackedDirty=($dirty.Count -gt 0);engine=$engineVersion;godot=$Godot;engineSha256=(Get-FileHash $Godot -Algorithm SHA256).Hash;repo=$Repo;started=[DateTime]::UtcNow.ToString("o");live=[bool]$Live;fullCity=[bool]$FullCity;desktop=[bool]$Desktop;crashPairs=[bool]$CrashPairs;timeoutSeconds=$TimeoutSeconds}
$manifest | ConvertTo-Json | Out-File -Encoding utf8 (Join-Path $run "manifest.json")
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
function Run-Test([string]$name,[string]$script,[string[]]$extra=@(),[switch]$Killed,[ValidateSet("","gl_compatibility","mobile")][string]$Renderer="") {
    $log = Join-Path $run ($name + ".log")
    $err = Join-Path $run ($name + ".stderr.log")
    $argv = @("--path",$Repo,"--script","res://tests/$script")
    if ($Renderer) { $argv = @("--rendering-method",$Renderer,"--resolution","1280x720") + $argv }
    else { $argv = @("--headless") + $argv }
    if ($extra.Count -gt 0) { $argv += @("--"); $argv += $extra }
    # Only controlled arguments are accepted; quote paths with spaces.
    foreach ($arg in $argv) {
        if ($arg.Contains('"') -or $arg.Contains([char]10) -or $arg.Contains([char]13)) { throw "Invalid test argument" }
    }
    $argLine = ($argv | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $limit = if ($name -in @("5e-full","5e-return")) { [Math]::Max($TimeoutSeconds,3600) } else { $TimeoutSeconds }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $process = Start-Process -FilePath $Godot -ArgumentList $argLine -WorkingDirectory $Repo -PassThru -NoNewWindow -RedirectStandardOutput $log -RedirectStandardError $err
    $timedOut = -not $process.WaitForExit($limit * 1000)
    if ($timedOut) {
        try { $process.Kill() } catch { }
        $process.WaitForExit()
    }
    $code = $process.ExitCode
    $output = (Get-Content $log -Raw) + "`n" + (Get-Content $err -Raw)
    $ok = (-not $timedOut -and $code -eq 0)
    if ($Killed) {
        $marker = if ($extra -contains "staged") { "PHASE5C INJECTED STAGED TERMINATION" } elseif ($extra -contains "published") { "PHASE5C INJECTED PUBLISHED TERMINATION" } else { "PHASE5C COMMIT PASS" }
        $ok = (-not $timedOut -and $code -ne 0 -and $output -match [regex]::Escape($marker))
    } elseif ($script -eq "phase5c_excavation_live.gd") {
        $marker = if ($extra -contains "prepare") { "PHASE5C PREPARE PASS" } elseif ($extra -contains "navigate") { "PHASE5D LIVE NAVIGATION PASS" } elseif ($extra -contains "verify") { "PHASE5C VERIFY PASS" } elseif ($extra -contains "timeout") { "PHASE5C TIMEOUT PASS" } else { "PHASE5C COMMIT PASS" }
        $ok = ($ok -and $output -match [regex]::Escape($marker))
    } elseif ($script -eq "phase5e_settlement_live.gd") {
        $marker = if ($extra -contains "resume") { "PHASE5E RESUME PASS" } elseif ($extra -contains "population") { "PHASE5E POPULATION PASS" } else { "PHASE5E WALK PASS" }
        $ok = ($ok -and $output -match [regex]::Escape($marker))
    } else {
        $ok = ($ok -and $output -match '(?m)^PHASE[56][^\r\n]*:\s*0 failures\b')
    }
    # A zero-failure summary with a semicolon (5B) is valid.
    # Reject script errors even when Godot exits zero.
    if ($output -match 'SCRIPT ERROR|Parse Error|Failed to load script|PHASE[56][^\r\n]*:\s*[1-9][0-9]* failures\b') { $ok = $false }
    $clock.Stop()
    $results.Add([pscustomobject]@{name=$name;script=$script;arguments=$extra;renderer=$Renderer;exit=$code;pass=$ok;timedOut=$timedOut;seconds=[Math]::Round($clock.Elapsed.TotalSeconds,2);log=$log;stderr=$err;slot=$env:APPDATA})
    Write-Host "$name exit=$code pass=$ok timedOut=$timedOut"
    if (-not $ok) { throw "Acceptance failed: $name. See $log and $err" }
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
    Run-Test "6a-physical-reach" "phase6a_native_interaction_test.gd"
    Run-Test "6d-render-diagnostics" "phase6d_render_diagnostic_test.gd"
    Run-Test "5a-cave" "phase5_native_cave_presentation_test.gd"
    Run-Test "5b-owner-candidate" "phase5b_cave_ownership_test.gd"
    if ($Live -or $Desktop) {
        Slot "hud-headless"
        Run-Test "6b-hud" "phase6b_restoration_hud_test.gd"
    }
    if ($Desktop) {
        foreach ($renderer in @("gl_compatibility","mobile")) {
            Slot ("hud-" + $renderer)
            Run-Test ("6e-hud-" + $renderer) "phase6b_restoration_hud_test.gd" @("capture") -Renderer $renderer
            Slot ("entrance-" + $renderer)
            Run-Test ("6e-city-" + $renderer) "phase5e_settlement_live.gd" -Renderer $renderer
        }
    }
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
    $manifest.finished=[DateTime]::UtcNow.ToString("o")
    $manifest.endHead=(& git -C $Repo rev-parse HEAD).Trim()
    $manifest.endTrackedDirty=(@(git -C $Repo status --porcelain --untracked-files=no).Count -gt 0)
    $manifest.exactHeadEvidence=($manifest.head -eq $manifest.endHead -and -not $manifest.trackedDirty -and -not $manifest.endTrackedDirty)
    $manifest | ConvertTo-Json | Out-File -Encoding utf8 (Join-Path $run "manifest.json")
    ConvertTo-Json -InputObject @($results.ToArray()) -Depth 4 | Out-File -Encoding utf8 (Join-Path $run "results.json")
    Write-Host "Phase 5 logs and isolated saves: $run"
}
) { throw "Cannot identify repository HEAD" }
$dirty = @(git -C $Repo status --porcelain --untracked-files=no)
if ($LASTEXITCODE -ne 0) { throw "Cannot inspect repository status" }
if ($dirty.Count -gt 0 -and -not $AllowDirty) { throw "Tracked working tree is dirty. Commit or use -AllowDirty for diagnostic-only evidence." }
$engineVersion = (& $Godot --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or -not $engineVersion) { throw "Godot version probe failed. Use the console executable." }
$manifest = [ordered]@{head=$head;trackedDirty=($dirty.Count -gt 0);engine=$engineVersion;godot=$Godot;engineSha256=(Get-FileHash $Godot -Algorithm SHA256).Hash;repo=$Repo;started=[DateTime]::UtcNow.ToString("o");live=[bool]$Live;fullCity=[bool]$FullCity;crashPairs=[bool]$CrashPairs;timeoutSeconds=$TimeoutSeconds}
$manifest | ConvertTo-Json | Out-File -Encoding utf8 (Join-Path $run "manifest.json")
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
    $manifest.finished=[DateTime]::UtcNow.ToString("o")
    $manifest.endHead=(& git -C $Repo rev-parse HEAD | Out-String).Trim()
    $manifest.endTrackedDirty=(@(git -C $Repo status --porcelain --untracked-files=no).Count -gt 0)
    $manifest.exactHeadEvidence=($manifest.head -eq $manifest.endHead -and -not $manifest.trackedDirty -and -not $manifest.endTrackedDirty)
    $manifest | ConvertTo-Json | Out-File -Encoding utf8 (Join-Path $run "manifest.json")
    ConvertTo-Json -InputObject @($results.ToArray()) -Depth 4 | Out-File -Encoding utf8 (Join-Path $run "results.json")
    Write-Host "Phase 5/6 logs and isolated saves: $run"
}
