class_name MiniGameResult
extends Resource

## 任意店铺小游戏结束时返回给主城的统一结算结果
@export var building_id: String = ""
@export var completed: bool = true
@export var stars: int = 3
@export var coins_earned: int = 0
@export var fish_earned: int = 0
@export var fish_used: int = 0
@export var unlocked_recipe_id: String = ""
@export var rescued_species_id: String = ""
@export var fever_duration_sec: float = 0.0
