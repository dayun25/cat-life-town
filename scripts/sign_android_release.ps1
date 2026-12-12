# Sign a verified GitHub Actions artifact with a Windows user-protected release key.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Tag,
    [Parameter(Mandatory)][string]$ArtifactDir,
    [string]$KeyDir = "$env:LOCALAPPDATA\CatLifeTown\signing"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$dir = (Resolve-Path -LiteralPath $ArtifactDir).Path
$meta = Get-Content -Raw -LiteralPath "$dir\version.txt" | ConvertFrom-StringData
if ($Tag -notmatch '^v\d+\.\d+\.\d+$' -or $meta.tag -cne $Tag -or $meta.version -cne $Tag.Substring(1)) { throw "Wrong version" }
$commit = git -C $root rev-parse --verify "refs/tags/$Tag^{commit}"
if ($LASTEXITCODE -or $meta.commit -cne $commit) { throw "Wrong commit" }
$cert = 'bdad6d6a4ca9892c5819971892932265b63e20388bfaf4f04da120d79a7853d7'
if ($meta.signer -ne $cert) { throw "Unexpected release certificate" }
$unsigned = "$dir\aligned.apk"
if ((Get-FileHash -LiteralPath $unsigned).Hash -ne ((Get-Content -LiteralPath "$dir\SHA256SUMS.txt") -split ' ')[0]) { throw "Artifact hash mismatch" }
$out = Join-Path $dir "signed"
$null = New-Item -ItemType Directory -Force -Path $out
$apk = Join-Path $out "CatLifeTown-$Tag-Android.apk"
if (Test-Path -LiteralPath $apk) { throw "Signed APK already exists" }
$secret = Get-Content -LiteralPath "$KeyDir\release.dpapi" | ConvertTo-SecureString
try {
    $env:CATLIFE_SIGNING_PASS = [System.Net.NetworkCredential]::new('', $secret).Password
    & "$env:JAVA_HOME\bin\java.exe" -jar "$env:ANDROID_HOME\build-tools\36.1.0\lib\apksigner.jar" sign --ks "$KeyDir\android-release.p12" --ks-key-alias catlifetown --ks-pass env:CATLIFE_SIGNING_PASS --v4-signing-enabled false --out $apk $unsigned
    if ($LASTEXITCODE) { throw "Release signing failed" }
} finally {
    Remove-Item Env:CATLIFE_SIGNING_PASS -ErrorAction SilentlyContinue
    $secret.Dispose()
}
Push-Location -LiteralPath $PSScriptRoot
try {
    py -3 -B -c "import sys,release; from pathlib import Path; p=Path(sys.argv[1]); m=dict(tag=sys.argv[2],version=sys.argv[2][1:],code=int(sys.argv[3])); a=release.inspect_apk(p,sys.argv[4],m); release.manifest(p.parent,m,sys.argv[5],a); print(a['sha256'])" $apk $Tag $meta.code $cert $commit
    if ($LASTEXITCODE) { throw "Release verification failed. Do not publish." }
} finally {
    Pop-Location
}
