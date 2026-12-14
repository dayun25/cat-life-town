# 猫咪生活小镇 Android 开发断点

接续开发请先读 [项目协作提示词](AGENTS.md)。Orca 默认分工、主控验收方式和[两轮同题实测记录](docs/orca-evaluation.md)已随项目保存。

**2026-12-15**　Android 统一按正式版本号发布。v1.0.6 新增「小镇新鲜事」，包括漂流木箱、居民生日和远方来信。15 个隔离场景共 4122 项检查（含独立重启），另有 4 项发布脚本检查。详见[验收清单](docs/launch-readiness-master-checklist.md)。后台测试只用无窗口模式，勿打断用户操作。

## v1.0.6 小镇新鲜事

从主城「菜单 → 小镇新鲜事」查看，每个游戏日可选一次。先预览再确认，当天可以回看，错过不补发。前三天依次为漂流木箱、居民生日、远方来信。第 2、6、10… 天轮流庆生，其余日期按槽号和游戏日稳定抽取木箱或来信。已有存档按当前游戏日进入，不重置日期。

- 木箱可取出 2 条鲜鱼和 1 个南瓜，或修踏板换 18 小鱼干。仓库需要同时容纳两种物资。生日可送 1 条鲜鱼获得 4 繁荣度，或免费祝福获得 1 繁荣度。来信可回明信片获得 15 小鱼干，或挂祝福签获得 2 繁荣度。
- `core/town_happenings.gd` 负责安排、报价与结算。按存档栏记录当天选择，生日首次查看时锁定居民 UID。该功能与海鲜节、VIP 和雨天救助共存。居民数量变化会影响以后生日的轮值顺序。
- `world/town_journey.gd` 接入菜单，`ui/town_happenings_panel.gd` 和 `ui/town_happenings_stage.gd` 负责选择、确认和场景反馈。新增 `town_happenings_regression.tscn` 与 `town_happenings_ui_regression.tscn`。真机待核对窄屏滚动和点击、系统返回、后台补货、声音和触感。

## v1.0.5 小镇生活与成长

### 建筑升级和居民故事

- 7 种店铺与 3 种生产建筑有 4 档外观。Lv.1 保留原画，升级逐步增加陈列、遮棚、灯饰和专属标识。效果由 `world/building_upgrade_art.gd` 绘制，跟随建筑实例的已有等级，读档、搬迁和重新挂载不重播庆祝。
- 点街上的居民，选择「听故事」。五种性格各有一条三章故事，好感 Lv.1、3、5 依次开放。第一章的两种回应会改变后文和纪念卡。已听内容可重读，不能改写选择。记录按存档栏和居民 UID 区分，不改变库存和货币。
- 文案见 `data/resident_stories.gd`，进度校验与保存见 `core/resident_stories.gd`。旧档缺失性格时优先沿用已选故事，再按 UID 兜底。新收养仍随机。切档和重新加载居民时先关闭故事再关闭详情。
- 新增 `building_upgrade_regression.tscn` 和 `resident_stories_regression.tscn`。真机重点复核夜景下的店名和升级装饰、窄屏长对白、系统返回键与重新进镇后的纪念卡。
- 新橘猫船长图标的原画和导出方式见 [图标说明](docs/branding/README.md)。发布前核对 Android 启动器的实际裁切效果。

### 居民的一天

居民会根据性格、派驻、体力、时段与天气选择去处。空闲居民相遇会停步、转向并轮流交谈，点开居民可查看活动。营业反馈在到店后触发。摸头和喂食继续按原规则结算，系统重新加载居民后，旧面板不能再操作同编号的新实例。

- 日程和相遇见 `world/agents/animal_agent.gd` 与 `world/town_world.gd`。表现层通过 `life_snapshot()` 读取活动。店铺先查预约，再核对居民是否实际抵达。
- 本机 Godot 4.8 无窗口回归 11 组通过，共 1584 项（含独立重启 84 项）。新增场景为 `resident_life_regression.tscn` 和 `resident_life_fx_regression.tscn`。真机仍需检查密集街区与夜间帧率、气泡遮挡、暂停后触控和音频。

## v1.0.4 港湾餐车

从主城右上角「菜单」进入「港湾餐车」。每天最多交两单，每种餐限一次。交餐消耗真实库存，每单盖一枚章，集满六枚时额外获得 100 小鱼干和 6 繁荣度，随后从零开始。缺席保留印章。餐车与灯塔夜市任务分别结算。

- `core/harbor_cart.gd` 负责预览、交付和集章，三个存档栏分别使用 `story.harbor_cart`。交付成功落盘后才扣除内存库存并通知界面。未提交的 `.tmp.pending` 不参加读档恢复。
- `ui/harbor_cart_panel.gd` 与 `world/town_journey.gd` 提供点单入口和交互。`world/town_overlays.gd` 只解绑弹窗层自身登记的初始化回调。
- 新增 `tests/harbor_cart_regression.tscn` 和 `tests/harbor_cart_ui_regression.tscn`，由 `tests/run_ci.py` 自动发现。真机复核时重点看第六单奖励、切后台补鱼后重新选单、系统返回和窄屏滚动。

## 在另一台电脑继续

```sh
git clone -b main https://github.com/dayun25/cat-life-town.git
cd cat-life-town
git log -1 --oneline
git status --short
godot --version
godot --headless --import
python tests/run_ci_release.py
python tests/run_ci.py --godot godot
```

已有仓库时先保留本地改动，再执行 `git fetch origin` 和 `git switch main`。若已有同名本地分支，用 `git switch main` 和 `git pull --ff-only`。使用 Godot 4.8 stable、Python 3.12。若 Godot 不在 PATH，传完整可执行文件路径。Windows 建议用带 console 的 Godot 和 `py -3`。在引擎导入根目录的 `project.godot`，按 F5 从标题页进入。直接运行主城场景会跳过启动、选档和状态重置。

自动测试使用隔离副本；普通运行会写本机玩家存档。三个进度栏按设备保存在 `user://`，第一栏兼容旧 `save_v1.json`，快照格式已到 v3。Git 只同步开发进度，不含个人存档、本地签名、模拟器、导出模板或安装包。新机器无需恢复 Orca 会话。

## 下轮验收

1. 在 Android 手机上完成救助、命名、猫饭、领奖、派驻与升级，切后台、强退再查三档和相册。旧 v1.0.0 使用临时签名，不能覆盖安装。历史试玩版存档与正式版独立，勿卸载有存档的应用。
2. 用低端机和普通机各测一次雨夜密集街区，连续平移缩放，进出六店，检查热量、耗电、声音和触摸响应。桌面渲染数据不能代替真机结论。
3. 让 8–12 人不看提示独立玩第一局，记录卡点与次日回访，按实际结果调整。

## 代码分工与证据

| 范围 | 已写入项目 | 验收边界 |
| --- | --- | --- |
| P0 存档、经营、结算 | `core/save_manager.gd`、`save_schema.gd`、`game_manager.gd`、`minigame_bridge.gd`。分店用 instance_id，配方按类型，派驻和热潮按实例。 | 隔离存档回归曾过 256 项，含损坏、重试与中断模拟。真机磁盘满/断电未测。 |
| P0/P1 地图与面板 | `world/town_world.gd`、`terrain_batch.gd`、`build_preview.gd`、`ui/`。触屏选格确认、命中、寻路、弹窗和日报。 | 地图负责人报告 114 项通过，402 路格双向可达。桌面 GPU 的性能数字不能当手机数据。面板检查属过程证据。 |
| P1/P2 小游戏和居民 | `minigames/`、`packs/`、`world/agents/`、`world/town_journey.gd`。照料、物料、菜单、派驻、配饰、相册、出游。 | 六局负责人曾报 103 项通过，临时测试没有全部入库。未做整版留存或真人试玩。 |
| P3 视听与手机适配 | 海港标题、狗区与三种装饰的绘本图，新增两首背景音乐、四条环境音、独立音量、震动开关。字体及许可见 [OFL](assets/fonts/OFL.txt)。 | 最终快照本机 Godot 4.8 导入退出码 0。旧版有退出 Ogg 资源告警，需带渲染复测。 |
| P4 发布与验证 | `scripts/build_android_preview.ps1`、`scripts/release.py`、`tests/run_ci*.py`、`.github/workflows/`。 | Android 为唯一交付端。多系统运行器只验证代码。商店发布、真机性能和覆盖升级仍待验收。 |

## Android 正式发行

版本使用 `v主.次.修订` 标签。主分支为 `main`。仅经用户授权发布。仓库变量 `ANDROID_SIGNING_MODE=local` 时，标签工作流在回归通过后只输出待签名 APK。工作流产物不能直接分发。

1. 在 GitHub Actions 核对标签提交和产物 SHA-256，下载并解压对应的 `unsigned-cat-life-town-*` 到独立目录。签名机配置 JDK 21、Android Build Tools 36.1.0、Python 3.12+ 和 Git。
2. 使用签名机原 Windows 账户执行 `pwsh -File scripts/sign_android_release.ps1 -Tag v1.0.6 -ArtifactDir <目录>`，按本次发布替换版本。脚本核对提交、包名、版本、签名和对齐后生成 signed 目录。密钥在本地用户目录，口令由 Windows DPAPI 保护。迁移电脑前需单独安全备份密钥和可恢复的口令，仓库不能恢复密钥。
3. 核对 versionCode 高于历史版本。只上传 signed 目录中的 APK、SHA256SUMS.txt 和 release-manifest.json 到同名正式 Release。发布后在 main 运行 deploy-pages.yml，再从 Pages 回下载核对 SHA-256。不要上传私钥、口令或未签名产物。
