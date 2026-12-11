# 03 · Godot 4 技术架构与目录规范

## 1. 引擎与基础配置选型

- **引擎版本**：Godot 4.3+（原生支持 `TileMapLayer` 与改进后的 2D 批处理）。
- **渲染器**：**Compatibility（OpenGL ES 3 / WebGL 兼容渲染器）** —— 安卓低端机和 iOS 兼容性最好、耗电低、包体小。
- **屏幕与方向**：
  - 横屏锁定：`Landscape`（Sensor Landscape），基准设计分辨率 `1920 x 1080`（或 `1280 x 720`）；
  - Stretch Mode：`canvas_items`，Stretch Aspect：`expand`（自动适配各种安卓全面屏与 iOS 刘海屏，关键 HUD 使用 `MarginContainer` 做安全区偏移）。
- **平台路线**：先跑通 Android APK 真机导出（优先调试触控与性能），代码严格使用 Godot 跨平台 API（不写死 Android 专属路径或原生逻辑），确保后续无缝导出 iOS。

## 2. 2.5D 等距小镇的“纯 2D 节点”实现方案

为了兼顾手绘绘本美术质感与个人开发效率，采用 **纯 2D 节点实现伪 2.5D**：

1. **等距地形（`TileMapLayer`）**：
   - 设置 TileSet 的 `Tile Shape = Isometric`，`Tile Layout = Diamond Down`，典型菱形格比例 `2:1`（如 `128 x 64` 像素）。
   - 分层管理：`GroundLayer`（草地/水面）→ `RoadLayer`（石板路/码头木板）→ `YSortObjects`（建筑、装饰、猫咪）。
2. **自动前后遮挡（`Y-Sort`）**：
   - 将所有建筑、景观和小猫放进同一个开启 `y_sort_enabled = true` 的 `Node2D` 容器中，调整每个对象的 Sprite 锚点到**脚底/建筑底座中心**，引擎自动处理前后遮挡。
3. **猫咪寻路（`AStarGrid2D`）**：
   - 将可行走的石板路格子标记到 `AStarGrid2D`，小猫 Agent 只需调用 `get_id_path()` 即可沿街散步、拐弯进入对应店铺门口或前往纸箱/喷泉互动。
4. **相机触控（`Camera2D`）**：
   - 单指拖拽平移地图（带边界限制与惯性阻尼），双指捏合缩放（支持 `0.6x ~ 1.5x`），点击建筑时平滑 Tween 聚焦再切入店内玩法场景。

## 3. 工程目录结构（为“多店铺 + 未来动物包”预留解耦）

```text
res://
├── project.godot
├── core/                           # Autoload 全局单例
│   ├── game_manager.gd             # 游戏状态、小镇繁荣度、解锁进度、时间系统
│   ├── economy_manager.gd          # 小鱼干、食材仓库、离线/挂机收益结算
│   ├── resident_manager.gd         # 已收编动物列表、排班与天赋加成
│   ├── save_manager.gd             # 本地存档（JSON / ResourceSaver + 版本迁移字段）
│   └── minigame_bridge.gd          # 主城 ↔ 店铺小游戏统一通信桥接
├── data/                           # 自定义 Resource 数据类与 .tres 资产
│   ├── scripts/
│   │   ├── species_data.gd         # 物种配置类（外貌、偏好、叫声、反应动作）
│   │   ├── building_data.gd        # 建筑配置类（占地格数、造价、产出、小游戏场景路径）
│   │   ├── recipe_data.gd          # 食谱配置类（所需食材、营养/忌口标签、售价）
│   │   └── minigame_contract.gd    # MiniGameContext / MiniGameResult 通信结构
│   ├── species/                    # cat_orange.tres, cat_ragdoll.tres ...
│   ├── buildings/                  # shop_cat_meal.tres, shop_grooming.tres ...
│   └── recipes/                    # recipe_salmon_bowl.tres ...
├── world/                          # 2.5D 小镇主城模块
│   ├── town_world.tscn             # 主城场景（TileMapLayer + YSort + Camera + HUD）
│   ├── grid_build_system.gd        # 等距网格建造/移动/占地冲突校验
│   ├── town_camera.gd              # 触控拖屏 + 双指缩放 + 聚焦过渡
│   └── agents/
│       ├── animal_agent.tscn       # 通用动物逛街 AI（读取 SpeciesData 驱动外观与行为）
│       └── animal_agent.gd
├── minigames/                      # 各店铺独立玩法（插拔式子场景，互不依赖）
│   ├── common/                     # 共享组件（倒计时条、结算弹窗、反馈气泡、音效/震动助手）
│   ├── cat_meal_shop/              # 鲜食猫饭馆
│   ├── grooming_shop/              # 蓬松洗护屋
│   └── grilled_fish_stall/         # 炙烤小鱼干摊
├── ui/                             # 主城 HUD、建造面板、居民图鉴、商店弹窗
├── assets/                         # 公共美术、字体、音频
└── packs/                          # 未来扩展包隔离目录（支持按 .pck 分包/DLC 加载）
    ├── pack_dogs/                  # 狗狗物种、汪汪区建筑与小游戏
    └── pack_capybara/              # 水豚物种、温泉区建筑与小游戏
```

## 4. 核心解耦契约：`MiniGameBridge` 与 `SpeciesData`

### 4.1 主城 ↔ 店铺小游戏统一接口
每个店铺玩法永远不直接修改主城节点，只通过标准数据对象交互：

```gdscript
# data/scripts/minigame_contract.gd
class_name MiniGameContext
extends Resource

@export var building_id: String
@export var building_level: int = 1
@export var assigned_staff: Array[Resource] = []   # 驻店动物列表
@export var available_ingredients: Dictionary = {} # { "salmon": 5, "pumpkin": 3 }
@export var trigger_reason: String = "normal"      # "normal" | "vip" | "research" | "upgrade" | "stray_rescue"

# 小游戏结束后统一返回
class_name MiniGameResult
extends Resource

@export var stars: int = 0                         # 0~3 星
@export var coins_earned: int = 0                  # 赚取的小鱼干
@export var ingredients_used: Dictionary = {}      # 实际消耗食材
@export var unlocked_recipe_id: String = ""        # 若为新品研发则填菜谱 ID
@export var rescued_species_id: String = ""        # 洗护屋收编的新动物物种 ID
@export var fever_duration_sec: float = 0.0        # 触发全店热潮 Buff 时长
```

### 4.2 物种数据化（动物扩展包不改底层代码）
```gdscript
# data/scripts/species_data.gd
class_name SpeciesData
extends Resource

@export var species_id: String                     # "cat_orange", "dog_corgi", "capybara_classic"
@export var animal_group: String = "cat"           # "cat" | "dog" | "capybara" | "hamster"
@export var display_name: String
@export var sprite_frames: SpriteFrames
@export var favorite_tags: Array[String] = []      # ["fish", "catnip"]
@export var disliked_tags: Array[String] = []      # ["carrot"]
@export var patience_multiplier: float = 1.0       # 水豚可设为 2.5，狗狗设为 0.8
@export var dislike_reaction: String = "bury_poop" # 差评演出动画标识
@export var talent_shop_id: String = ""            # 擅长工作的店铺 ID
@export var talent_bonus: float = 0.15
```

### 4.3 地图扩展接口
在初始小镇地图外圈预留 2~3 处 **“未连通地标”**（东侧断桥 → 狗狗区、北侧山道 → 水豚温泉、西侧树洞 → 仓鼠集市），状态由 `GameManager.unlocked_districts` 控制，未来接入扩展包只需注册新地皮资源并打开通行开关。
