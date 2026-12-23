# Headless soak test, prints dispatch misses: ./check.ps1 [-Frames 20000] [-Press <press file>]   (Tools/game.ps1)
param([int]$Frames = 20000, [string]$Press = '')
& "$PSScriptRoot\..\..\..\Tools\game.ps1" check $PSScriptRoot -Frames $Frames -Press $Press
