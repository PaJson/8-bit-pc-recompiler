# game.ps1 - build, check or play one game folder (Games/<platform>/<slug>/). Every game folder's build.ps1, check.ps1
# and play.ps1 is a short wrapper that calls this script (the launcher runs build.ps1), so this is the only copy.
#
#   Tools/game.ps1 build <game folder> [-Jobs N] [-Optimization O2]   recompile the ROM to C (generated/), build build/<exe>
#   Tools/game.ps1 check <game folder> [-Frames 20000] [-Press <file>]  headless run with SMS_NO_SAVE=1, prints dispatch misses
#   Tools/game.ps1 play  <game folder> [-Scale 3] [-Speed 1.0]          play; saves in <game folder>/saves/ (SMS_SAVE_DIR)
#
# The ROM is game.toml's `rom` (relative to the game folder), the exe is named after CMakeLists.txt's project(), the
# engine is Recomp/<engine of game.toml's platform>. -Jobs 0 = one compiler per logical processor. -Optimization is the
# gcc level of the generated C: a game that needs another level than O2 passes it in its build.ps1, where
# Tools/make_release.py reads it for the release. -Press: a file name relative to the current folder or to the game
# folder. The game runs in its folder (its *.ini files are read there), check in build/. The caller's current folder
# and environment are the same afterwards.
param(
    [Parameter(Mandatory = $true, Position = 0)][ValidateSet('build', 'check', 'play')][string]$Action,
    [Parameter(Mandatory = $true, Position = 1)][string]$Game,
    [ValidateRange(0, 64)][int]$Jobs = 0,
    [ValidateSet('O1', 'O2', 'O3')][string]$Optimization = 'O2',
    [int]$Frames = 20000,
    [string]$Press = '',
    [int]$Scale = 3,
    [double]$Speed = 1.0
)
$ErrorActionPreference = 'Stop'
$engines = @{ sms = 'smsggrecomp'; gg = 'smsggrecomp' }     # platform -> Recomp/<engine>, as in Tools/mkgame.py

$dir = (Resolve-Path -LiteralPath $Game).Path
$toml = Get-Content -LiteralPath (Join-Path $dir 'game.toml') -Raw
$cml = Get-Content -LiteralPath (Join-Path $dir 'CMakeLists.txt') -Raw
if ($toml -notmatch '(?m)^\s*rom\s*=\s*"([^"]+)"') { throw "$dir\game.toml has no rom = `"...`"" }
$rom = (Resolve-Path -LiteralPath ([IO.Path]::Combine($dir, $Matches[1]))).Path   # -LiteralPath: names with [ ]
if ($cml -notmatch '(?m)^\s*project\(\s*(\w+)') { throw "$dir\CMakeLists.txt has no project()" }
$exe = $Matches[1] + '.exe'
$plat = if ($toml -match '(?m)^\s*platform\s*=\s*"(\w+)"') { $Matches[1] } else { 'sms' }
if (-not $engines.ContainsKey($plat)) { throw "$dir\game.toml: no engine for platform `"$plat`" (Tools/game.ps1)" }
$engine = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..\Recomp\$($engines[$plat])")).Path
$pressFile = ''
if ($Press) {
    $p = if (Test-Path -LiteralPath $Press -PathType Leaf) { $Press } else { [IO.Path]::Combine($dir, $Press) }
    $pressFile = (Resolve-Path -LiteralPath $p).Path
}

$saved = @{}                       # environment variables to put back at the end
function Set-GameEnv([string]$Name, [string]$Value) {
    if (-not $saved.ContainsKey($Name)) { $saved[$Name] = [Environment]::GetEnvironmentVariable($Name) }
    [Environment]::SetEnvironmentVariable($Name, $Value)
}
# A native program's stderr lines become error records with 2>&1: under 'Stop' Windows PowerShell 5.1 (the launcher's)
# ends the script at the first one. Run natives with 'Continue' and look at their exit code instead.
function Invoke-Quiet([string]$Program, [object[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    & $Program @Arguments 2>&1 | ForEach-Object { "$_" }
}

$here = Get-Location
try {
    Set-Location -LiteralPath $dir
    switch ($Action) {
        'build' {
            Set-GameEnv 'PATH' "C:\msys64\ucrt64\bin;$env:PATH"
            $log = @(Invoke-Quiet (Join-Path $engine 'recompiler\build\SmsRecomp.exe') @($rom, '--game', 'game.toml'))
            if ($LASTEXITCODE -ne 0) { $log; throw "SmsRecomp failed (exit code $LASTEXITCODE): the build was not started" }
            $log | Select-String 'cg_emit|error|ERROR'
            & (Join-Path $engine 'tools\build_game.ps1') -ProjectRoot $dir -SkipRegenerate -Jobs $Jobs `
                -Optimization $Optimization 2>&1 | Select-Object -Last 2
        }
        'check' {
            Set-GameEnv 'SMS_NO_SAVE' '1'
            $a = @($rom, '--frames', $Frames, '--report', 'report.json')
            if ($pressFile) { $a += @('--press-file', $pressFile) }
            Set-Location -LiteralPath (Join-Path $dir 'build')
            Remove-Item -LiteralPath dispatch_misses.log -ErrorAction SilentlyContinue
            Invoke-Quiet (Join-Path $dir "build\$exe") $a | Select-String 'miss|exec\]|timing|stopped|does not match|\[stack\]|CRASH'
            '--- dispatch_misses.log:'; Get-Content -LiteralPath dispatch_misses.log -ErrorAction SilentlyContinue
        }
        'play' {
            $saves = [IO.Directory]::CreateDirectory((Join-Path $dir 'saves')).FullName
            Set-GameEnv 'SMS_SAVE_DIR' $saves
            & (Join-Path $dir "build\$exe") $rom --window $Scale --speed $Speed
        }
    }
}
finally {
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
    Set-Location -LiteralPath $here.Path
}
