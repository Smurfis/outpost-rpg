# This file defines testable launcher functions, without running a game.
function Resolve-OutpostRenderer {
    param([scriptblock]$Probe)
    foreach ($candidate in @('VulkanMobile','OpenGL')) {
        if (& $Probe $candidate) { return $candidate }
    }
    throw 'Neither Vulkan Mobile nor OpenGL passed the graphical startup probe. Try an explicit renderer or update the graphics driver.'
}
function Test-OutpostRenderer {
    param([string]$Executable,[string]$Project,[string]$Candidate,[int]$TimeoutMs = 25000)
    $method = if ($Candidate -eq 'VulkanMobile') { 'mobile' } else { 'gl_compatibility' }
    $driver = if ($Candidate -eq 'VulkanMobile') { 'vulkan' } else { 'opengl3' }
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('outpost-renderer-' + [guid]::NewGuid().ToString('N'))
    $oldAppData = $env:APPDATA
    $process = $null
    try {
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $env:APPDATA = $scratch
        $stdout = Join-Path $scratch 'stdout.log'
        $stderr = Join-Path $scratch 'stderr.log'
        $argsList = @('--path', ('"' + $Project + '"'), '--rendering-method', $method, '--rendering-driver', $driver, '--audio-driver', 'Dummy', '--resolution', '320x240', '-s', 'res://scripts/debug/renderer_startup_probe.gd')
        $process = Start-Process -FilePath $Executable -ArgumentList $argsList -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        if (-not $process.WaitForExit($TimeoutMs)) {
            $process.Kill()
            $process.WaitForExit()
            return $false
        }
        $process.Refresh()
        $marker = "OUTPOST_RENDERER_PROBE_OK $method $driver"
        $lines = @(Get-Content -LiteralPath $stdout -ErrorAction SilentlyContinue)
        return ($process.ExitCode -eq 0 -and $lines -contains $marker)
    } catch {
        Write-Warning "Renderer probe failed for ${Candidate}: $_"
        return $false
    } finally {
        if ($null -ne $process) { $process.Dispose() }
        $env:APPDATA = $oldAppData
        if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
