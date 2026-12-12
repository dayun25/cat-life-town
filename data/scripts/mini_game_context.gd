class_name MiniGameContext
extends Resource

## 主城进入任意店铺小游戏时的统一入参
@export var building_id: String = ""
@export var building_name: String = ""
@export var building_level: int = 1
@export var assigned_staff_ids: Array[String] = []
@export var available_fish: int = 0
@export var trigger_reason: String = "normal" # "normal" | "vip" | "research" | "upgrade" | "stray_rescue"
@export var target_species_id: String = ""
@export var instance_id: String = ""
@export var staff_bonus: float = 1.0
@export var is_vip: bool = false
@export var is_festival: bool = false
var shift_id: int = 0
