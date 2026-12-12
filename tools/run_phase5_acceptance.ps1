param(
    [Parameter(Mandatory=$true)][string]$Godot,
    [string]$Repo = (Split-Path -Parent $PSScriptRoot),
    [switch]$Live,
    [switch]$FullCity,
    [switch]$RegionalRelocation,
    [switch]$MultiOwner,
    [switch]$PhysicalSeam,
    [switch]$OwnerCrash,
    [switch]$CaveAcquisition,
    [switch]$Desktop,
    [switch]$CrashPairs,
    [ValidateRange(30,7200)][int]$TimeoutSeconds = 900,
    [switch]$AllowDirty,
    [switch]$CollectPolicyFailures,
    [switch]$CollectLiveFailures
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
$manifest = [ordered]@{head=$head;trackedDirty=($dirty.Count -gt 0);engine=$engineVersion;godot=$Godot;engineSha256=(Get-FileHash $Godot -Algorithm SHA256).Hash;repo=$Repo;started=[DateTime]::UtcNow.ToString("o");live=[bool]$Live;fullCity=[bool]$FullCity;regionalRelocation=[bool]$RegionalRelocation;multiOwner=[bool]$MultiOwner;physicalSeam=[bool]$PhysicalSeam;ownerCrash=[bool]$OwnerCrash;caveAcquisition=[bool]$CaveAcquisition;desktop=[bool]$Desktop;crashPairs=[bool]$CrashPairs;timeoutSeconds=$TimeoutSeconds}
$manifest | ConvertTo-Json | Out-File -Encoding utf8 (Join-Path $run "manifest.json")
$oldAppData = $env:APPDATA
$oldLocal = $env:LOCALAPPDATA
$oldXdg = $env:XDG_DATA_HOME
$oldFlags = @{}
$flags = @("OUTPOST_CONNECTED_WATER","OUTPOST_PHYSICAL_CITY_VIEW","OUTPOST_NATIVE_SECTION_COLLISION","OUTPOST_NATIVE_CAVE_PRESENTATION","OUTPOST_DEEP_EXCAVATION","OUTPOST_REGIONAL_SAVES","OUTPOST_MULTI_OWNER_ACQUIRE","OUTPOST_MULTI_OWNER_STREAMING","OUTPOST_CAVE_OWNER_CANDIDATE","OUTPOST_GOBLIN_ENCOUNTERS","OUTPOST_REGIONAL_OWNER_MIGRATION","OUTPOST_DURABLE_CAVE_PREVIEW","OUTPOST_LIVE_ISLAND_OWNER","OUTPOST_SURFACE_EXCHANGE","OUTPOST_RECOVERY_RELEASE","OUTPOST_FLOATING_ORIGIN")
foreach ($flag in $flags) { $oldFlags[$flag] = [Environment]::GetEnvironmentVariable($flag,"Process") }
$results = [System.Collections.Generic.List[object]]::new()
$laneFailures = [System.Collections.Generic.List[string]]::new()
function Slot([string]$name) {
    $slot = Join-Path $run $name
    New-Item -ItemType Directory -Force -Path $slot | Out-Null
    $env:APPDATA = $slot
    $env:LOCALAPPDATA = $slot
    $env:XDG_DATA_HOME = $slot
}
function Run-Test([string]$name,[string]$script,[string[]]$extra=@(),[switch]$Killed,[switch]$IndependentPolicy,[ValidateSet("","gl_compatibility","mobile")][string]$Renderer="") {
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
    # Compile the actual script and dependencies before running it: editor
    # import alone does not catch every preload failure. A broken script
    # can otherwise leave a SceneTree alive until the full timeout.
    $compileLog = Join-Path $run ($name + ".compile.log")
    $compileErr = Join-Path $run ($name + ".compile.stderr.log")
    $compileArgs = @("--headless","--path",$Repo,"--script","res://tests/$script","--check-only")
    $compileLine = ($compileArgs | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $compiler = Start-Process -FilePath $Godot -ArgumentList $compileLine -WorkingDirectory $Repo -PassThru -NoNewWindow -RedirectStandardOutput $compileLog -RedirectStandardError $compileErr
    $compileTimeout = -not $compiler.WaitForExit(60000)
    if ($compileTimeout) { try { $compiler.Kill() } catch { }; $compiler.WaitForExit() }
    $compileOutput = (Get-Content $compileLog -Raw) + "`n" + (Get-Content $compileErr -Raw)
    if ($compileTimeout -or $compiler.ExitCode -ne 0 -or $compileOutput -match 'SCRIPT ERROR|Parse Error|Failed to load script|Compile Error') {
        $results.Add([pscustomobject]@{name=$name;script=$script;arguments=$extra;renderer=$Renderer;exit=$compiler.ExitCode;pass=$false;timedOut=$compileTimeout;stage="compile";log=$compileLog;stderr=$compileErr;slot=$env:APPDATA})
        Write-Host "$name compile failed"
        Get-Content $compileLog -Tail 80 | Write-Host
        Get-Content $compileErr -Tail 120 | Write-Host
        if (-not ($IndependentPolicy -and $CollectPolicyFailures)) { throw "Compilation failed: $name" }
        return
    }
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
        $marker = if ($script -eq "outpost_column_recovery_live.gd") { "LIVE OWNER APPEND TERMINATING " + $extra[-1] } elseif ($extra -contains "staged") { "PHASE5C INJECTED STAGED TERMINATION" } elseif ($extra -contains "published") { "PHASE5C INJECTED PUBLISHED TERMINATION" } else { "PHASE5C COMMIT PASS" }
        $ok = (-not $timedOut -and $code -ne 0 -and $output -match [regex]::Escape($marker))
    } elseif ($script -eq "phase5c_excavation_live.gd") {
        $marker = if ($extra -contains "prepare") { "PHASE5C PREPARE PASS" } elseif ($extra -contains "navigate") { "PHASE5D LIVE NAVIGATION PASS" } elseif ($extra -contains "stations") { "PHASE6 STATION PASS" } elseif ($extra -contains "verify") { "PHASE5C VERIFY PASS" } elseif ($extra -contains "timeout") { "PHASE5C TIMEOUT PASS" } else { "PHASE5C COMMIT PASS" }
        $ok = ($ok -and $output -match [regex]::Escape($marker))
    } elseif ($script -eq "phase5e_settlement_live.gd") {
        $marker = if ($extra -contains "return") { "PHASE5E RETURN PASS" } elseif ($extra -contains "resume") { "PHASE5E RESUME PASS" } elseif ($extra -contains "population") { "PHASE5E POPULATION PASS" } elseif ($extra -contains "full") { "PHASE5E FULL DESCENT PASS" } else { "PHASE5E WALK PASS" }
        $ok = ($ok -and $output -match [regex]::Escape($marker))
    } elseif ($script -eq "outpost_recovery_v2.gd") {
        $ok = ($ok -and $output -match 'LIVE EXCHANGE PASS')
    } elseif ($script -eq "outpost_column_recovery_live.gd") {
        $marker = if ($extra -contains "append_verify") { "LIVE OWNER APPEND RESTART PASS " + $extra[-1] } elseif ($extra -contains "cave_acquire") { "LIVE CAVE ACQUIRE PASS" } elseif ($extra -contains "cave_blocked") { "LIVE CAVE BLOCKED PASS" } elseif ($extra -contains "cave") { "LIVE DRY CAVE RECOVERY PASS" } elseif ($extra -contains "acquire_surface") { "LIVE MULTI OWNER ACQUIRE PASS" } elseif ($extra -contains "blocked") { "LIVE MULTI OWNER BLOCKED PASS" } elseif ($extra -contains "walk_multi") { "LIVE PHYSICAL SEAM PASS multi=true" } elseif ($extra -contains "walk_legacy") { "LIVE PHYSICAL SEAM PASS multi=false" } elseif ($extra -contains "multi_resume") { "LIVE MULTI OWNER RESUME PASS" } elseif ($extra -contains "multi_travel") { "LIVE MULTI OWNER TRAVEL PASS" } elseif ($extra -contains "distant") { "LIVE REGIONAL RELOCATION PASS distant=true" } else { "LIVE REGIONAL RELOCATION PASS distant=false" }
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
    if (-not $ok) {
        # Keep exact engine failure visible in CI job logs as well as artifacts.
        Get-Content $log -Tail 80 | Write-Host
        Get-Content $err -Tail 120 | Write-Host
        if (-not ($IndependentPolicy -and $CollectPolicyFailures)) { throw "Acceptance failed: $name. See $log and $err" }
    }
}
function Run-Lane([string]$name,[scriptblock]$body) {
    try { & $body } catch {
        $laneFailures.Add($name)
        Write-Host "LIVE LANE FAILED: $name : $_"
        if (-not $CollectLiveFailures) { throw }
    }
}
try {
    foreach ($flag in $flags) { [Environment]::SetEnvironmentVariable($flag,$null,"Process") }
    $env:OUTPOST_NATIVE_SECTION_COLLISION="1"
    Slot "policy-5c-policy"
    Run-Test "5c-policy" "phase5c_excavation_policy_test.gd" -IndependentPolicy
    Slot "policy-5d-nav"
    Run-Test "5d-nav" "phase5d_native_navigation_test.gd" -IndependentPolicy
    Slot "policy-5e-access"
    Run-Test "5e-access" "phase5e_settlement_access_test.gd" -IndependentPolicy
    Slot "policy-5f-water"
    Run-Test "5f-water" "phase5f_connected_water_test.gd" -IndependentPolicy
    Slot "policy-5g-stratum"
    Run-Test "5g-stratum" "phase5g_cave_stratum_test.gd" -IndependentPolicy
    Slot "policy-6a-physical-reach"
    Run-Test "6a-physical-reach" "phase6a_native_interaction_test.gd" -IndependentPolicy
    Slot "policy-6-regional-topology"
    Run-Test "6-regional-topology" "phase6_regional_topology_test.gd" -IndependentPolicy
    Slot "policy-6-regional-migration"
    Run-Test "6-regional-migration" "phase6_regional_migration_test.gd" -IndependentPolicy
    Slot "policy-6-live-topology-refresh"
    Run-Test "6-live-topology-refresh" "phase6_live_topology_refresh_test.gd" -IndependentPolicy
    Slot "policy-6-native-cave-policy"
    Run-Test "6-native-cave-policy" "phase6_native_cave_policy_test.gd" -IndependentPolicy
    Slot "policy-6-cave-population"
    Run-Test "6-cave-population" "phase6_cave_population_test.gd" -IndependentPolicy
    Slot "policy-6-island-water"
    Run-Test "6-island-water" "phase6_island_water_test.gd" -IndependentPolicy
    Slot "policy-6d-render-diagnostics"
    Run-Test "6d-render-diagnostics" "phase6d_render_diagnostic_test.gd" -IndependentPolicy
    Slot "policy-5a-cave"
    Run-Test "5a-cave" "phase5_native_cave_presentation_test.gd" -IndependentPolicy
    Slot "policy-5b-owner-candidate"
    Run-Test "5b-owner-candidate" "phase5b_cave_ownership_test.gd" -IndependentPolicy
    $failedPolicies = @($results | Where-Object { -not $_.pass })
    if ($failedPolicies.Count -gt 0) { throw ("Independent policy acceptance failed: " + (($failedPolicies | ForEach-Object { $_.name }) -join ", ")) }
    if ($Live -or $Desktop) {
        Run-Lane "hud" {
            Slot "hud-headless"
            Run-Test "6b-hud" "phase6b_restoration_hud_test.gd"
        }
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

        Run-Lane "excavation-navigation" {
            Slot "excavation-nav"
            Run-Test "5c-prepare" "phase5c_excavation_live.gd" @("prepare")
            Run-Test "5d-live" "phase5c_excavation_live.gd" @("navigate")
        }
        Run-Lane "excavation-stations" {
            Slot "excavation-stations"
            Run-Test "6-station-prepare" "phase5c_excavation_live.gd" @("prepare")
            Run-Test "6-station-live" "phase5c_excavation_live.gd" @("stations")
        }
        Run-Lane "city-entrance" {
            Slot "city-short"
            Run-Test "5e-entrance" "phase5e_settlement_live.gd"
        }
        Run-Lane "city-population" {
            Slot "city-population"
            Run-Test "5e-population" "phase5e_settlement_live.gd" @("population")
        }
        Run-Lane "combined-city-preview" {
            Slot "combined-preview"
            $env:OUTPOST_CONNECTED_WATER="1"
            $env:OUTPOST_PHYSICAL_CITY_VIEW="1"
            try { Run-Test "5fg-combined-city" "phase5e_settlement_live.gd" }
            finally {
                $env:OUTPOST_CONNECTED_WATER="0"
                $env:OUTPOST_PHYSICAL_CITY_VIEW="0"
            }
        }
    }
    if ($FullCity) {
        # One continuous logical journey across independent processes.
        # Only the first process travels to the exterior via site command.
        Slot "city-full"
        Run-Test "5e-full" "phase5e_settlement_live.gd" @("full")
        Run-Test "5e-resume" "phase5e_settlement_live.gd" @("resume")
        Run-Test "5e-return" "phase5e_settlement_live.gd" @("resume","return")
    }
    if ($RegionalRelocation) {
        foreach ($mode in @("near","distant")) {
            Run-Lane ("regional-" + $mode) {
                Slot ("regional-" + $mode)
                # Real first-owner exchange through the production handoff,
                # never synthesize a ledger or edit the island height map.
                $env:OUTPOST_LIVE_ISLAND_OWNER="1"
                $env:OUTPOST_SURFACE_EXCHANGE="1"
                $env:OUTPOST_RECOVERY_RELEASE="1"
                $env:OUTPOST_GOBLIN_ENCOUNTERS="0"
                try {
                    Run-Test ("regional-prepare-" + $mode) "outpost_recovery_v2.gd" @("exchange")
                    $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                    $env:OUTPOST_SURFACE_EXCHANGE="0"
                    $env:OUTPOST_RECOVERY_RELEASE="0"
                    $extra = @("relocate_only")
                    if ($mode -eq "distant") { $extra += "distant" }
                    Run-Test ("regional-relocate-" + $mode) "outpost_column_recovery_live.gd" $extra
                } finally {
                    $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                    $env:OUTPOST_SURFACE_EXCHANGE="0"
                    $env:OUTPOST_RECOVERY_RELEASE="0"
                    $env:OUTPOST_GOBLIN_ENCOUNTERS=$null
                }
            }
        }
    }
    if ($MultiOwner -or $PhysicalSeam) {
        Run-Lane "multi-owner-acquire-travel-restart" {
            Slot "multi-owner"
            $env:OUTPOST_LIVE_ISLAND_OWNER="1"
            $env:OUTPOST_SURFACE_EXCHANGE="1"
            $env:OUTPOST_RECOVERY_RELEASE="1"
            $env:OUTPOST_GOBLIN_ENCOUNTERS="0"
            try {
                Run-Test "multi-prepare" "outpost_recovery_v2.gd" @("exchange")
                $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                $env:OUTPOST_SURFACE_EXCHANGE="0"
                $env:OUTPOST_RECOVERY_RELEASE="0"
                $env:OUTPOST_REGIONAL_OWNER_MIGRATION="1"
                $env:OUTPOST_MULTI_OWNER_ACQUIRE="1"
                Run-Test "multi-acquire" "outpost_column_recovery_live.gd" @("acquire_surface")
                $env:OUTPOST_REGIONAL_OWNER_MIGRATION="0"
                $env:OUTPOST_MULTI_OWNER_ACQUIRE="0"
                Run-Test "multi-blocked" "outpost_column_recovery_live.gd" @("blocked")
                Run-Test "multi-travel" "outpost_column_recovery_live.gd" @("multi_travel")
                Run-Test "multi-resume" "outpost_column_recovery_live.gd" @("multi_resume")
                if ($PhysicalSeam) {
                    Run-Lane "native-native-seam" { Run-Test "walk-multi" "outpost_column_recovery_live.gd" @("walk_multi") }
                    Run-Lane "native-legacy-seam" { Run-Test "walk-legacy" "outpost_column_recovery_live.gd" @("walk_legacy") }
                }
            } finally {
                $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                $env:OUTPOST_SURFACE_EXCHANGE="0"
                $env:OUTPOST_RECOVERY_RELEASE="0"
                $env:OUTPOST_REGIONAL_OWNER_MIGRATION="0"
                $env:OUTPOST_MULTI_OWNER_ACQUIRE="0"
                $env:OUTPOST_GOBLIN_ENCOUNTERS=$null
            }
        }
    }
    if ($OwnerCrash) {
        foreach ($stage in @("before_intent","intent","backup","primary","marker")) {
            Run-Lane ("owner-crash-" + $stage) {
                Slot ("owner-crash-" + $stage)
                $env:OUTPOST_LIVE_ISLAND_OWNER="1"
                $env:OUTPOST_SURFACE_EXCHANGE="1"
                $env:OUTPOST_RECOVERY_RELEASE="1"
                $env:OUTPOST_GOBLIN_ENCOUNTERS="0"
                try {
                    Run-Test ("append-prepare-" + $stage) "outpost_recovery_v2.gd" @("exchange")
                    $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                    $env:OUTPOST_SURFACE_EXCHANGE="0"
                    $env:OUTPOST_RECOVERY_RELEASE="0"
                    $env:OUTPOST_REGIONAL_OWNER_MIGRATION="1"
                    $env:OUTPOST_MULTI_OWNER_ACQUIRE="1"
                    Run-Test ("append-kill-" + $stage) "outpost_column_recovery_live.gd" @("acquire_surface",$stage) -Killed
                    $env:OUTPOST_REGIONAL_OWNER_MIGRATION="0"
                    $env:OUTPOST_MULTI_OWNER_ACQUIRE="0"
                    Run-Test ("append-restart-" + $stage) "outpost_column_recovery_live.gd" @("append_verify",$stage)
                } finally {
                    $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                    $env:OUTPOST_SURFACE_EXCHANGE="0"
                    $env:OUTPOST_RECOVERY_RELEASE="0"
                    $env:OUTPOST_REGIONAL_OWNER_MIGRATION="0"
                    $env:OUTPOST_MULTI_OWNER_ACQUIRE="0"
                    $env:OUTPOST_GOBLIN_ENCOUNTERS=$null
                }
            }
        }
    }
    if ($CaveAcquisition) {
        Run-Lane "actual-cave-acquisition-restart" {
            Slot "cave-acquisition"
            $env:OUTPOST_LIVE_ISLAND_OWNER="1"
            $env:OUTPOST_SURFACE_EXCHANGE="1"
            $env:OUTPOST_RECOVERY_RELEASE="1"
            $env:OUTPOST_GOBLIN_ENCOUNTERS="0"
            try {
                Run-Test "cave-prepare" "outpost_recovery_v2.gd" @("exchange")
                # The explicit runner owns this fresh disposable directory.
                # Locate the actual prepared Godot slot; never touch real saves.
                $checkpoints = @(Get-ChildItem -LiteralPath $env:APPDATA -Recurse -File -Filter "recovery-v2-player.json")
                if ($checkpoints.Count -ne 1) { throw "Expected exactly one isolated recovery checkpoint" }
                $permit = Join-Path $checkpoints[0].DirectoryName "outpost_cave_preview.allow"
                if (Test-Path -LiteralPath $permit) { throw "Unexpected existing cave permit" }
                Set-Content -LiteralPath $permit -Value "OUTPOST_DISPOSABLE_CAVE_PREVIEW_V1" -NoNewline -Encoding utf8NoBOM
                $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                $env:OUTPOST_SURFACE_EXCHANGE="0"
                $env:OUTPOST_RECOVERY_RELEASE="0"
                $env:OUTPOST_REGIONAL_OWNER_MIGRATION="1"
                $env:OUTPOST_MULTI_OWNER_ACQUIRE="1"
                Run-Test "cave-acquire" "outpost_column_recovery_live.gd" @("cave_acquire")
                $env:OUTPOST_REGIONAL_OWNER_MIGRATION="0"
                $env:OUTPOST_MULTI_OWNER_ACQUIRE="0"
                Run-Test "cave-blocked" "outpost_column_recovery_live.gd" @("cave_blocked")
                Run-Test "cave-recover" "outpost_column_recovery_live.gd" @("cave")
            } finally {
                $env:OUTPOST_LIVE_ISLAND_OWNER="0"
                $env:OUTPOST_SURFACE_EXCHANGE="0"
                $env:OUTPOST_RECOVERY_RELEASE="0"
                $env:OUTPOST_REGIONAL_OWNER_MIGRATION="0"
                $env:OUTPOST_MULTI_OWNER_ACQUIRE="0"
                $env:OUTPOST_GOBLIN_ENCOUNTERS=$null
            }
        }
    }
    if ($CrashPairs) {

        # The committed break is the prerequisite for the place sequence.
        # A failed pair must not be followed by a dependent mutation.
        Run-Lane "excavation-crash-pairs" {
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
    }
    if ($laneFailures.Count -gt 0) { throw ("Live acceptance lanes failed: " + ($laneFailures -join ", ")) }
} finally {
    $env:APPDATA=$oldAppData
    $env:LOCALAPPDATA=$oldLocal
    $env:XDG_DATA_HOME=$oldXdg
    foreach ($flag in $flags) { [Environment]::SetEnvironmentVariable($flag,$oldFlags[$flag],"Process") }
    $manifest.liveLaneFailures=@($laneFailures.ToArray())
    $manifest.finished=[DateTime]::UtcNow.ToString("o")
    $manifest.endHead=(& git -C $Repo rev-parse HEAD).Trim()
    $manifest.endTrackedDirty=(@(git -C $Repo status --porcelain --untracked-files=no).Count -gt 0)
    $manifest.exactHeadEvidence=($manifest.head -eq $manifest.endHead -and -not $manifest.trackedDirty -and -not $manifest.endTrackedDirty)
    $manifest | ConvertTo-Json | Out-File -Encoding utf8 (Join-Path $run "manifest.json")
    ConvertTo-Json -InputObject @($results.ToArray()) -Depth 4 | Out-File -Encoding utf8 (Join-Path $run "results.json")
    Write-Host "Phase 5/6 logs and isolated saves: $run"
}
