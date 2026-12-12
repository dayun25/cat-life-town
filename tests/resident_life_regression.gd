extends Node

const TOWN := preload("res://world/town_world.tscn")
const MEAL := "shop_cat_meal"
const BENCH := "decor_bench"
const FLOWERS := "decor_flowers"
var town
var a
var b
var checks := 0
var failures := 0


func _ready() -> void:
	var project := str(ProjectSettings.get_setting("application/config/name"))
	if (not project.begins_with("CatLifeSaveTest_") or OS.get_user_data_dir().get_file() != project
			or ProjectSettings.get_setting("application/config/use_custom_user_dir", false)):
		push_error("Refusing to run outside an isolated CatLifeSaveTest_ copy")
		get_tree().quit(2)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(false)
	GameManager.set_process(false)
	EventManager.set_process(false)
	TimeWeatherManager.set_process(false)
	SaveManager.select_slot(3)
	if not SaveManager.reset_save():
		push_error("Failed to initialize isolated slot")
		get_tree().quit(2)
		return
	await get_tree().process_frame
	_enter()
	_neighbors()
	_schedule()
	_interruptions()
	_week()
	_leave()
	_enter()
	_check(a.visit_site(MEAL), "returned town reserves again")
	_leave()
	await get_tree().process_frame
	await get_tree().process_frame
	if failures == 0:
		print("RESIDENT_LIFE_REGRESSION_OK ", checks, " checks")
	get_tree().quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _enter() -> void:
	SaveManager.story["intro"] = "done"
	town = TOWN.instantiate()
	town.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(town)
	seed(4520)
	TimeWeatherManager.current_phase_id = "morning"
	TimeWeatherManager.current_weather = "sunny"
	_check(town._animal_agents.size() == 3 and GameManager.visit_slots.is_empty(), "clean town")
	a = town._animal_agents[0]
	b = town._animal_agents[1]


func _leave() -> void:
	town.free()
	_check(GameManager.visit_slots.is_empty(), "leaving clears seats")


func _meet() -> void:
	a.position = Vector2(-64, 0)
	b.position = Vector2(64, 0)
	town._animal_agents[2].position = Vector2(600, 0)
	town._schedule_neighbors(0.5)


func _neighbors() -> void:
	_meet()
	_check(a.life_snapshot().partner_uid == b.resident.uid and b.life_snapshot().partner_uid == a.resident.uid, "mutual")
	_check(a.life_snapshot().facing == 1 and b.life_snapshot().facing == -1, "face each other")
	_check(a.life_snapshot().speaking and not b.life_snapshot().speaking, "one speaker")
	var line: String = a._bubble.text
	get_tree().paused = true
	_check(not a.can_process() and not b.can_process(), "both pause")
	get_tree().paused = false
	for i in 21:
		a._process(0.1)
		b._process(0.1)
	_check(b.life_snapshot().speaking and not a.life_snapshot().speaking, "reply")
	for i in 18:
		a._process(0.1)
		b._process(0.1)
	_meet()
	_check(a.life_snapshot().partner_uid == "" and not b.can_greet(), "cooldown")
	a._cooldown = 0
	b._cooldown = 0
	a.resident.bond_level = 4
	_meet()
	_check(a._bubble.text != line and a.life_snapshot().speaking, "bond changes greeting")
	a.say("任务提示")
	_check(b.life_snapshot().partner_uid == "" and not b.life_snapshot().speaking, "player interrupts")
	_check(a.visit_site(MEAL), "forced visit")
	a._process(0.1)
	_check(a._bubble.text == "任务提示" and a.life_snapshot().speaking, "preserve task")
	a.stop_visit()
	a._process(100)
	_check(not a.life_snapshot().speaking, "task expires")
	a._cooldown = 0
	b._cooldown = 0
	_meet()
	_check(a.life_snapshot().activity == "greet" and b.visit_site(MEAL), "visit interrupts pair")
	_check(a.life_snapshot().partner_uid == "" and not a.visit_site(MEAL), "exclusive seat")
	b.stop_visit()
	b._process(100)
	a._cooldown = 0
	b._cooldown = 0
	_meet()
	b.set_process(false)
	a._process(0.1)
	_check(a.life_snapshot().partner_uid == "" and b.life_snapshot().partner_uid == "", "panel pause releases both")
	b.set_process(true)
	a._cooldown = 0
	b._cooldown = 0
	_meet()
	var parent: Node = b.get_parent()
	parent.remove_child(b)
	_check(a.life_snapshot().partner_uid == "" and not a.life_snapshot().speaking, "neighbor left")
	parent.add_child(b)


func _schedule() -> void:
	# 在入口附近补齐初始小镇尚未建造的目的地，只测调度和寻路。
	for kind in ["shop_catnip_cafe", FLOWERS, BENCH, "housing_cat_house"]:
		GameManager.register_building(kind, Vector2i(17, 20))
	var expected := {"trait_social": "shop_catnip_cafe", "trait_neat": "shop_grooming",
		"trait_foodie": MEAL, "trait_lucky": FLOWERS, "trait_chill": BENCH}
	for trait_id in expected:
		a.resident.trait_id = trait_id
		_check(a._plan_visit() and a.life_snapshot().target_id == expected[trait_id], trait_id)
		a.stop_visit()
	a._previous_kind = BENCH
	_check(a._plan_visit() and a.life_snapshot().target_id != BENCH, "avoid consecutive benches")
	a.stop_visit()
	_check(a._plan_visit(), "bench route")
	for i in 500:
		a._process(0.2)
		if a.life_snapshot().activity == "sun":
			break
	_check(a.life_snapshot().activity == "sun", "arrived at bench")
	TimeWeatherManager.current_weather = "rainy"
	a._process(0.1)
	_check(a.life_snapshot().target_id == "" and not a.life_snapshot().speaking, "rain cancels sun")
	_check(not a.visit_site(FLOWERS) and a._plan_visit() and a._planned == "shelter", "rain shelter")
	a.stop_visit()
	TimeWeatherManager.current_phase_id = "night"
	_check(a._plan_visit() and a._planned == "rest", "rainy night")
	a.stop_visit()
	TimeWeatherManager.current_phase_id = "afternoon"
	TimeWeatherManager.current_weather = "sunny"
	a.resident.stamina = 10
	_check(a._plan_visit() and a._planned == "rest", "tired")
	a.stop_visit()
	a.resident.stamina = 100
	_check(b.visit_site(MEAL), "guest before assignment")
	_check(ResidentManager.assign_instance(MEAL, a.resident.uid), "assign")
	_check(b.life_snapshot().target_id == "" and a.life_snapshot().target_id == MEAL, "staff replaces guest")
	a.stop_visit()
	_check(not b.visit_site(MEAL) and a._plan_visit() and a._planned == "work", "work seat")
	for i in 500:
		a._process(0.2)
		if a.life_snapshot().activity == "work":
			break
	_check(a.life_snapshot().activity == "work", "arrived at work")
	ResidentManager.unassign_instance(a.resident.uid)
	a._process(0.1)
	_check(not GameManager.visit_slots.has(MEAL), "recall")


func _interruptions() -> void:
	_check(a.visit_site(BENCH), "reserve before move")
	GameManager.get_placement(BENCH).cell += Vector2i.ONE
	a._process(0.1)
	_check(not GameManager.visit_slots.has(BENCH), "moved")
	_check(a.visit_site(FLOWERS), "reserve before remove")
	GameManager.remove_building(FLOWERS, Vector2i(17, 20))
	a._process(0.1)
	_check(a.life_snapshot().target_id == "", "removed")
	_check(a.visit_site(MEAL), "reserve before road change")
	town._astar.set_point_solid(a._current_cell, true)
	a.refresh_roads(town._road_list)
	_check(a.life_snapshot().target_id == "" and not town._astar.is_point_solid(a._current_cell), "reroute")
	town._setup_astar()
	a.visit_landmark(Vector2i(22, 21), "去看喷泉")
	_check(a.life_snapshot().speaking and a.life_snapshot().target_id == "", "outing")
	var buildings := GameManager.placed_buildings.duplicate()
	GameManager.placed_buildings.clear()
	TimeWeatherManager.current_phase_id = "night"
	a._pick_next_destination()
	_check(a.life_snapshot().activity == "rest" and a.life_snapshot().target_id == "", "nap without buildings")
	TimeWeatherManager.current_phase_id = "morning"
	GameManager.placed_buildings.assign(buildings)
	var empty: Array[Vector2i] = []
	a.refresh_roads(empty)
	a._pick_next_destination()
	_check(a._path.is_empty() and a._wait_timer > 0, "no roads")
	town._setup_astar()
	_check(a.visit_site(MEAL), "reserve before hot reload")
	var previous = a
	ResidentManager.apply_dict(ResidentManager.to_dict())
	town._schedule_neighbors(0.5)
	a = town._animal_agents[0]
	b = town._animal_agents[1]
	_check(previous.is_queued_for_deletion() and a.resident == ResidentManager.resident_instances[0]
		and GameManager.visit_slots.is_empty(), "reload with same UIDs")


func _balance() -> Array:
	return [EconomyManager.coins, EconomyManager.fish, EconomyManager.fame, InventoryManager.to_dict(),
		ResidentManager.to_dict(), QuestManager.to_dict(), SaveManager.story].duplicate(true)


func _week() -> void:
	# 只推进真实居民和调度器。停用经营时钟，隔离原有补货、工资和体力变化。
	var before := _balance()
	var greetings := 0
	var activities := {}
	seed(7852)
	for day in 7:
		TimeWeatherManager.day_number = day + 1
		TimeWeatherManager.current_weather = ["sunny", "rainy", "sakura"][day % 3]
		for tick in int(TimeWeatherManager.DAY_DURATION_SEC * 4):
			TimeWeatherManager.day_elapsed_sec = tick * 0.25
			TimeWeatherManager.current_phase_id = TimeWeatherManager._resolve_phase_id(tick * 0.25)
			town._schedule_neighbors(0.25)
			for agent in town._animal_agents:
				agent._process(0.25)
				var state: Dictionary = agent.life_snapshot()
				activities[state.activity] = true
				if state.activity == "greet" and state.elapsed == 0.25 and agent._leads:
					greetings += 1
				if TimeWeatherManager.current_weather == "rainy" and state.activity in ["sun", "butterfly"]:
					_check(false, "outdoor activity in rain")
		_check(before == _balance(), "no autonomous rewards day %d" % (day + 1))
	print("RESIDENT_WEEK seconds=8400 greetings=", greetings, " states=", activities.keys())
	_check(greetings > 0 and activities.has("rest") and activities.has("shelter"), "natural meetings and daily routine")
