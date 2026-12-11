# 猫咪生活小镇（Cat Life Town）

> 一款竖屏 2.5D 等距视角的猫咪综合生活小镇经营手游：48×48 六阶渐进海滨大世界自由建城养猫，微观进店亲手体验 6 种差异化玩法（“治愈店 + 快节奏店”混搭），并内置狗狗公园与卡皮巴拉温泉谷扩展包。

## 下载安装包（三端离线独立版 + 国内加速）

👉 **[发布页（支持同源直链 + 国内多源自动测速优选）](https://dayun25.github.io/cat-life-town/)** · **[GitHub Releases 全部版本](https://github.com/dayun25/cat-life-town/releases)** · **[最新版直达（Latest）](https://github.com/dayun25/cat-life-town/releases/latest)**

| 适用设备 | 最新版直链（`v1.0.0`） | 首次启动方式 |
| :--- | :--- | :--- |
| **Android 手机** | [CatLifeTown-v1.0.0-Android.apk](https://github.com/dayun25/cat-life-town/releases/download/v1.0.0/CatLifeTown-v1.0.0-Android.apk) | 下载安装 APK（纯本地离线，自动存档，竖屏 9:16 原生触控） |
| **Windows 电脑** | [CatLifeTown-v1.0.0-Windows-x64.zip](https://github.com/dayun25/cat-life-town/releases/download/v1.0.0/CatLifeTown-v1.0.0-Windows-x64.zip) | 全部解压缩 → 双击 `CatLifeTown.exe` 即可游玩 |
| **macOS 电脑（M 系列 / Intel 通用）** | [CatLifeTown-v1.0.0-macOS-Universal.zip](https://github.com/dayun25/cat-life-town/releases/download/v1.0.0/CatLifeTown-v1.0.0-macOS-Universal.zip) | 解压后右键 `首次点我启动猫咪生活小镇.command` 点「打开」，之后拖入应用程序随时秒开 |

> 💡 **国内下载加速提示**：无法直连 GitHub 或下载偏慢时，直接打开 **[GitHub Pages 发布页](https://dayun25.github.io/cat-life-town/)**，页面会自动对「本站同源直链」「国内加速 1 (`ghfast.top`)」「国内加速 2 (`gh-proxy.com`)」并行测速并自动优选最快线路，也支持一键手动切换。如需接入自定义 OSS/CDN 加速源，可在仓库 `Settings → Secrets and variables → Actions → Variables` 中配置 `DOWNLOAD_MIRROR_BASE_URL` 或 `DOWNLOAD_MIRROR_PREFIXES`。

## 当前已确认的核心决策

| 维度 | 决策 |
| :--- | :--- |
| **定位** | 综合生活小镇经营 + 一店一玩法（非纯挂机，也非单纯做菜） |
| **画面与视角** | 竖屏（9:16），**2.5D 等距斜视角（Isometric）**，温暖手绘绘本风 |
| **玩法节奏** | **“治愈店 + 1 家快节奏店”混搭**（MVP：鲜食猫饭馆 + 蓬松洗护屋 + 炙烤小鱼干摊） |
| **目标平台** | 手机 App（优先支持 Android，架构与适配兼容 iOS） |
| **游戏引擎** | **Godot 4**（2D 节点伪 2.5D：`TileMapLayer` 等距 + `Y-Sort` + `AStarGrid2D`） |
| **团队规模** | 当前 1 人独立开发，后续预计扩至数人小团队 |
| **美术生产流** | AI 出图 + 轻度抠图调色 + Godot 部件拼装补间动画（后期可同名覆盖升级画师精绘） |
| **扩展规划** | 后续按动物扩展包（狗狗公园区、卡皮巴拉温泉街、仓鼠地下集市）模块化扩建 |

## 概念预览图

### 选定方向：2.5D 等距斜视角小镇
![2.5D 猫咪生活小镇概念预览](docs/assets/concept-2.5d-isometric.jpg)

> 备选参考（已对比淘汰，留作画风与进店画面参考）：[2D 横版分层街景预览](docs/assets/concept-2d-sideview.jpg)

## 文档导航

- [01-游戏总览与核心循环（GDD v0.1）](docs/01-game-design-overview.md) — 市场背景、核心闭环、城市与店铺联动、动物扩展包设计
- [02-MVP 店铺玩法与触控手感设计](docs/02-mvp-shops-and-feel.md) — 3 家核心店详细流程、猫咪情绪反馈、自动营业与手操契机
- [03-Godot 4 技术架构与目录规范](docs/03-godot4-architecture.md) — 伪 2.5D 实现方案、模块化目录、Resource 数据表与小游戏桥接接口
- [04-开发路线图与待讨论清单](docs/04-roadmap-and-open-decisions.md) — 4 周可玩 Demo 排期与换电脑后可直接继续推进的问题清单
- [05-MVP 详细玩法策划案](docs/05-mvp-detailed-spec.md) — 新手前 10 分钟体验流、3 家核心店横屏 UI 布局、精确判定规则与基础经济数值
- [06-AI 辅助美术与素材生产规范](docs/06-art-and-asset-pipeline.md) — 画风统一宪法、可直接复用的 Prompt 模板、5 分钟修图 SOP、小猫部件拼装动画与 MVP 最小资产清单
- [07-深度经营系统详细设计方案（v2.0）](docs/07-management-system-v2-spec.md) — 多线原料供应链、昼夜光影与天气日报、猫咪个体养成与体力轮班、菜谱研发树、邻接商圈加成、委托板/镇长等级与 3 期实施拆解

## 快速运行（Godot 4）

1. 使用 **Godot 4.8+（Standard 版）** 导入本仓库根目录的 `project.godot`。
2. 按 `F5` 运行主场景 `res://world/town_world.tscn`：
   - **左键拖拽 / 单指拖屏**：平移 2.5D 小镇；**滚轮 / 双指捏合**：缩放视角；
   - **点底部建造按钮 → 点草地空位**：放置「鲜食猫饭馆」「蓬松洗护屋」「炙烤小鱼干摊」「猫爬架广场」；
   - **点「鲜食猫饭馆」**：完整治愈手作玩法（滑动切肉、拼配猫碗、长按挤猫条、摇铃看小猫呼噜炫饭/埋屎/猫薄荷翻肚皮）；
   - **点「炙烤小鱼干摊」**：完整 45 秒快节奏玩法（烤架熟度翻面、撒海苔出餐、拦截奶牛猫推盘子/大橘偷吃、店内升级 4 格烤架与自动翻鱼/自动出餐猫）；
   - **点「蓬松洗护屋」**：完整 ASMR 救助洗护玩法（打湿 → 揉搓满屏白泡泡 → 冲净泥点 → 吹成圆滚滚蓬松毛球抖毛 → 选免费领结/铃铛/小花瓣收编新猫上街散步！）；
   - **自动存档**：建筑布局、小鱼干、鲜鱼、店铺等级与已收编猫咪自动保存在 `user://save_v1.json`。

### Android 真机打包（APK）
1. 在 Godot 顶部菜单点 **`编辑器 → 管理导出模板 → 下载并安装`**（首次下载约 1.35 GB）。
2. 在 **`项目 → 导出`** 中选择 `Android` 预设，点击 **`导出项目`** 即可输出 `build/cat-life-town-debug.apk` 安装到安卓手机。

## 换电脑继续讨论 / 开发指南

在另一台电脑拉取本仓库后，直接让 AI 或团队成员先阅读 `README.md` 与 `docs/` 下全部文档，即可无缝衔接当前上下文，建议从 [04-开发路线图与待讨论清单](docs/04-roadmap-and-open-decisions.md) 的待确认项继续推进。
