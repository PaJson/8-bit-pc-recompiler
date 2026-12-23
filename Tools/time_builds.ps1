# time_builds.ps1 - build games from an empty build folder, one after the other, and time them: the wall time, the
# result line, the peak memory of all compilers together (cc1.exe, sampled every 0.25 s) and the exe's size.
#   Tools/time_builds.ps1 [-Proj <project tree>] <slug>...     (default project: this one; Tools/mkproj.sh makes others)
# Each game's build folder is emptied first (its dispatch_manifest.txt is kept), so the build compiles everything; the
# build's output is in build/time_out.txt and time_err.txt.
param([string]$Proj = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,
      [Parameter(Mandatory = $true, Position = 0, ValueFromRemainingArguments = $true)][string[]]$Slugs)
foreach ($g in $Slugs) {
    $d = (Get-ChildItem -LiteralPath (Join-Path $Proj 'Games') -Directory | ForEach-Object { Join-Path $_.FullName $g } |
          Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
    if (-not $d) { "{0,-24} no game folder" -f $g; continue }
    Get-ChildItem -LiteralPath (Join-Path $d 'build') -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne 'dispatch_manifest.txt' } | Remove-Item -Recurse -Force
    $b = [IO.Directory]::CreateDirectory((Join-Path $d 'build')).FullName       # the build's output goes in there
    $t0 = Get-Date
    $p = Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $d 'build.ps1')`"") `
        -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $b 'time_out.txt') -RedirectStandardError (Join-Path $b 'time_err.txt')
    $peak = 0
    while (-not $p.HasExited) {
        $ws = (Get-Process cc1 -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum
        if ($ws -gt $peak) { $peak = $ws }
        Start-Sleep -Milliseconds 250
    }
    $s = ((Get-Date) - $t0).TotalSeconds
    $last = (Get-Content -LiteralPath (Join-Path $b 'time_out.txt') | Where-Object { $_.Trim() } | Select-Object -Last 1)
    $exe = Get-ChildItem -LiteralPath (Join-Path $d 'build') -Filter *.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    "{0,-24} {1,6:N1} s  peak cc1 {2,5:N2} GB  exe {3}  | {4}" -f $g, $s, ($peak / 1GB),
        $(if ($exe) { '{0:N1} MB' -f ($exe.Length / 1MB) } else { 'MISSING' }), $last
}
