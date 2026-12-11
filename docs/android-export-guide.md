# Android 竖屏真机打包与调试指南（Godot 4.8）

本指南面向 **猫咪生活小镇（Cat Life Town）** 的 Android 竖屏（9:16，`1080×1920`）真机适配、安全区/触控特性说明与一键 APK 打包流程。

---

## 1. 移动端竖屏适配特性一览

1. **安全区与异形屏适配（`ui/safe_area_helper.gd`）**
   - `SafeAreaHelper.get_viewport_insets(viewport)` 通过 `DisplayServer.get_display_safe_area()` 与 `DisplayServer.screen_get_size()` 自动计算顶部刘海/挖孔、底部手势条与左右圆角在当前视口坐标系中的安全边距。
   - 桌面窗口模式下自动返回 `0` 偏移，不影响电脑端开发调试；在手机折叠屏/分辨率变化时通过 `viewport.size_changed` 自动重算。
   - 已接入主场景 HUD（`world/town_world.gd` 的 `TopBar`、`ToastLabel`、`BottomBar`）以及三家核心店铺（`cat_meal_shop.gd`、`grooming_shop.gd`、`grilled_fish_stall.gd` 的 `$RootVBox`）。

2. **移动端触控手感调优（`world/town_camera.gd`）**
   - **单指拖屏惯性与阻尼**：松手后保留平滑滑行惯性，撞边自动消除对应轴向速度，停顿后再松手不会误漂移。
   - **双指捏合中点缩放与平滑插值**：缩放范围 `0.55 ~ 1.65`，捏合时保持双指中点所指世界坐标稳定，并同步支持双指平移。
   - **高 DPI 防误触与真机坐标修正**：点击/拖拽判定阈值提高至 `18 px`，并在 `InputEventScreenTouch` 上使用 `get_canvas_transform().affine_inverse() * t.position` 精准反算世界坐标，避免多点触控下 `get_global_mouse_position()` 偏移。

---

## 2. 环境前置要求（Windows）

| 依赖项 | 要求 | 默认检查路径 / 环境变量 |
| :--- | :--- | :--- |
| **Godot 引擎** | **Godot 4.8 Standard**（Windows 64-bit） | `PATH` 中的 `godot` / `Godot_v4.8-stable_win64_console.exe` |
| **导出模板** | `4.8.stable`（含 `android_debug.apk`） | `%APPDATA%\Godot\export_templates\4.8.stable\` |
| **JDK** | 推荐 OpenJDK **17** 或 **21**（需含 `keytool`、`jarsigner`） | `JAVA_HOME` 或 Godot 编辑器设置 `export/android/java_sdk_path` |
| **Android SDK** | 需含 `platform-tools`（`adb`）、`build-tools`、`platforms` | `ANDROID_HOME` / `%LOCALAPPDATA%\Android\Sdk` / `%APPDATA%\Godot\android-sdk` |
| **调试签名密钥** | `debug.keystore`（默认别名 `androiddebugkey`，密码 `android`） | `%APPDATA%\Godot\keystores\debug.keystore` 或 `%USERPROFILE%\.android\debug.keystore` |

### 安装缺省依赖速查

1. **安装 Godot 4.8 导出模板**
   - 打开 Godot 4.8 编辑器 → 顶部菜单 **`编辑器 → 管理导出模板 → 下载并安装`**（首次约 1.35 GB）。
   - 或手动下载 `Godot_v4.8-stable_export_templates.tpz`，在「管理导出模板」界面点击「从文件安装」，安装后确认 `%APPDATA%\Godot\export_templates\4.8.stable\android_debug.apk` 存在。

2. **安装 Android SDK**
   - **方式 A（推荐）**：安装 Android Studio，打开 `SDK Manager` 安装：
     - `Android SDK Platform-Tools`（提供 `adb`）
     - `Android SDK Build-Tools`（34.x / 35.x）
     - `Android SDK Platform`（API 34 / 35）
     - 设置系统环境变量 `ANDROID_HOME = %LOCALAPPDATA%\Android\Sdk`，并将 `%ANDROID_HOME%\platform-tools` 加入 `PATH`。
   - **方式 B（命令行 `cmdline-tools`）**：下载 Android Command-line Tools，解压到 `%APPDATA%\Godot\android-sdk\cmdline-tools\latest\`，运行：
     ```powershell
     sdkmanager --sdk_root="$env:APPDATA\Godot\android-sdk" "platform-tools" "build-tools;35.0.0" "platforms;android-35"
     ```
   - 打开 Godot 4.8 → **`编辑器 → 编辑器设置 → 导出 → Android`**，确认 `Android SDK Path`、`Java SDK Path`、`Debug Keystore` 指向有效路径。

3. **如缺少 Debug Keystore，手动生成命令**
   ```powershell
   New-Item -ItemType Directory -Force -Path "$env:APPDATA\Godot\keystores"
   keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android `
     -keystore "$env:APPDATA\Godot\keystores\debug.keystore" -storepass android `
     -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12
   ```

---

## 3. 一键诊断与打包 APK

仓库中提交了脱敏的导出配置模板 `export_presets.template.cfg`（含包名 `com.catlifetown.game`、应用名 `猫咪生活小镇`、竖屏锁定 `screen/orientation=1`、`arm64-v8a` + `armeabi-v7a` 双架构、关闭 XR `xr_features/xr_mode=0` 与震动权限）。

> **安全约定**：本地生成的 `export_presets.cfg`、`*.keystore` 与 `build/` 均已写入 `.gitignore`，**切勿将签名密钥或二进制 APK 提交到 Git 仓库**。

在项目根目录运行（兼容 Windows PowerShell 5.1）：

```powershell
# 仅诊断环境前置条件（不执行打包）
powershell -ExecutionPolicy Bypass -File scripts/build_android_apk.ps1 -CheckOnly

# 诊断 + 自动生成 export_presets.cfg + 导出 Debug APK
powershell -ExecutionPolicy Bypass -File scripts/build_android_apk.ps1
```

默认输出路径为 `build/cat-life-town-debug.apk`。如需从模板重新覆盖本地 `export_presets.cfg`，可附加 `-ForceRegeneratePresets`。

---

## 4. 真机安装与 ADB 调试

1. 在安卓手机上进入 **`设置 → 关于手机`**，连续点击「版本号」7 次开启开发者模式。
2. 进入 **`开发者选项`**，开启 **`USB 调试`**（部分机型需同时开启「USB 安装」）。
3. 使用数据线连接电脑并在手机端点击「允许 USB 调试」，在 PowerShell 中执行：

```powershell
# 1. 确认设备已连接（状态应为 device）
adb devices

# 2. 覆盖安装 Debug APK
adb install -r build/cat-life-town-debug.apk

# 3. 实时查看 Godot 运行与报错日志
adb logcat -s godot
```

### 真机验收建议清单

- **异形屏检查**：确认主城 `TopBar` 与三家小游戏顶部按钮未被摄像头挖孔遮挡，`BottomBar` 与底部手势白条保留安全间距。
- **手势与惯性**：单指快速滑动主城应有顺滑阻尼惯性；双指捏合缩放时焦点建筑稳定不跳动；短点建筑（手指微抖 `< 18px`）应精准触发交互。
- **震动反馈**：鲜食猫饭馆挤猫条、炙烤小鱼干摊翻面与捣蛋拦截应有短促触感反馈。

---

## 5. 常见问题排查

- **提示缺少 `export_templates\4.8.stable`**：请通过 Godot 4.8「编辑器 → 管理导出模板」下载对应 `4.8.stable` 模板；不同小版本模板不可混用。
- **JDK 版本兼容性问题**：若使用 JDK 25 且后续启用 Gradle 构建报错，请将 Godot 编辑器设置中的 `Java SDK Path` 切换为 JDK 17 或 JDK 21。
- **PowerShell 提示“禁止运行脚本”**：使用 `powershell -ExecutionPolicy Bypass -File scripts/build_android_apk.ps1` 即可单次绕过执行策略限制。
- **`adb install` 报签名冲突**：若手机已安装过其他签名版本，先执行 `adb uninstall com.catlifetown.game` 再重新安装。
