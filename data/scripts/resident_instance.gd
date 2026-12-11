class_name ResidentInstance
extends Resource

## 动物居民个体档案（v2.2：昵称、等级/经验、好感度、体力、心情、性格特质与派驻岗位）

const MAX_LEVEL: int = 10
const MAX_BOND_LEVEL: int = 5
const TIRED_STAMINA_THRESHOLD: float = 30.0
const LEVEL_BONUS_PER_LEVEL: float = 0.04

@export var uid: String = ""
@export var species_id: String = ""
@export var nickname: String = ""
@export var level: int = 1
@export var exp: int = 0
@export var bond_level: int = 1
@export var bond_exp: int = 0
@export var stamina: float = 100.0
@export var mood: float = 100.0
@export var trait_id: String = ""
@export var accessory_id: String = ""
@export var assigned_building_id: String = ""


func is_tired() -> bool:
	return stamina <= TIRED_STAMINA_THRESHOLD


func get_level_bonus() -> float:
	return float(clampi(level, 1, MAX_LEVEL) - 1) * LEVEL_BONUS_PER_LEVEL


func get_exp_to_next_level() -> int:
	if level >= MAX_LEVEL:
		return 0
	return 40 + (level - 1) * 20


func get_bond_exp_to_next_level() -> int:
	if bond_level >= MAX_BOND_LEVEL:
		return 0
	return 30 * bond_level


func to_dict() -> Dictionary:
	return {
		"uid": uid,
		"species_id": species_id,
		"nickname": nickname,
		"level": clampi(level, 1, MAX_LEVEL),
		"exp": maxi(0, exp),
		"bond_level": clampi(bond_level, 1, MAX_BOND_LEVEL),
		"bond_exp": maxi(0, bond_exp),
		"stamina": clampf(stamina, 0.0, 100.0),
		"mood": clampf(mood, 0.0, 100.0),
		"trait_id": trait_id,
		"accessory_id": accessory_id,
		"assigned_building_id": assigned_building_id,
	}


static func from_dict(d: Dictionary) -> ResidentInstance:
	var inst := ResidentInstance.new()
	inst.uid = str(d.get("uid", ""))
	inst.species_id = str(d.get("species_id", ""))
	inst.nickname = str(d.get("nickname", ""))
	inst.level = clampi(int(d.get("level", 1)), 1, MAX_LEVEL)
	inst.exp = maxi(0, int(d.get("exp", 0)))
	inst.bond_level = clampi(int(d.get("bond_level", 1)), 1, MAX_BOND_LEVEL)
	inst.bond_exp = maxi(0, int(d.get("bond_exp", 0)))
	inst.stamina = clampf(float(d.get("stamina", 100.0)), 0.0, 100.0)
	inst.mood = clampf(float(d.get("mood", 100.0)), 0.0, 100.0)
	inst.trait_id = str(d.get("trait_id", ""))
	inst.accessory_id = str(d.get("accessory_id", ""))
	inst.assigned_building_id = str(d.get("assigned_building_id", ""))
	if inst.trait_id == "trait_chill":
		inst.mood = maxf(inst.mood, 70.0)
	return inst
