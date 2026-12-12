# pwsh -File tests/save_run.ps1 [-Godot <path to Godot 4.8 console executable>]
param([string]$Godot = "godot")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$name = "CatLifeSaveTest_" + [guid]::NewGuid().ToString("N")
$copy = Join-Path ([IO.Path]::GetTempPath()) $name
New-Item -ItemType Directory -Path $copy | Out-Null
try {
    foreach ($part in "assets","core","data","minigames","packs","ui","world","icon.svg","icon.svg.import") {
        Copy-Item -LiteralPath (Join-Path $root $part) -Destination $copy -Recurse
    }
    $testDir = New-Item -ItemType Directory -Path (Join-Path $copy "tests")
    Copy-Item -Path "$PSScriptRoot/save_*.gd","$PSScriptRoot/save_*.tscn" -Destination $testDir.FullName
    $project = Get-Content (Join-Path $root "project.godot") -Encoding utf8 -Raw
    $project = $project -replace '(?m)^config/name="[^"]*"', ('config/name="' + $name + '"')
    if (!$project.Contains('config/name="' + $name + '"') -or $project.Contains('config/use_custom_user_dir=true')) {
        throw "Cannot isolate user directory"
    }
    Set-Content -LiteralPath (Join-Path $copy "project.godot") -Value $project -Encoding utf8
    & $Godot --headless --path $copy --import *> (Join-Path $copy "import.log")
    if ($LASTEXITCODE -ne 0) { throw "Godot import failed in $copy" }
    $runLog = Join-Path $copy "save.log"
    & $Godot --headless --path $copy --quit-after 120 res://tests/save_regression.tscn *> $runLog
    $code = $LASTEXITCODE
    $output = Get-Content -LiteralPath $runLog -Encoding utf8 -Raw
    Write-Output $output
    if ($code -ne 0 -or $output -match "SCRIPT ERROR|ERROR:" -or $output -notmatch "SAVE_REGRESSION_OK") {
        throw "Godot save regression failed ($code). Logs in $copy"
    }
    $resolved = (Resolve-Path -LiteralPath $copy).Path
    if ($resolved -eq [IO.Path]::GetFullPath($copy) -and (Split-Path $resolved -Leaf) -eq $name) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
} catch {
    Write-Warning "Kept test copy $copy"
    throw
}
