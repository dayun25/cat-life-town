<#
.SYNOPSIS
    猫咪生活小镇（Cat Life Town）Android 竖屏 Debug APK 诊断与一键打包脚本（兼容 Windows PowerShell 5.1）。

.DESCRIPTION
    1. 检查 Godot 4.8、Godot 4.8 导出模板、JDK（JAVA_HOME / keytool / jarsigner）、Android SDK、Debug Keystore。
    2. 如本地缺少 export_presets.cfg，自动从受控模板 export_presets.template.cfg 生成（不会提交密钥）。
    3. 所有依赖就绪后调用 `godot --headless --export-debug "Android" build/cat-life-town-debug.apk` 输出 APK。
    4. 若缺少任何本地环境前置条件，输出清晰的中文安装指引并安全退出。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts/build_android_apk.ps1
    powershell -ExecutionPolicy Bypass -File scripts/build_android_apk.ps1 -CheckOnly
#>

param(
    [string]$OutputPath = "build/cat-life-town-debug.apk",
    [switch]$CheckOnly,
    [switch]$ForceRegeneratePresets
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$TemplatePath = Join-Path $ProjectRoot "export_presets.template.cfg"
$PresetPath = Join-Path $ProjectRoot "export_presets.cfg"
$EditorSettingsPath = Join-Path $env:APPDATA "Godot\editor_settings-4.8.tres"

function Read-GodotEditorSetting {
    param([string]$SettingKey)
    if (-not (Test-Path $EditorSettingsPath)) {
        return ""
    }
    $escaped = [regex]::Escape($SettingKey)
    $match = Select-String -Path $EditorSettingsPath -Pattern "^\s*$escaped\s*=\s*""([^""]*)""" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $match -and $match.Matches.Count -gt 0) {
        return $match.Matches[0].Groups[1].Value.Replace("\\", "\")
    }
    return ""
}

function Find-GodotExecutable {
    $candidates = @(
        "Godot_v4.8-stable_win64_console.exe",
        "godot",
        "godot.cmd",
        "Godot_v4.8-stable_win64.exe"
    )
    foreach ($name in $candidates) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if ($null -ne $cmd) {
            return $cmd.Source
        }
    }
    $localFallback = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Godot\Godot_v4.8-stable_win64_console.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Godot\godot.cmd"),
        (Join-Path $env:LOCALAPPDATA "Programs\Godot\Godot_v4.8-stable_win64.exe")
    )
    foreach ($p in $localFallback) {
        if (Test-Path $p) {
            return $p
        }
    }
    return ""
}

function Find-AndroidSdk {
    $candidates = @()
    if (-not [string]::IsNullOrWhiteSpace($env:ANDROID_HOME)) {
        $candidates += $env:ANDROID_HOME
    }
    if (-not [string]::IsNullOrWhiteSpace($env:ANDROID_SDK_ROOT)) {
        $candidates += $env:ANDROID_SDK_ROOT
    }
    $fromGodot = Read-GodotEditorSetting "export/android/android_sdk_path"
    if (-not [string]::IsNullOrWhiteSpace($fromGodot)) {
        $candidates += $fromGodot
    }
    $candidates += (Join-Path $env:LOCALAPPDATA "Android\Sdk")
    $candidates += (Join-Path $env:APPDATA "Godot\android-sdk")
    $candidates += "C:\Android\Sdk"

    foreach ($dir in ($candidates | Select-Object -Unique)) {
        if (-not [string]::IsNullOrWhiteSpace($dir) -and (Test-Path $dir)) {
            $hasAdb = Test-Path (Join-Path $dir "platform-tools\adb.exe")
            $hasBuildTools = Test-Path (Join-Path $dir "build-tools")
            $hasPlatforms = Test-Path (Join-Path $dir "platforms")
            if ($hasAdb -or $hasBuildTools -or $hasPlatforms) {
                return $dir
            }
        }
    }
    return ""
}

function Find-DebugKeystore {
    $candidates = @()
    $fromGodot = Read-GodotEditorSetting "export/android/debug_keystore"
    if (-not [string]::IsNullOrWhiteSpace($fromGodot)) {
        $candidates += $fromGodot
    }
    $candidates += (Join-Path $env:APPDATA "Godot\keystores\debug.keystore")
    $candidates += (Join-Path $env:USERPROFILE ".android\debug.keystore")

    foreach ($ks in ($candidates | Select-Object -Unique)) {
        if (-not [string]::IsNullOrWhiteSpace($ks) -and (Test-Path $ks)) {
            return $ks
        }
    }
    return ""
}

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  猫咪生活小镇 (Cat Life Town) - Android APK 诊断与打包工具" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "项目根目录: $ProjectRoot"
Write-Host ""

$missingItems = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]

# 1. 检查 Godot 4.8
$godotExe = Find-GodotExecutable
$godotVersion = ""
if ([string]::IsNullOrWhiteSpace($godotExe)) {
    Write-Host "[缺失] 1. Godot 4.8：未在 PATH 或默认目录找到可执行文件" -ForegroundColor Red
    $missingItems.Add("godot")
} else {
    $godotVersion = (& $godotExe --version 2>$null | Select-Object -First 1)
    if ($null -eq $godotVersion) {
        $godotVersion = ""
    }
    $godotVersion = $godotVersion.Trim()
    if ($godotVersion.StartsWith("4.8")) {
        Write-Host "[就绪] 1. Godot 4.8：$godotVersion ($godotExe)" -ForegroundColor Green
    } else {
        Write-Host "[缺失] 1. Godot 4.8：检测到版本 '$godotVersion'，需要 4.8.x ($godotExe)" -ForegroundColor Red
        $missingItems.Add("godot")
    }
}

# 2. 检查 Godot 4.8 导出模板
$templateDir = Join-Path $env:APPDATA "Godot\export_templates\4.8.stable"
$androidDebugTpl = Join-Path $templateDir "android_debug.apk"
$androidReleaseTpl = Join-Path $templateDir "android_release.apk"
if ((Test-Path $templateDir) -and ((Test-Path $androidDebugTpl) -or (Test-Path $androidReleaseTpl))) {
    Write-Host "[就绪] 2. Godot 4.8 导出模板：$templateDir" -ForegroundColor Green
} else {
    Write-Host "[缺失] 2. Godot 4.8 导出模板：未找到 $androidDebugTpl" -ForegroundColor Red
    $missingItems.Add("export_templates")
}

# 3. 检查 JDK (JAVA_HOME / keytool / jarsigner)
$javaHome = $env:JAVA_HOME
if ([string]::IsNullOrWhiteSpace($javaHome)) {
    $javaHome = Read-GodotEditorSetting "export/android/java_sdk_path"
}
$keytoolCmd = Get-Command keytool -ErrorAction SilentlyContinue
$jarsignerCmd = Get-Command jarsigner -ErrorAction SilentlyContinue
if (($null -eq $keytoolCmd) -and (-not [string]::IsNullOrWhiteSpace($javaHome))) {
    $ktPath = Join-Path $javaHome "bin\keytool.exe"
    if (Test-Path $ktPath) {
        $keytoolCmd = Get-Item $ktPath
    }
}
if (($null -eq $jarsignerCmd) -and (-not [string]::IsNullOrWhiteSpace($javaHome))) {
    $jsPath = Join-Path $javaHome "bin\jarsigner.exe"
    if (Test-Path $jsPath) {
        $jarsignerCmd = Get-Item $jsPath
    }
}

if (($null -ne $keytoolCmd) -and ($null -ne $jarsignerCmd)) {
    $javaLabel = if (-not [string]::IsNullOrWhiteSpace($javaHome)) { $javaHome } else { "PATH" }
    Write-Host "[就绪] 3. JDK 工具链：$javaLabel (keytool + jarsigner 可用)" -ForegroundColor Green
    if ($javaLabel -match "25") {
        $warnings.Add("检测到当前 JAVA_HOME 为 JDK 25；若后续开启 Gradle 构建遇到兼容性报错，建议在 Godot 编辑器设置中将 Java SDK 路径切换为 JDK 17 或 JDK 21（如 $env:USERPROFILE\.jdks\corretto-21.0.8）。")
    }
} else {
    Write-Host "[缺失] 3. JDK 工具链：未检测到完整的 keytool / jarsigner（JAVA_HOME='$javaHome'）" -ForegroundColor Red
    $missingItems.Add("jdk")
}

# 4. 检查 Android SDK
$androidSdk = Find-AndroidSdk
if (-not [string]::IsNullOrWhiteSpace($androidSdk)) {
    Write-Host "[就绪] 4. Android SDK：$androidSdk" -ForegroundColor Green
} else {
    $configuredSdk = Read-GodotEditorSetting "export/android/android_sdk_path"
    $detail = if (-not [string]::IsNullOrWhiteSpace($configuredSdk)) { "（Godot 编辑器指向 $configuredSdk，但目录不存在或缺少 platform-tools/build-tools）" } else { "（ANDROID_HOME / ANDROID_SDK_ROOT 均未设置且默认目录不存在）" }
    Write-Host "[缺失] 4. Android SDK：未找到有效的 Android SDK$detail" -ForegroundColor Red
    $missingItems.Add("android_sdk")
}

# 5. 检查 Debug Keystore
$debugKeystore = Find-DebugKeystore
if (-not [string]::IsNullOrWhiteSpace($debugKeystore)) {
    Write-Host "[就绪] 5. Debug Keystore：$debugKeystore" -ForegroundColor Green
} else {
    Write-Host "[缺失] 5. Debug Keystore：未找到 debug.keystore" -ForegroundColor Red
    $missingItems.Add("keystore")
}

# 6. 生成或校验本地 export_presets.cfg（已在 .gitignore 中忽略）
if (-not (Test-Path $TemplatePath)) {
    Write-Host "[缺失] 6. 导出模板配置：缺少 $TemplatePath" -ForegroundColor Red
    $missingItems.Add("preset_template")
} else {
    if ($ForceRegeneratePresets -or (-not (Test-Path $PresetPath))) {
        Copy-Item -Path $TemplatePath -Destination $PresetPath -Force
        Write-Host "[已生成] 6. 本地导出配置：已从 export_presets.template.cfg 生成 export_presets.cfg（已被 .gitignore 忽略）" -ForegroundColor Yellow
    } else {
        Write-Host "[就绪] 6. 本地导出配置：$PresetPath 已存在" -ForegroundColor Green
    }
}

Write-Host ""
if ($warnings.Count -gt 0) {
    Write-Host "--- 环境提示 ---" -ForegroundColor Yellow
    foreach ($w in $warnings) {
        Write-Host "  * $w" -ForegroundColor Yellow
    }
    Write-Host ""
}

# 若存在缺失项，打印清晰的中文安装与修复指引
if ($missingItems.Count -gt 0) {
    Write-Host "============================================================" -ForegroundColor Yellow
    Write-Host "  当前缺少 $($missingItems.Count) 项 Android 打包前置条件，请按以下步骤补齐：" -ForegroundColor Yellow
    Write-Host "============================================================" -ForegroundColor Yellow

    if ($missingItems.Contains("godot")) {
        Write-Host ""
        Write-Host "[修复 Godot 4.8]" -ForegroundColor Cyan
        Write-Host "  1. 安装 Godot 4.8 Standard (Windows 64-bit) 并将其目录加入系统 PATH。"
    }

    if ($missingItems.Contains("export_templates")) {
        Write-Host ""
        Write-Host "[修复 Godot 4.8 导出模板]" -ForegroundColor Cyan
        Write-Host "  方式 A（推荐）：打开 Godot 4.8 编辑器 -> 顶部菜单「编辑器 -> 管理导出模板 -> 下载并安装」（约 1.35 GB）。"
        Write-Host "  方式 B（离线）：下载 Godot_v4.8-stable_export_templates.tpz，解压至："
        Write-Host "                  $templateDir"
        Write-Host "                  确保目录内包含 android_debug.apk 与 android_release.apk。"
    }

    if ($missingItems.Contains("jdk")) {
        Write-Host ""
        Write-Host "[修复 JDK]" -ForegroundColor Cyan
        Write-Host "  1. 安装 OpenJDK 17 或 21（如 Eclipse Temurin / Amazon Corretto 21）。"
        Write-Host "  2. 设置环境变量 JAVA_HOME，并将 %JAVA_HOME%\bin 加入 PATH。"
    }

    if ($missingItems.Contains("android_sdk")) {
        Write-Host ""
        Write-Host "[修复 Android SDK]" -ForegroundColor Cyan
        Write-Host "  方式 A（Android Studio）：安装 Android Studio，在 SDK Manager 中勾选："
        Write-Host "    - Android SDK Platform-Tools (含 adb)"
        Write-Host "    - Android SDK Build-Tools (推荐 34.x / 35.x)"
        Write-Host "    - Android SDK Platform (推荐 API 34 / 35)"
        Write-Host "    然后设置环境变量 ANDROID_HOME = $env:LOCALAPPDATA\Android\Sdk"
        Write-Host "  方式 B（Godot 内置路径）：将 Android SDK 安装至 $env:APPDATA\Godot\android-sdk"
        Write-Host "    并在 Godot 编辑器「编辑器设置 -> 导出 -> Android -> Android SDK Path」中确认路径一致。"
    }

    if ($missingItems.Contains("keystore")) {
        Write-Host ""
        Write-Host "[修复 Debug Keystore]" -ForegroundColor Cyan
        Write-Host "  运行以下命令生成标准调试签名密钥（默认密码 android）："
        Write-Host "    New-Item -ItemType Directory -Force -Path `"$env:APPDATA\Godot\keystores`""
        Write-Host "    keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android -keystore `"$env:APPDATA\Godot\keystores\debug.keystore`" -storepass android -dname `"CN=Android Debug,O=Android,C=US`" -validity 9999 -deststoretype pkcs12"
    }

    Write-Host ""
    Write-Host "补齐以上依赖后，重新运行本脚本即可一键导出 APK：" -ForegroundColor White
    Write-Host "  powershell -ExecutionPolicy Bypass -File scripts/build_android_apk.ps1" -ForegroundColor White
    exit 1
}

if ($CheckOnly) {
    Write-Host "所有 Android 打包前置条件均已就绪（-CheckOnly 模式，跳过导出）。" -ForegroundColor Green
    exit 0
}

# 7. 执行无头导出 Debug APK
$fullOutputPath = if ([System.IO.Path]::IsPathRooted($OutputPath)) { $OutputPath } else { Join-Path $ProjectRoot $OutputPath }
$outputDir = Split-Path -Parent $fullOutputPath
if (-not (Test-Path $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

Write-Host "正在调用 Godot 4.8 无头导出 Android Debug APK..." -ForegroundColor Cyan
Write-Host "命令: `"$godotExe`" --headless --path `"$ProjectRoot`" --export-debug `"Android`" `"$fullOutputPath`""
Write-Host ""

& $godotExe --headless --path $ProjectRoot --export-debug "Android" $fullOutputPath
$exitCode = $LASTEXITCODE

if ($exitCode -ne 0 -or (-not (Test-Path $fullOutputPath))) {
    Write-Host ""
    Write-Host "[失败] APK 导出未成功（退出码: $exitCode）。请检查上方 Godot 输出日志或参阅 docs/android-export-guide.md。" -ForegroundColor Red
    exit 1
}

$apkInfo = Get-Item $fullOutputPath
$sizeMb = [Math]::Round($apkInfo.Length / 1MB, 2)
Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "  APK 打包成功！" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host "输出文件: $($apkInfo.FullName) ($sizeMb MB)"
Write-Host ""
Write-Host "真机安装命令（需开启 USB 调试并连接手机）：" -ForegroundColor Cyan
Write-Host "  adb install -r `"$($apkInfo.FullName)`""
Write-Host "实时日志查看：" -ForegroundColor Cyan
Write-Host "  adb logcat -s godot"
exit 0
