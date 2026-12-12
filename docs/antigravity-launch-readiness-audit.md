# 《猫咪生活小镇 Cat Life Town》上线差距全方位诊断与整改方案（Antigravity 产出）

> **产出方**：Antigravity<br>
> **审查日期**：2026-12-12<br>
> **审查范围**：全项目 GDScript 源码（`core/`、`data/`、`world/`、`ui/`、`minigames/`、`packs/`）、场景与主题资源（`.tscn` / `.tres`）、美术与音频资产（`assets/`、`packs/*/assets/`）、构建与发行配置（`project.godot`、`export_presets.template.cfg`、`.github/workflows/`、`scripts/`）及 Godot 4.8 无头启动验证。<br>
> **审查原则**：完全独立于项目既有文档，仅基于当前**真实代码与可运行资产**进行绿灯评审。

---

## 0. 总体诊断结论

| 评估维度 | 当前成熟度 | 核心短板 |
| --- | :---: | --- |
| 核心循环与系统咬合 | ★★☆☆☆ | 经营系统全是挂机乘法系数，与小游戏、养成、菜谱几乎零联动 |
| 小游戏可玩性与复玩性 | ★★☆☆☆ | 5/6 小游戏无失败风险、缺技巧上限、机制重复，2 家商铺无玩法 |
| 经济数值与防漏洞 | ★☆☆☆☆ | 无同建筑上限、中后期无消耗池，存在多个 2 分钟破关的恶性漏洞 |
| 产品外壳与 UX | ★☆☆☆☆ | 无标题页/设置/新手引导，触屏建造无预览，HUD 堆叠与弹窗冲突 |
| 美术、动效与音频 | ★★☆☆☆ | 狗狗包矢量占位图风格割裂，无中文字体，纯代码静态地板，单曲循环 |
| 工程质量与发行就绪 | ★★☆☆☆ | 每帧重绘 4,096 格性能硬伤、ETC2 缩放破图、非原子存档、零测试、Debug 签名 |

**核心定性**：当前项目处于**“功能堆砌型原型沙盒”**阶段。系统名词齐全（48×48 六阶大世界、昼夜天气、菜谱研发、商圈协同、居民体力、6 个小游戏、双扩展包），但**缺乏真正立得住的乐趣闭环与商业化产品外壳**，距离可上线（TapTap / Steam / App Store / Google Play）仍有明显差距。

---

## 1. 核心循环与系统耦合：各玩各的“乘法叠叠乐”

### 1.1 大世界经营与小游戏完全脱节
- **上下文传参成摆设**：`data/scripts/mini_game_context.gd` 传入了 `assigned_staff_ids`、`available_fish`、`trigger_reason`，`data/scripts/mini_game_result.gd:11` 定义了 `unlocked_recipe_id`，但 **6 个小游戏没有任何一个读取或使用这些字段**。
- **17 道菜谱沦为“空气数值”**：在 `data/recipe_catalog.gd` 解锁新菜谱、设置“招牌菜”，不会在小游戏里新增任何菜品、订单、客人或视觉反馈，仅给 `core/game_manager.gd:288` 的挂机收入乘一个静态系数；菜谱中的 `price` 字段未参与任何计算；`core/recipe_manager.gd:13` 的 `MAX_RECIPE_MULTIPLIER = 2.5` 数学上无法达到（单店最高 `2.14–2.22`）。
- **建筑升级与小游戏脱钩**：`fishing_pier`、`grooming_shop`、`capybara_onsen`、`dog_bbq_stall` 均未根据 `building_level` 改变玩法或产出（仅打印在标题栏）；`housing_cat_house`（猫窝民宅）花 300/800/1800 升级后**零收益**（`core/game_manager.gd:77-99, 283`）。
- **节庆与 VIP 浮于表面**：`seafood_festival`（×2.0）仅加成挂机收益、不加成小游戏；VIP 探店不进入小游戏场景、不改变订单难度，只在 `core/minigame_bridge.gd:38` 结算后追加弹窗和奖励。

### 1.2 居民养成与小镇生态大量“假字段”
- **未接通的养成属性**：
  - `bond_level`（羁绊 1–5，`data/scripts/resident_instance.gd:16-17`）：全代码无任何玩法作用。
  - `mood`（心情 0–100，`core/resident_manager.gd:631-642`）：会增减但从未被任何公式读取（导致 `trait_chill` 的“心情永不低于 70”形同虚设）。
  - `housing_capacity`（床位上限，`core/resident_manager.gd:249-258`）：仅展示文本，救助/新增居民时从不校验；且初始 `decor_cat_tree` 已让 `_has_housing_or_rest_bonus()` 恒为 `true`（`core/game_manager.gd:253-258`），猫窝民宅的“休息回体翻倍”从第 0 分钟起就冗余了。
  - `accessory_id`（洗护屋选择的蝴蝶结/铃铛/小花）：`minigames/grooming_shop/grooming_shop.gd:82-90` 选择后未写入 `MiniGameResult`，收编即丢失。
  - `favorite_tags`、`disliked_tags`、`dislike_reaction`、`patience_multiplier`、`personality`（`data/mvp_catalog.gd:6-14`）：全为死数据。
- **无生命感的居民 AI**：`world/agents/animal_agent.gd:97-165` 的全部行为就是“随机挑一个路格 → 95 px/s 匀速走到 → 停 1.2–3.2 秒 → 35% 概率冒文字泡 → 循环”。居民不会进店消费、不会坐长椅、不会泡温泉、不会躲雨、不会回窝休息（体力耗尽喊着“💤 正在小憩回体”仍在街上走动）；点击居民无任何撸猫/互动反馈；且代理仅绑定 `SpeciesData` 而非 `ResidentInstance`，不显示玩家改的昵称。

### 1.3 半成品供应链与自相矛盾的原料规则
- **一半食材无持续消耗**：8 种食材中仅 `salmon`、`fish_common`、`bone_prime`、`catnip` 有店铺持续消耗（`core/inventory_manager.gd:21-26`）；`pumpkin`、`chicken`、`duck`、`egg_yolk` 在解锁 1 次菜谱后永久卡在 `60/60` 满仓。
- **开局 4 分钟三文鱼断供死局**：`shop_cat_meal` 每分钟耗 1 条 `salmon`（开局库存仅 4），`core/inventory_manager.gd:47` 引导玩家去“钓鱼小游戏钓取”，但 `minigames/fishing_pier/fishing_pier.gd:381-386` 钓到三文鱼后只走 `EconomyManager.add_fish()` 加 `fish_common`，**永远不会产出 `salmon`**。玩家只能攒 300 金币把码头升到 Lv.2。
- **小游戏不吃仓库食材**：`cat_meal_shop` 切三文鱼/鸡胸/鸭胸、拌南瓜/蛋黄，结算只扣通用 `fish_common`；`dog_bbq_stall` 烤大骨头完全不扣 `bone_prime`。

---

## 2. 小游戏逐项深度拆解与内容覆盖

### 2.1 12 栋建筑小游戏覆盖矩阵

| 建筑 ID | 名称 | 类别 | 小游戏状态 | 核心问题 |
| --- | --- | --- | --- | --- |
| `producer_pier` | 钓鱼码头 | producer | 已实装（`fishing_pier`） | 不可能脱钩、等待无聊、钓三文鱼不入仓 `salmon` |
| `shop_cat_meal` | 鲜食猫饭馆 | shop | 已实装（`cat_meal_shop`） | 仅 5 条静态订单、提示剧透、全乱加无惩罚 |
| `shop_grooming` | 蓬松洗护屋 | shop | 已实装（`grooming_shop`） | 每次完全相同、无失败/评分差异、配饰丢失 |
| `shop_grilled_fish` | 炙烤小鱼干摊 | shop | 已实装（`grilled_fish_stall`） | 纯默认 UI 控件无舞台、Lv.3–4 自动化毁玩法、捣蛋按钮顶移网格 |
| `shop_dog_bbq` | 汪汪大骨头烧烤摊 | shop (扩展包) | 已实装（`dog_bbq_stall`） | **0 音效全静音**、挂机也能拿保底、与温泉屋机制撞车 |
| `shop_capybara_onsen` | 暖汤柚子温泉屋 | shop (扩展包) | 已实装（`capybara_onsen`） | 音效键名错误、挂机稳拿保底、1 秒退店刷奖、漏接菜谱/VIP |
| `shop_massage` | 踩奶按摩馆 | shop | **无小游戏** | 详情页错误显示装饰文案、无菜谱、无 VIP、无法派员 |
| `shop_catnip_cafe` | 猫薄荷咖啡馆 | shop | **无小游戏** | 详情页错误显示装饰文案、无菜谱、无 VIP、无法派员 |
| `producer_garden` | 暖阳小菜园 | producer | 15s 冷却一键采收 | 无法派员 |
| `producer_supply_dock` | 海港补给站 | producer | 15s 冷却一键采收 | 3 阶建筑却在 1 阶建造栏直接暴露、无法派员 |
| `decor_cat_tree` | 猫爬架广场 | decor | 被动装饰 | **全游戏唯一可建装饰物** |
| `housing_cat_house` | 猫窝民宅 | housing | 被动住宅 | 升级零收益、回体加成被初始猫爬架覆盖 |

> 注：`minigames/common/shop_stub_minigame.gd` / `.tscn` 为废弃原型死代码，未被任何建筑引用。

### 2.2 6 个小游戏的关键玩法短板与缺陷
1. **`cat_meal_shop`（鲜食猫饭馆）**
   - 仅 5 条固定订单（`cat_meal_shop.gd:5-51`），台词下方直接写死配料清单；未惩罚多余配料，形成“除胡萝卜外全加 + 猫薄荷”的无脑最优解。
   - `await` 反应期间点返回存在悬空协程风险，且提前退出保留全额金币却支付 `0` 鲜鱼（`cat_meal_shop.gd:210, 247, 269-276`）。
2. **`grooming_shop`（蓬松洗护屋）**
   - 永远是 16 个固定点 × 4 步涂抹，必得 3★ + 80 金币 + 45s 热潮；`grooming_stage.gd:386` 只从 `assets/textures/species/` 加载立绘，未查 `PackLoader`，导致狗/水豚作为流浪动物进入时退化成两个圆圈。
   - 每次游玩都无视床位上限强行收编新居民（`minigame_bridge.gd:31-34`）；开启 `emulate_touch_from_mouse=true` 后在桌面端对同一点击触发两次工具作用（`grooming_stage.gd:121-141`）。
3. **`grilled_fish_stall`（炙烤小鱼干摊）**
   - 视觉最差：无自定义画布，全靠原生 `Button` + `ProgressBar` 变色。
   - `MischiefBtn` 显隐直接顶移下方 `GrillGrid` 112px，造成高频误触（`grilled_fish_stall.tscn:138-145`）。
   - Lv.4 自动上菜存在逻辑 Bug：可把未撒海苔的原味鱼直接按海苔高价卖给海苔客（`grilled_fish_stall.gd:185-188, 326-332`）；且就绪态进度条锁死 100%，不显示烤焦倒计时（`443-454`）；撒海苔会重置烤焦计时器（`270`）。
   - 核心悖论：唯一有操作紧张感的小游戏，升级到 Lv.3–4 后通过自动翻面/自动上菜把玩法本身删除了。
4. **`fishing_pier`（喵喵钓鱼码头）**
   - 视觉完整度最高，但玩法零紧张感：判定区宽达 40%、进度保底 `0.06`、涨跌比 `5.7:1`，不可能跑鱼；仅 4 种渔获与 5 条漂流瓶文案，重复 3 次即耗尽新鲜感。
   - 按住 `ActionBtn` 咬钩切入收线阶段不会继承 `_btn_holding = true`（`fishing_pier.gd:444-450`），手感与直接点画布不一致。
   - 钓上三文鱼不增加仓库 `salmon`（破坏供应链闭环）。
5. **`capybara_onsen`（暖汤柚子温泉屋）**
   - 调用不存在的音效 `"serve_bell"`（`capybara_onsen.gd:223`）；全程挂机 30 秒也能稳拿 160 金币 + 60s 热潮；约 15 秒即可撞到 320 金币上限，后半局变成垃圾时间；点 1 颗柚子立刻返回即可 1 秒刷 80 金币 + 30s 热潮 + 任务进度（`247-254`）。
   - 未接入菜谱、声望星级、VIP 探店、主线里程碑、天气加成和居民昵称池。
6. **`dog_bbq_stall`（汪汪大骨头烧烤摊）**
   - **完全静音**（全脚本 0 次 `AudioManager.play_sfx()` 调用）；全程挂机 30 秒也会靠低温慢烤 `4.2%/s` 完成第 1 根骨头并稳拿 180 金币 + 60s 热潮（`dog_bbq_stall.gd:110-124, 216`）。
   - 第 3 根骨头刚触发 1.6s 庆祝动画，下一帧即调用 `queue_free()` 瞬间截断（`130-141, 273`）。
   - 与 `capybara_onsen` 核心玩法高度撞车（同为“30 秒稳宽绿条 + 点加分键”）；第 3 位橘猫客人用代码圆圈手画，未复用已有 `cat_orange.png`。

### 2.3 中后期内容空心化
- **后 3 个大区域无实质玩法增量**：北坡梯田（2 阶）、南岬灯塔（5 阶）、樱花神社（6 阶）仅扩展空地与被动倍率，**没有新物种、没有新建筑、没有新小游戏、没有新主线里程碑**（主线里程碑在 10 条 / 声望 400 即告结束，距镇长 Lv.10 所需 1,650 声望留下巨大刷分断层）。
- **造镇自由度严重不足**：48×48 超大地图却仅有 **1 个可建装饰（猫爬架）**；不能铺路、不能放树/花/灯/长椅、不能旋转建筑；建筑升级外观完全不变（仅改文字 `"Lv.X"`）。

---

## 3. 经济数值、进度曲线与恶性漏洞

### 3.1 数值失衡与消耗池枯竭
- **回报周期断崖失衡**：`shop_capybara_onsen`（建造成本 340，基础 `55 cpm`，0 耗料）回本仅 2–6 分钟；`shop_cat_meal` 升 Lv.4 花费 1,800 金币仅增 `+3 cpm`（回本 10 小时）。
- **无同名建筑数量上限 + 共享状态**：`shop_levels`、`shop_assignments`、热潮与冷却全按 `building_id` 而非建筑实例存储（`core/game_manager.gd:11-22`，`core/resident_manager.gd:91`）。升 1 次级、派 1 只猫，复制 10 家同款店全部享受满级与员工加成且不增加体力消耗。
- **金币总池过浅**：非升级类一次性总消耗（全部建筑各 1 座 1,800 + 全部 5 区扩建 3,350 + 全部 12 菜谱 3,110）仅 **8,260 金币**，而 10 个里程碑即赠送 2,260 金币，30–60 分钟后金币彻底无处可花。

### 3.2 可秒破进度的恶性漏洞（Exploits）与软锁
1. **建拆猫爬架无限刷声望 & 刷日常**：建 `decor_cat_tree` 花 80 给 15 声望，拆了退 40（净成本 2.67 金币/声望），2 分钟即可买满镇长 Lv.10；且拆建筑退款调用 `EconomyManager.add_coins()` 会推进日常“赚金币”任务（`world/town_world.gd:1108-1122`，`core/quest_manager.gd:775-792`）。
2. **VIP 探店 3 秒白嫖**：`core/event_manager.gd:153-214` 仅判 `result.completed`，进店做 1 单立刻退出即得全额 +180 金币、+30 声望、+40 口碑。
3. **1 秒退店刷热潮与零鱼耗白嫖**：`capybara_onsen`（1 颗柚子退店）与 `cat_meal_shop` / `grilled_fish_stall`（结束前退店拿全额金币且 `fish_used = 0`）。
4. **生产环境遗留调试跳时间按钮**：`ui/daily_ledger_panel.gd:275-281` 直接暴露“切换下一时段”，可无限跳天刷天气与日报。
5. **狗区绕过镇长等级锁**：底部栏“修断桥”直接调 `PackLoader.unlock_dog_park()`（`world/town_world.gd:1742`，`core/pack_loader.gd:138-162`），绕过 Lv.3 限制。
6. **满级后期日常软锁**：所有建筑升满 Lv.4 后，日常模板 `daily_upgrade_shop_1`（`core/quest_manager.gd:211-218`）永久无法完成，锁死每 4 天的日常宝箱。
7. **重启绕过采收冷却与耗料**：`harvest_cooldowns` 与小数累计器未存档，重开游戏即重置。

---

## 4. 产品外壳、UX 交互与多端体验

### 4.1 缺失基础商业游戏外壳
- **无标题界面 / 主菜单**：`project.godot:15` 冷启动直接进入 `town_world.tscn`。
- **无设置面板 / 暂停菜单 / 新档重置**：全游戏仅 1 个总静音按钮且**不持久化**；无 BGM/SFX 独立音量、震动开关、重置存档入口、制作人员名单；无桌面 `Esc` / Android 返回键处理。
- **无新手引导（FTUE）**：首局空降 48×48 地图和 5 栋建筑，顶部 4 个资源图标无文字标签与 Tooltip（`world/town_world.gd:450-476`），仅有 1 条 3.2 秒即逝的 Toast。

### 4.2 触屏与桌面双端体验摩擦
- **触屏建造预览彻底失效（手机端核心硬伤）**：`world/town_world.gd:254-286` 依赖 `get_global_mouse_position()` 绘制建造/移动绿红占地与商圈联动预览。触屏无悬停光标，玩家第一下点击即直接扣款放置或报错；拆除无二次确认，误点即毁（`1095-1126`）。
- **HUD 过度堆叠与入口冗余**：顶部 4 层 HUD 叠高 286px（不含刘海），底部建造抽屉高 362px，在短屏或横屏 PC 窗口下地图可视区被压至不足百像素；底部 5 格黄金栏位被已解锁的“狗区 ✓”永久占死；6 区域入口分散在 4 处。
- **弹窗溢出与叠加冲突**：`BuildingInspectorPopup`、`DailyLedgerPanel` 缺少 `ScrollContainer` 易垂直裁切；`_bridge_popup` 与 `DailyLedgerPanel` 绕过统一弹窗互斥，可与仓库/花名册多层叠放；跨午夜若正在玩小游戏或看弹窗，日报会直接静默丢失（`world/town_world.gd:880-885`）。
- **无障碍与桌面操作短板**：主题将 `Button/styles/focus` 设为 `StyleBoxEmpty` 隐藏键盘焦点；奶油字配薄荷/珊瑚按钮对比度仅 ~2.3–2.5:1（未达 WCAG AA）；PC 端无 WASD/方向键移屏、无小游戏键盘快捷键、滚轮线性缩放 `±0.12` 在远景端剧烈跳变；全项目 100% 硬编码简体中文，无 `tr()` 国际化框架。

---

## 5. 美术、动效与音频：明显的“拼接原型感”

1. **美术风格剧烈断层（一秒出戏）**
   - 主城建筑（`assets/textures/buildings/*.png`）、猫咪（`assets/textures/species/*.png`）与水豚包（`packs/pack_capybara/assets/*.png`）均为精细暖绘本水彩插画（64–326 KB）。
   - **狗狗包全部 4 张素材**（`dog_corgi.png`、`dog_shiba.png`、`shop_dog_bbq.png`、`prop_repaired_bridge.png`，6–29 KB）为粗描边扁平矢量占位图。修好精绘断桥 `prop_broken_bridge.png` 后反而变成简陋木筏，视觉严重倒退。
2. **精绘建筑 + 代码纯色菱形地板割裂，世界静止缺乏生机**
   - `world/iso_ground.gd:208-751` 纯用 `_draw()` 画纯色菱形与三条线草簇；全项目 **0 个 Shader**、**0 个粒子系统**。水面无波纹流动、热泉蒸汽静止、云雾不动、风车不转、喷泉不喷水、灯塔无光束（与文案宣传不符）、厨烟无动画。
   - 所有动物仅 1 张静态 PNG（靠代码拉伸/歪头），无走路/坐卧/进食/互动帧动画。
3. **字体与 Emoji 跨端隐患**
   - 全项目**无任何打包字体文件（`.ttf`/`.otf`）**，`storybook_theme.tres` 未指定 `default_font`，UI 退化为冰冷系统默认字体；且大量依赖系统 Emoji，同时 `onsen_stage.gd:328, 569` 使用 `ThemeDB.fallback_font` 绘制中文，跨设备/Web 导出极易出现方框乱码。
4. **音频极度匮乏**
   - 全游戏**仅 1 首 BGM**（`bgm_hot_springs_town.ogg`）覆盖全时段、全天气、全区域和全部 6 个小游戏；无环境底噪（海浪、雨声、油烟、温泉水声）。
   - `dog_bbq_stall` 零音效；`capybara_onsen` 调用无效音效键 `"serve_bell"`；`AudioManager` 的 8 通道轮询不优先找空闲播放器，易打断正在播放的音效。
5. **正反馈（Game Feel / Juice）薄弱**
   - 收益无地图飘字、顶栏数字无滚动弹跳、建拆升级无粒子尘土、进出小游戏硬切无转场、小游戏结束无正式结算弹窗（仅弹 3.2 秒易被覆盖的 Toast）。

---

## 6. 发版级硬伤 Bug、性能隐患与工程短板清单

| 级别 | 问题 | 源码定位 | 具体影响 |
| :---: | --- | --- | --- |
| **P0** | 建造/移动模式每帧全图重绘 4,096 格 | `world/town_world.gd:254-286` → `world/iso_ground.gd:208-258` | `_process` 未判格变化，60 FPS 每帧重绘 64×64 地形并分配数万字典，手机端严重卡顿发烫 |
| **P0** | 对 ETC2/ASTC 压缩纹理直接 `resize()` | `ui/storybook_ui.gd:202-206` + `project.godot:57` | 未先 `img.decompress()`，Android/iOS 导出后 UI 图标缩放失败/破图 |
| **P0** | 按摩馆与傍晚休息 Buff 反向加速体力消耗 | `core/game_manager.gd:54-56` → `core/resident_manager.gd:625-639` | 传入放大后的 `delta_sec`，导致上班猫咪体力/心情消耗反增 1.5×–3.0× |
| **P0** | 存档非原子写 + 坏档直接覆盖清零 | `core/save_manager.gd:49-69` + `world/town_world.gd:137, 181` | 崩溃写坏 JSON 后，下次启动直接用 1 级新档覆盖玩家存档，无 `.tmp`/`.bak` 保护，`SAVE_VERSION` 未校验 |
| **P0** | 钓鱼小游戏永远不产出仓库 `salmon` | `minigames/fishing_pier/fishing_pier.gd:381-386, 533` | 违背游戏内指引，开局 4 分钟猫饭馆即陷入持续缺货 |
| **P0** | 4 栋核心建筑无法指派店员 | `ui/resident_roster_panel.gd:26-31, 82-93` | `shop_massage`、`shop_catnip_cafe`、`producer_garden`、`producer_supply_dock` 漏配在 `WORK_SITES` |
| **P0** | `MiniGameBridge` 空场景路径永久锁死 | `core/minigame_bridge.gd:12` + `world/town_world.gd:1430` | 先置 `is_in_minigame = true` 再 `return`，触发后全游戏永久无法开店或刷事件 |
| **P1** | 离线收益漏算等级倍率 + 鲜鱼静默吞没 | `core/game_manager.gd:153-155` + `core/inventory_manager.gd:286-298` | 升级离线 0 收益；离线弹出 +576 鲜鱼但被仓库 60 上限静默截断 |
| **P1** | 鱼满仓信号重入导致任务双倍计数 | `core/inventory_manager.gd:286-298` + `core/quest_manager.gd:775-796` | 嵌套 emit `resources_changed` 破坏 `_last_fish` 差值统计 |
| **P1** | 幽灵地标 `anchor_festival_stage` 与空壳事件 `rainy_rare_stray` | `world/town_map_layout.gd:159`, `ui/town_expand_popup.gd:74`, `core/event_manager.gd` | 弹窗宣传的功能完全不存在或无实际效果 |
| **P1** | 烤鱼摊捣蛋按钮顶移网格 + Lv.4 卖错鱼 | `minigames/grilled_fish_stall/grilled_fish_stall.tscn:138`, `.gd:185-188` | 频繁误触 + 原味鱼按海苔价卖给海苔客 |
| **P1** | 流浪猫收编不筛选物种 + 收编狗狗/自动升级误完任务 | `core/resident_manager.gd:778-799`, `core/quest_manager.gd:826-840` | 洗护屋刷出无贴图狗/水豚；解锁狗区误完“救助小猫”任务 |
| **P1** | 40+ `PointLight2D` 超出 GL Compatibility 16 灯上限 | `world/atmosphere_overlay.gd:225-391` + `project.godot:55-56` | 远景缩放时部分路灯与建筑灯光闪烁/丢失 |
| **P1** | 退出时 Ogg 音频资源泄漏 | Godot 4.8 headless 实测（`--verbose`） | 仅启动 3 秒退出即报 `4 ObjectDB instances leaked`、`2 resources still in use` |
| **P1** | 打包发行未达到上线标准 | `.github/workflows/build-release.yml:173`, `export_presets.template.cfg` | Android 用 `--export-debug` + 临时调试签名、`version/code=1` 写死、三端图标为空、macOS 未公证、**零自动化测试** |

---

## 7. 四阶段重塑路线图（从“原型沙盒”到“可上线好游戏”）

> 核心原则：**停止横向堆新地图与新名词**，优先修补底座 → 打通玩法深度 → 统一视听与外壳 → 完成工程发行闭环。

### 阶段 P0｜止血与底座修补（目标：稳定可玩、无明显穿帮）
- [ ] **性能与导出修复**：建造预览改为独立轻节点 + 格坐标脏检查（禁止重绘 4,096 格地板）；`StorybookUI.load_icon` 先 `decompress()` 再缩放或改用 `TextureRect` 缩放；清理退出时 `AudioStreamPlayer` 流引用消除 ObjectDB 泄漏。
- [ ] **核心逻辑 Bug 清零**：修复按摩馆/傍晚体力反向消耗、钓鱼产出真实 `salmon`、全建筑补齐 `WORK_SITES` 派员、`MiniGameBridge` 防锁死、鱼满仓信号防重入、离线收益补齐 `lv_mult` 并明确仓库上限提示、补全 `capybara_onsen` 音效与 `dog_bbq_stall` 音效。
- [ ] **堵住数值漏洞与调试残留**：移除日报“切换下一时段”按钮；拆除不再返还声望且不计入赚钱任务（或建装饰改为首次图鉴给声望）；修复狗区绕级、VIP 3 秒退店、1 秒退店刷奖、提前退店免鱼耗漏洞；为建筑引入实例级 ID 或合理上限。
- [ ] **存档安全重构**：实现 `.tmp` 写入 → 校验 → 轮换 `.bak` → 原子重命名；损坏时提示并回滚备份，禁止直接覆盖清零；接入 `SAVE_VERSION` 迁移函数与全局 `reset_all_state()`。
- [ ] **触屏与基础交互补齐**：建造/移动改为“可拖动幽灵预览 + 确认/取消按钮”；拆除加二次确认；接入桌面 `Esc` / Android 返回键、鼠标滚轮指数缩放与弹窗互斥栈。

### 阶段 P1｜立住“好玩”的核心（目标：玩 20+ 局依然上瘾）
- [ ] **打通经营 × 小游戏 × 养成三角闭环**：
  - 菜谱解锁真正向小游戏注入新菜品、新配料、更高小费与视觉差异；
  - 派驻店员的等级、特质与羁绊（`bond_level`、`mood`）在小游戏内具象生效（如切菜加速、耐心延长、触发招牌暴击、稀有鱼概率提升）；
  - VIP 探店与海鲜节变成真正的特殊客人、专属限时订单与外观演出。
- [ ] **小游戏深度重塑与去同质化**：
  - 为 `grilled_fish_stall` 补齐独立手绘烤炉舞台与动效，重构 Lv.3–4 升级为“扩炉/连击倍率/解锁秘制酱料”而非自动托管，固定捣蛋按钮布局不再顶移网格；
  - `cat_meal_shop` 升级为由已解锁菜谱驱动的动态订单池 + 忌口/乱加惩罚 + 摆盘连击评分；
  - 重构 `dog_bbq_stall` 或 `capybara_onsen` 其一的底层玩法，消除“30 秒稳绿条”机制撞车，引入真实失误代价与高分技巧上限；
  - 为 `shop_massage`、`shop_catnip_cafe` 补齐专属小游戏（或明确重定位并修复详情页），补齐 `pack_capybara` 菜谱/VIP/里程碑/天气全套内容；
  - 所有小游戏结束统一展示**有仪式感的结算面板**（星级动画、金币/声望/食材/熟客成长明细），替代 3.2 秒 Toast。
- [ ] **小镇“活起来”与真正可自由造镇**：
  - 升级居民 AI：按昼夜/天气/体力进店排队、长椅打盹、温泉泡汤、雨天躲檐，支持**点击撸猫/投喂涨羁绊并获得小礼物**，实装配饰佩戴显示与昵称展示；
  - 扩充装饰与自定义系统：至少新增 15–25 种可建装饰（树、花坛、围栏、灯笼、长椅、摊位、地砖）及中后期金币回收池（仓库扩容、外观皮肤、图鉴收集）。

### 阶段 P2｜视听统一与完整产品外壳（目标：具备上架商店的卖相）
- [ ] **美术统一与动态氛围**：
  - 按水彩绘本风重绘 `pack_dogs` 全部 4 张占位图（柯基、柴犬、烧烤摊、修好的桥）；
  - 地面升级为手绘拼接 TileSet / 质感贴图，补齐水面波纹 Shader、热泉与烟囱粒子、风车旋转、喷泉水花、灯塔光束与 2–4 帧动物基础动画；
  - 优化夜间灯光方案（烘焙光晕精灵 + 视口裁剪），规避 GL Compatibility 16 盏 `PointLight2D` 上限。
- [ ] **字体、图标与音频升级**：
  - 打包开源可商用的圆润绘本中文字体（`.ttf`/`.otf`）并配置到 `storybook_theme.tres`；用统一手绘图标替换散落 Emoji；修复按钮色彩对比度（达 WCAG AA）。
  - 扩充至至少 3–4 首差异化 BGM（日间/夜间/快节奏厨房/治愈洗护温泉）+ 环境音底噪，补全全部音效并做 BGM/SFX 独立音量持久化。
- [ ] **完整产品外壳与新手体验**：
  - 制作标题界面（主视觉、继续游戏、新游戏/档位管理）、完整设置面板；
  - 设计 2 分钟可交互新手引导（钓第一条鱼 → 做第一份猫饭 → 救第一只猫 → 建第一家店并指派员工）；
  - 补齐图鉴/成就面板（鱼类、菜谱、居民档案、地标打卡）与统一弹窗动效/转场。

### 阶段 P3｜发行工程化与质量保障
- [ ] **三端正式打包配置**：Android 切换正式 Release 签名、自动递增 `versionCode`；补全 Android 自适应图标、Windows `.ico`、macOS `.icns` 及签名公证流程；补齐 Web 端安全区适配。
- [ ] **自动化测试与 CI 护栏**：为经济产出、离线结算、供应链耗料、存档序列化/坏档恢复、任务计数编写无头 GDScript 回归测试，接入 GitHub Actions 每次提交自动运行。
