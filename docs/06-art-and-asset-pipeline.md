# 06 · 个人零美术基础：AI 辅助美术与素材生产规范

> 面向 **1 人独立开发、无专业手绘基础、全程 AI 出图 + 轻度修图裁剪** 的落地工作流。核心目标：**用最少张数做出统一绘本感，且后期请画师精修时可按同名贴图无缝替换，零代码返工。**

---

## 一、画风统一宪法（消除“AI 拼贴塑料感”的 4 条铁律）

AI 单张图往往很好看，但拼在一个游戏里容易显得杂乱。全项目必须死守以下 4 条规范：

1. **统一暖绘本色板（低饱和、柔和、不刺眼）**：
   * 背景奶油白：`#FFF8EC`
   * 暖木建筑色：`#C9976B` / `#E7C8A0`
   * 草地柔绿：`#A8D5A2` / 浅薄荷：`#9ED8BE`
   * 水渠柔蓝：`#7EC8E3`
   * 点缀橘猫橙：`#F2A65A` / 奶油粉：`#F4B6C2`
2. **绝不用纯黑描边**：所有建筑、角色、食材统一使用 **深暖棕色柔边描边（`#4A3525`）**，这是“绘本感”和“廉价贴图感”的分水岭。
3. **统一左上角柔光 + 统一脚底投影**：
   * AI 生成素材时尽量要求无杂乱背景阴影；
   * 进 Godot 后，所有建筑和动物统一挂一张同款半透明椭圆阴影图（颜色 `#4A3525`，透明度 `22%`），立刻“踩实地面”。
4. **地砖买/改，核心主体用 AI**：
   * 无缝拼接的 2.5D 等距地砖（草地、石板、水面）用 AI 极难做到边缘无缝，**建议直接从 itch.io / Kenney 购买或下载可商用基础 Isometric 瓦片，用 PS/免费工具统一调成上述暖色板**，能省掉 80% 痛苦。

---

## 二、可直接复用的 AI 出图 Prompt 模板

> 每次生成都保留固定的**画风锚点前缀**，确保不同批次产物画风一致。

### 通用画风锚点前缀（英文出图最稳）
```text
warm hand-drawn 2D storybook game asset, cozy pastel sunlit palette, soft dark warm-brown outlines (#4A3525), clean readable silhouette, subtle watercolor/gouache texture, no text, isolated on pure solid white background, no drop shadow on ground
```

### 1. 2.5D 等距建筑模板
```text
[通用画风锚点前缀], 2.5D isometric architectural game sprite (2:1 diamond base angle), cozy cute wooden "Cat Food Restaurant" with fish signboard, tiny awning, warm glowing window, miniature cat-scale props, centered composition, full building visible without cropping
```

### 2. Q 版猫咪角色 / 部件模板
```text
[通用画风锚点前缀], adorable chibi round orange tabby cat character facing slightly front-left, chubby bean-shaped body, big expressive head, tiny paws, cute simple cartoon style like Cats & Soup and Animal Restaurant, centered on pure white background
```

### 3. 店内纯 2D 食材 / 工具图标模板
```text
[通用画风锚点前缀], top-down 2D casual mobile game icon of fresh salmon fillet slice, appetizing glossy hand-painted food illustration, thick clean brown outline, centered on pure white background
```

---

## 三、零基础 5 分钟后期修图 SOP（每张图只做 3 步）

可用工具：**Photopea（免费网页版 PS） / Photoshop / 醒图 / 本地开源去背（rembg）**。

1. **自动去背 + 清白边**：一键抠图去除白底后，对选区做 `收缩 1px` 或轻微羽化，彻底消除透明边缘的白色锯齿。
2. **统一色温**：建一个固定的调色预设（轻微偏暖黄、略降过高饱和度），所有新生成的图套用同一个预设，保证放进主城色温一致。
3. **标准化尺寸与锚点对齐**：
   * **2.5D 建筑**：底面严格对齐一张 `2:1` 菱形参考网格模板，画布留出顶部空间，导出 `512×512`（或 `256×256`）PNG；
   * **小猫角色/部件**：统一导出 `256×256` PNG；
   * **食材/道具图标**：统一导出 `128×128` PNG。

---

## 四、小猫动画零手绘方案：部件拼装 + Godot 补间（Rigging）

**严禁画逐帧动画！** 所有动物共享同一套极简节点骨架 `AnimalRig.tscn`，只靠 Godot `AnimationPlayer` 做 Q 弹形变（Squash & Stretch）就能非常可爱：

```text
AnimalRig (Node2D, 锚点在脚底中心)
├── Shadow (Sprite2D: 统一半透明暖棕椭圆阴影)
└── BodyPivot (Node2D: 做上下弹跳与压扁拉长)
    ├── Tail (Sprite2D: 绕尾根做正弦摆动)
    ├── Body (Sprite2D: 圆滚滚身体底图)
    ├── PawL / PawR (Sprite2D: 两只小短爪，吃饭/埋屎时挥动)
    └── HeadPivot (Node2D: 轻微歪头与呼吸起伏)
        ├── EarL / EarR (Sprite2D: 偶尔抖耳)
        ├── Head (Sprite2D: 头部底图)
        ├── FaceOverlay (Sprite2D: 切换 5 种通用表情：普通/星星眼/眯眼呼噜/嫌弃/打滚)
        └── Accessory (Sprite2D: 洗护屋送的红领结/铃铛/小花)
```

### MVP 只需做 5 个通用动画（全物种直接复用）
1. `idle_breathe`：身体缓慢微压扁回弹 + 尾巴轻摇。
2. `walk_bounce`：每 0.35s 身体拉长跳起 6px 再轻微压扁落地 + 头部微晃（不需要画迈腿！）。
3. `happy_jump`：原地小跳两次 + 头部旋转摆动 + 发射爱心粒子。
4. `eat_chomp`：头部快速上下点动咀嚼 + 表情切为“眯眼呼噜”。
5. `bury_poop`：整体后退一小步 + `PawR` 快速前后扒拉 3 下 + 表情切为“嫌弃”。

> **扩展红利**：以后加新花色猫咪只需换 `Body/Head/Tail` 贴图；以后加**狗狗/水豚/仓鼠包**只需替换头部和耳朵图，整套动画 0 重做！

---

## 五、MVP 最小可视化资产清单（仅 ~40 张图即可撑起精致 Demo）

> **再次强调**：第 1~2 周先用纯色色块/占位图跑通逻辑，第 3~4 周再按此清单逐批替换正式图。

| 分类 | 具体清单 | 数量 |
| :--- | :--- | :--- |
| **等距地砖** | 草地×2、石板路×3、水渠×2、木码头地板×2（优先商用瓦片改色） | ~9 张 |
| **2.5D 建筑** | 鲜食猫饭馆、蓬松洗护屋、炙烤小鱼干摊、钓鱼码头、猫窝民宅 | 5 张 |
| **街道装饰** | 猫爬架、鱼形喷泉、纸箱长椅、猫耳路灯、小灌木、东边断桥（预告） | 6 张 |
| **猫咪角色** | 3~6 种初始猫外观（橘猫/布偶/三花/奶牛等）+ 1 套脏兮兮泥点覆盖层 + 5 个通用表情 | ~12 张 |
| **店内食材与工具** | 三文鱼(整/切)、鸡胸(整/切)、南瓜、蛋黄、胡萝卜、猫条、冻干/猫薄荷、烤鱼(生/熟/焦)、花洒/香波/吹风机 | ~16 张 |
| **通用 UI 与粒子** | 小鱼干币图标、气泡框、爱心/星星/泡泡/烟雾 4 张小粒子贴图 | ~6 张 |

---

## 六、低成本音效与 BGM 清单（高性价比质感来源）

推荐免费可商用音效库：**Freesound.org（CC0 协议） / Pixabay Audio / Kenney Audio Packs**。

MVP 必配 **12 个核心短音效**（OGG 格式，单文件 < 50KB）：
1. 轻快 UI 点击音（木鱼/拨片脆响）
2. 建筑落成“嘭 + 叮铃”音
3. 小鱼干金币叮当声
4. 切肉“咔嚓”脆响
5. 食材落碗 Q 弹“噗通”声
6. 烤鱼滋滋油煎循环声 + 翻面轻响
7. 水流冲淋白噪音 + 泡泡“啵啵”破裂声
8. 柔和吹风机风声
9. 猫咪开心“喵呜” + 呼噜声（核心情绪杀手锏！）
10. 猫咪嫌弃短哼 / 扒沙声
11. 捣蛋提醒“叮！”警示音
12. 1 首轻快温暖的 Lo-fi / 尤克里里循环 BGM

---

## 七、后期扩人 / 请画师的无缝升级路径

所有贴图在 Godot 中按固定命名与目录存放（如 `res://assets/buildings/shop_cat_meal.png`、`res://assets/species/cat_orange/`）。未来项目有收入或组建 2~4 人小团队时，画师只需按照**相同画布尺寸、脚底锚点与文件名**覆盖导出，游戏画面即可瞬间升级为商业级手绘品质，无需修改任何 GDScript 业务代码。
