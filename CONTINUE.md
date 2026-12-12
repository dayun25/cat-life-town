# 猫咪生活小镇 Android 开发断点

**2026-12-12，Codex 整理。当前只做 Android 竖屏手机。** 用户要求先收尾并推送，允许测试未完成。此处是开发快照，不是上线批准。接手时以本页为入口，接着读 [49 项整改与验收清单](docs/launch-readiness-master-checklist.md)。清单中的复现数据来自整改前的 `e107e1b`。保留原编号和验收条件，未勾选不等于尚未写代码。

## 在另一台电脑继续

```sh
git clone -b checkpoint/android-20261212 https://github.com/dayun25/cat-life-town.git
cd cat-life-town
git log -1 --oneline
git status --short
godot --version
godot --headless --import
python tests/run_ci_release.py
python tests/run_ci.py --godot godot
```

已有仓库时先保留本地改动，再执行 `git fetch origin` 和 `git switch --track origin/checkpoint/android-20261212`。若已有同名本地分支，用 `git switch checkpoint/android-20261212` 和 `git pull --ff-only`。使用 Godot 4.8 stable、Python 3.12。若 Godot 不在 PATH，传完整可执行文件路径。Windows 建议用带 console 的 Godot 和 `py -3`。在引擎导入根目录的 `project.godot`，按 F5 从标题页进入。直接运行主城场景会跳过启动、选档和状态重置。

自动测试使用隔离副本；普通运行会写本机玩家存档。三个进度栏按设备保存在 `user://`，第一栏兼容旧 `save_v1.json`，快照格式已到 v3。Git 只同步开发进度，不含个人存档、本地签名、模拟器、导出模板或安装包。新机器无需恢复 Orca 会话。

## 第一轮请从这里继续

1. **先跑上述两条测试命令**。查看 GitHub Actions 的 Isolated Godot regression。当前仓库有 `tests/save_regression.tscn` 和 `tests/map_regression.tscn`。可用 `python tests/run_ci.py --scene map_regression.tscn` 单跑。新增 `tests/town_regression.tscn` 和 `tests/shops_regression.tscn`，覆盖标题进场、三档切换、六局零输入、提前返回、任务和 VIP 落盘、满仓与跨日。测试场景必须验证隔离的 `CatLifeSaveTest_` 项目名后再写盘。
2. **复测最新代码的手机首局**。标题 → 新档 → 喷泉救助 → 洗护选配饰 → 命名 → 猫饭 → 领奖 → 派驻 → 建造或升级 → 相册 → 强退重启。再试跳过引导、切后台、第二个新档和旧档回读。重点排查 `ui/harbor_title.gd` 的场景切换、`world/town_journey.gd` 的引导/结算与跨日弹窗互斥、触控回退、键盘遮挡。此前版本标题切场景后仍暂停已修，模拟器已能进入洗护，未完整走通。关卡触摸区域与小字仍需实机调整。
3. **完成收尾时中断的两项**。环境效果在 `world/scenery_*` 与 `world/town_prop.gd`，检查水面脚本是否实际挂载、夜灯性能和资源退出。六个小游戏的第二轮触屏优化与回归脚本未交付完，检查 `Input.vibrate_handheld` 是否统一改走 `AudioManager.vibrate`，以及提示里是否仍要求按键盘。第一轮试玩曾遇到竖排任务名，修正后仍需各屏重验。
4. **核对系统规则**。重点检查分店拆除再建的身份、特殊地标自动放置、库存竞争与收益明细。离线效率改为 10%，上限 8 小时，不再以旧报告中的 576 条鱼作为当前固定预期。检查温泉主打配方价格与实际奖励、夜灯加成、照片记录与上限、真实次日回访。新配方、区域事件和体验深度仍待打磨。
5. **不要将模拟器当真机**。本地 Android 15/API 35、720×1600、x86_64、SwiftShader 上安装过较早的试玩包并覆盖更新，见到标题、离线收益、街景和洗护触摸反馈。日志有 `SceneShaderGLES3` 片元 uniform 超限，2D 仍可显示。用新构建比对 GL Compatibility 和移动渲染器，复查画面、长时间发热及帧间隔。最新地形合批、配方和环境效果未做整包复测。

## 代码分工与证据

| 范围 | 已写入项目 | 验收边界 |
| --- | --- | --- |
| P0 存档、经营、结算 | `core/save_manager.gd`、`save_schema.gd`、`game_manager.gd`、`minigame_bridge.gd`。分店用 instance_id，配方按类型，派驻和热潮按实例。 | 隔离存档回归曾过 256 项，含损坏、重试与中断模拟。真机磁盘满/断电未测。 |
| P0/P1 地图与面板 | `world/town_world.gd`、`terrain_batch.gd`、`build_preview.gd`、`ui/`。触屏选格确认、命中、寻路、弹窗和日报。 | 地图负责人报告 114 项通过，402 路格双向可达。桌面 GPU 的性能数字不能当手机数据。面板检查属过程证据。 |
| P1/P2 小游戏和居民 | `minigames/`、`packs/`、`world/agents/`、`world/town_journey.gd`。照料、物料、菜单、派驻、配饰、相册、出游。 | 六局负责人曾报 103 项通过，临时测试没有全部入库。未做整版留存或真人试玩。 |
| P3 视听与手机适配 | 海港标题、狗区与三种装饰的绘本图，新增两首背景音乐、四条环境音、独立音量、震动开关。字体及许可见 [OFL](assets/fonts/OFL.txt)。 | 最终快照本机 Godot 4.8 导入退出码 0。旧版有退出 Ogg 资源告警，需带渲染复测。 |
| P4 发布与验证 | `scripts/build_android_preview.ps1`、`scripts/release.py`、`tests/run_ci*.py`、`.github/workflows/`。 | Android 为唯一交付端。多系统运行器只验证代码。无正式签名、商店发布或生产版本验收。 |

## Android 试玩包

Windows 上准备 Godot 4.8 对应导出模板、JDK 21、Android SDK（platform-tools、platforms/android-36、build-tools/36.1.0、cmdline-tools/latest）。配置 Godot 编辑器导出路径和 `ANDROID_HOME`、`JAVA_HOME`。在项目根执行：

```powershell
pwsh -File scripts/build_android_preview.ps1 -Godot Godot_v4.8-stable_win64_console.exe -Code 4
py -3 scripts/release.py verify --allow-debug --apk build/android-preview/CatLifeTown-preview.apk
```

加 `-Emulator` 生成 x86_64 模拟器包。试玩包标识为 `com.catlifetown.game.preview`，与正式包分开。递增 Code，同机覆盖测试保留同一份本地测试密钥。另一台电脑重新生成的密钥不能覆盖此前安装的同包名应用，先在独立模拟器上验证。不要提交任何密钥。正式发布才配置仓库密钥与证书指纹，未经允许不要推送版本标签或发布 Release。

**外部证据单列**：Android 中低端真机、同正式签名覆盖旧版、渠道与历史素材授权凭证、8–12 人盲测及次日回访均未完成。P4-06 国际化和桌面/Web 交付当前不做。原始审查见 [Antigravity](docs/antigravity-launch-readiness-audit.md) 和 [Codex Word 报告](docs/codex-launch-readiness-audit.docx)。
