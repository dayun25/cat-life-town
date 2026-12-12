# Exports an Android-only, locally signed preview without accessing release keys or real saves.
# Example: pwsh scripts/build_android_preview.ps1 -Godot C:/.../Godot_v4.8-stable_win64_console.exe
[CmdletBinding()]
param(
    [string]$Godot = "godot",
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [string]$JavaHome = $env:JAVA_HOME,
    [int]$Code = 1,
    [switch]$Emulator,
    [string]$OutDir = "",
    [string]$Template = ""
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $AndroidSdk) { $AndroidSdk = $env:ANDROID_SDK_ROOT }
if (-not $AndroidSdk -or -not $JavaHome) { throw "Set ANDROID_HOME and JAVA_HOME first" }
if (!$OutDir) { $OutDir = Join-Path $root "build/android-preview" }
if ($Code -lt 1) { throw "Version code must be positive" }
$bt = Get-ChildItem (Join-Path $AndroidSdk "build-tools") -Directory | Where-Object Name -Match '^\d+\.\d+\.\d+$' | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$bt) { throw "No Android Build Tools under $AndroidSdk" }
$env:JAVA_HOME = $JavaHome
$env:ANDROID_HOME = $AndroidSdk
$java = Join-Path $JavaHome "bin/java.exe"
$keytool = Join-Path $JavaHome "bin/keytool.exe"
$align = Join-Path $bt.FullName "zipalign.exe"
$signer = Join-Path $bt.FullName "lib/apksigner.jar"
$apktool = Join-Path $bt.FullName "aapt.exe"
$apkname = if ($Emulator) { "CatLifeTown-emulator" } else { "CatLifeTown-preview" }
$Godot = (Get-Command $Godot).Source
$target = (New-Item -ItemType Directory -Force -Path $OutDir).FullName
$stage = Join-Path $target "stage"
$key = Join-Path $target "local-preview.keystore"
$apk = Join-Path $target "$apkname.apk"

function Invoke-BuildStep([string]$program, [string[]]$arguments, [string]$logName) {
    $log = Join-Path $target $logName
    & $program @arguments *> $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:|ERROR:|FATAL:|Export failed' -Quiet)) {
        Get-Content -LiteralPath $log | Select-Object -Last 35
        throw "$logName failed, see $log"
    }
}

# A unique staging tree on every invocation prevents accidental inclusion of old assets.
$src = Join-Path $stage ([guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $src | Out-Null
foreach ($name in "assets","core","data","ui","world","minigames","packs","locale","translations","project.godot","icon.svg","icon.svg.import") {
    $item = Join-Path $root $name
    if (Test-Path -LiteralPath $item) { Copy-Item -LiteralPath $item -Destination $src -Recurse }
}
$presets = Get-Content -Raw -Encoding UTF8 (Join-Path $root "export_presets.template.cfg")
$presets = ($presets -split '(?m)^\[preset\.1\]')[0]
$presets = $presets -replace '(?m)^package/signed=.*$', 'package/signed=false'
$presets = $presets -replace '(?m)^package/unique_name=.*$', 'package/unique_name="com.catlifetown.game.preview"'
$presets = $presets -replace '(?m)^package/name=.*$', 'package/name="猫咪生活小镇·试玩"'
$presets = $presets -replace '(?m)^version/code=.*$', ("version/code=" + $Code)
$presets = $presets -replace '(?m)^version/name=.*$', ('version/name="1.0-preview.' + $Code + '"')
$presets = $presets -replace '(?m)^include_filter=.*$', 'include_filter="assets/fonts/OFL.txt"'
if ($Template) {
    $presets = $presets -replace '(?m)^custom_template/release=.*$', ('custom_template/release="' + (Resolve-Path $Template).Path.Replace('\','/') + '"')
}
if ($Emulator) {
    $presets = $presets -replace 'architectures/x86_64=false','architectures/x86_64=true' -replace 'architectures/arm64-v8a=true','architectures/arm64-v8a=false' -replace 'architectures/armeabi-v7a=true','architectures/armeabi-v7a=false'
}
[IO.File]::WriteAllText((Join-Path $src "export_presets.cfg"),$presets,[Text.UTF8Encoding]::new($false))
$unsigned = Join-Path $target "$apkname-unsigned.apk"
$aligned = Join-Path $target "$apkname-aligned.apk"
Invoke-BuildStep $Godot @('--headless','--path',$src,'--import') "$apkname-import.log"
Invoke-BuildStep $Godot @('--headless','--path',$src,'--export-release','Android',$unsigned) "$apkname-export.log"
Invoke-BuildStep $align @('-f','-P','16','4',$unsigned,$aligned) "$apkname-align.log"
# This key is exclusively for the .preview application. Never upload it to a release channel.
if (!(Test-Path -LiteralPath $key)) {
    Invoke-BuildStep $keytool @('-genkeypair','-keystore',$key,'-storepass','android','-keypass','android','-alias','androiddebugkey','-keyalg','RSA','-keysize','2048','-validity','3650','-dname','CN=Local Preview, O=CatLifeTown, C=CN') "preview-key.log"
}
Invoke-BuildStep $java @('-jar',$signer,'sign','--ks',$key,'--ks-key-alias','androiddebugkey','--ks-pass','pass:android','--out',$apk,$aligned) "$apkname-sign.log"
Invoke-BuildStep $java @('-jar',$signer,'verify','--verbose','--print-certs',$apk) "$apkname-verify.log"
Invoke-BuildStep $align @('-c','-P','16','4',$apk) "$apkname-check.log"
Invoke-BuildStep $apktool @('dump','badging',$apk) "$apkname-badging.log"
if (!(Select-String -Path "$target/$apkname-badging.log" -SimpleMatch "package: name='com.catlifetown.game.preview' versionCode='$Code'" -Quiet)) { throw "Incorrect preview package/version" }
$hash = (Get-FileHash $apk -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $apkname.apk" | Set-Content "$apk.sha256" -Encoding ASCII
Write-Output "Preview APK  $apk"
Write-Output "SHA256  $hash"
if ((Split-Path $src -Parent) -eq $stage -and (Split-Path $src -Leaf) -match '^[0-9a-f]{32}$') {
    Remove-Item -LiteralPath $src -Recurse -Force
}
