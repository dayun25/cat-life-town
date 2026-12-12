class_name MiniGameResult
extends Resource

## 任意店铺小游戏结束时返回给主城的统一结算结果
@export var building_id: String = ""
@export var completed: bool = false
@export var stars: int = 0
@export var coins_earned: int = 0
@export var fish_earned: int = 0
@export var fish_used: int = 0
@export var unlocked_recipe_id: String = ""
@export var rescued_species_id: String = ""
@export var fever_duration_sec: float = 0.0
@export var items_used: Dictionary = {}
@export var items_earned: Dictionary = {}
@export var full_clear: bool = false
@export var accessory_id: String = ""
var shift_id: int = 0
var instance_id: String = ""
var resident_uid: String = ""
var overflow: Dictionary = {}
var vip_bonus: Dictionary = {}
var staff_tip: int = 0
var festival_tip: int = 0
