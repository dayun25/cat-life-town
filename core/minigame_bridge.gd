extends Node

signal minigame_requested(context: MiniGameContext)
signal minigame_completed(result: MiniGameResult)
signal shift_settled(result: MiniGameResult, saved: bool)
signal launch_failed(reason: String)

var is_in_minigame: bool = false
var current: MiniGameContext
var _sequence: int = 0
var _settling := false


func launch_minigame(context: MiniGameContext) -> void:
	if is_in_minigame or _settling:
		return
	var data: BuildingData = GameManager.building_catalog.get(context.building_id) if context else null
	if data == null or data.minigame_scene_path.is_empty() or not ResourceLoader.exists(data.minigame_scene_path) or minigame_requested.get_connections().is_empty():
		abort_launch()
		return
	if context.instance_id.is_empty():
		for entry in GameManager.placed_buildings:
			if entry["building_id"] == context.building_id:
				context.instance_id = entry["instance_id"]
				break
	if GameManager.get_placement(context.instance_id).get("building_id", "") != context.building_id:
		abort_launch("这家店已搬走，请重新选择。")
		return
	_sequence += 1
	context.shift_id = _sequence
	context.building_level = GameManager.get_shop_level(context.instance_id)
	context.available_fish = EconomyManager.fish
	context.staff_bonus = ResidentManager.get_shop_talent_multiplier(context.instance_id)
	context.is_vip = EventManager.get_active_vip_shop_id() == context.building_id
	context.is_festival = EventManager.is_festival_active() and (data.category == "shop" or context.building_id == "producer_pier")
	context.assigned_staff_ids.clear()
	var staff := ResidentManager.get_assigned_instance(context.instance_id)
	if staff:
		context.assigned_staff_ids.append(staff.uid)
	current = context
	is_in_minigame = true
	minigame_requested.emit(context)


func abort_launch(reason: String = "暂时无法开店，试试其他店铺吧。") -> void:
	is_in_minigame = false
	current = null
	GameManager.show_toast(reason)
	launch_failed.emit(reason)


func is_material_reserved(item: String) -> bool:
	if current == null or item.is_empty():
		return false
	match current.building_id:
		"shop_cat_meal":
			return item in ["salmon", "chicken", "duck", "pumpkin", "egg_yolk", "catnip", "fish_common"]
		"shop_dog_bbq":
			return (
				item == "bone_prime"
				or (item == "chicken" and RecipeManager.is_unlocked("dog_chicken_skewer"))
				or (item == "fish_common" and RecipeManager.is_unlocked("dog_surf_turf"))
			)
		"shop_grilled_fish":
			return (
				item == "fish_common"
				or (item == "salmon" and RecipeManager.is_unlocked("grill_golden_salmon"))
				or (item == "pumpkin" and RecipeManager.is_unlocked("grill_honey_yuzu"))
			)
		"shop_grooming":
			if item == "catnip":
				return RecipeManager.is_unlocked("groom_catnip_spa") or RecipeManager.is_unlocked("groom_royal_style")
			return item == "egg_yolk" and RecipeManager.is_unlocked("groom_sakura_fluff")
	return false


func finish_minigame(result: MiniGameResult) -> void:
	if current == null or _settling or not is_in_minigame:
		return
	if result == null:
		abort_launch("本次服务已取消。")
		return
	if result.building_id != current.building_id or result.shift_id != current.shift_id:
		return
	# 先关闭本局入口，返回键、倒计时和动画完成回调不能各结算一次。
	var context := current
	_settling = true
	current = null
	is_in_minigame = false
	result.instance_id = context.instance_id
	result.shift_id = context.shift_id
	if result.completed:
		_apply_result(context, result)
	# 任务、口碑、相册等订阅者必须同步完成，再提交同一份快照。
	minigame_completed.emit(result)
	if result.completed:
		var saved := SaveManager.save_game()
		shift_settled.emit(result, saved)
	_settling = false


func _apply_result(context: MiniGameContext, result: MiniGameResult) -> void:
	var bid := context.building_id
	var costs := result.items_used.duplicate()
	if result.fish_used > 0:
		costs["fish_common"] = int(costs.get("fish_common", 0)) + result.fish_used
	if not InventoryManager.consume_batch(costs):
		result.completed = false
		result.full_clear = false
		GameManager.show_toast("原料不足，本次未扣料。补货后再开店吧。")
		return
	result.items_used = costs
	var goods := result.items_earned.duplicate()
	if result.fish_earned > 0:
		goods["fish_common"] = int(goods.get("fish_common", 0)) + result.fish_earned
	result.items_earned = {}
	for item in goods:
		var amount := maxi(0, int(goods[item]))
		var added := InventoryManager.add_item(item, amount)
		if added > 0:
			result.items_earned[item] = added
		if added < amount:
			result.overflow[item] = amount - added
	result.fish_earned = int(result.items_earned.get("fish_common", 0))
	result.coins_earned = maxi(0, result.coins_earned)
	# 各游戏已将员工与节庆小费计入实收，明细仅用于展示，不能二次相乘。
	EconomyManager.add_coins(result.coins_earned)
	TimeWeatherManager.record_daily_income(context.instance_id, result.coins_earned, result.fish_earned)
	result.stars = clampi(result.stars, 0, 3)
	if not result.full_clear:
		result.fever_duration_sec = 0
		result.stars = 0
	if result.stars > 0:
		EconomyManager.add_fame(result.stars * 5)
	ResidentManager.grant_work_exp(context.instance_id, 5 + result.stars * 5)
	if result.full_clear and not result.rescued_species_id.is_empty():
		var rescue := bid == "shop_grooming"
		var new_resident := ResidentManager.add_resident_by_id(result.rescued_species_id, result.accessory_id, rescue)
		if new_resident:
			result.resident_uid = ResidentManager.resident_instances.back().uid
	if result.fever_duration_sec > 0.0:
		GameManager.activate_fever(context.instance_id, result.fever_duration_sec)
	if result.full_clear and context.is_vip and result.stars >= 2:
		result.vip_bonus = EventManager.consume_vip_challenge_reward(bid, result.stars, result.coins_earned, context.instance_id)
