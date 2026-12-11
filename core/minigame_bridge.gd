extends Node

signal minigame_requested(context: MiniGameContext)
signal minigame_completed(result: MiniGameResult)

var is_in_minigame: bool = false


func launch_minigame(context: MiniGameContext) -> void:
	if is_in_minigame:
		return
	is_in_minigame = true
	minigame_requested.emit(context)


func finish_minigame(result: MiniGameResult) -> void:
	is_in_minigame = false
	if result.completed:
		if result.fish_used > 0:
			EconomyManager.spend_fish(result.fish_used)
		if result.fish_earned > 0:
			EconomyManager.add_fish(result.fish_earned)
		if result.coins_earned > 0:
			EconomyManager.add_coins(result.coins_earned)
		if TimeWeatherManager != null and (result.coins_earned > 0 or result.fish_earned > 0):
			TimeWeatherManager.record_daily_income(result.building_id, result.coins_earned, result.fish_earned)
		if result.stars > 0:
			EconomyManager.add_fame(result.stars * 5)
		if ResidentManager != null and result.building_id != "":
			ResidentManager.grant_work_exp(result.building_id, 15 + result.stars * 5)
		if result.rescued_species_id != "":
			var new_cat := ResidentManager.add_resident_by_id(result.rescued_species_id)
			if new_cat != null:
				GameManager.show_toast("救助成功！新居民「%s」入住猫咪小镇啦！" % new_cat.display_name)
		if result.fever_duration_sec > 0.0:
			GameManager.activate_fever(result.building_id, result.fever_duration_sec)
		if EventManager != null:
			var vip_res: Dictionary = EventManager.consume_vip_challenge_reward(result.building_id, result.stars, result.coins_earned)
			if bool(vip_res.get("triggered", false)):
				var vip_msg: String = str(vip_res.get("message", ""))
				if not vip_msg.is_empty():
					GameManager.show_toast(vip_msg)
		SaveManager.save_game()
	minigame_completed.emit(result)
