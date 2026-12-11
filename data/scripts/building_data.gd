class_name BuildingData
extends Resource

## 小镇建筑与店铺配置（占地、造价、挂机产出及关联小游戏）
@export var building_id: String = "shop_cat_meal"
@export var display_name: String = "鲜食猫饭馆"
@export var category: String = "shop" # "shop" | "producer" | "decor" | "housing"
@export var footprint: Vector2i = Vector2i(2, 2)
@export var build_cost: int = 100
@export var coins_per_minute: float = 12.0
@export var fish_per_minute: float = 0.0
@export var base_color: Color = Color("#E7C8A0")
@export var roof_color: Color = Color("#D97A54")
@export var minigame_scene_path: String = ""
@export var district_id: String = "cat_main_street"
@export var description: String = ""
