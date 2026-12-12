extends Node

## 运行 py tests/run_ci.py --scene map_regression.tscn。
## 隔离副本中使用真实渲染器时，追加 -- --map-benchmark 记录帧间隔。
const TOWN := preload("res://world/town_world.tscn")
const PLAZA := Vector2i(22, 21)
const TREE := "decor_cat_tree"
const MEAL := "shop_cat_meal"
const BLOCKED := [
	Rect2i(22, 22, 2, 2), Rect2i(22, 9, 2, 2), Rect2i(22, 1, 2, 2),
]

var town: Node2D
var checks := 0
var failures := 0
var ground_draws := 0
var preview_draws := 0


func _ready() -> void:
	var project := str(ProjectSettings.get_setting("application/config/name"))
	if (
		not project.begins_with("CatLifeSaveTest_")
		or OS.get_user_data_dir().get_file() != project
		or ProjectSettings.get_setting("application/config/use_custom_user_dir", false)
	):
		push_error("Refusing to run map regression outside an isolated CatLifeSaveTest_ copy")
		get_tree().quit(2)
		return
	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(false)
	SaveManager.select_slot(3)
	if not SaveManager.reset_save():
		push_error("Cannot initialize isolated map slot")
		get_tree().quit(2)
		return
	SaveManager.story["intro"] = "done"
	await _load_town()
	if "--map-benchmark" in OS.get_cmdline_user_args():
		await _benchmark()
	else:
		# 隔离被动收益与随机活动，以便逐笔验证扣款。
		GameManager.set_process(false)
		EventManager.set_process(false)
		TimeWeatherManager.paused = true
		var original_meshes := _terrain_meshes()
		_check(not original_meshes.is_empty(), "static terrain chunks exist")
		await _hit_tests()
		await _construction()
		await _unlock_routes()
		_check(_terrain_meshes() == original_meshes, "reused meshes after drag and unlock")
		await _reload()
	town.queue_free()
	await _frames(4)
	if failures == 0:
		print("MAP_REGRESSION_OK ", checks, " checks")
	get_tree().quit(0 if failures == 0 else 1)


func _terrain_meshes() -> Array[RID]:
	var meshes: Array[RID] = []
	for child in town._ground.get_node("Terrain").get_children():
		if child is MeshInstance2D and child.mesh != null:
			meshes.append(child.mesh.get_rid())
	return meshes


func _load_town() -> void:
	town = TOWN.instantiate()
	add_child(town)
	town._ground.draw.connect(func() -> void: ground_draws += 1)
	town._ground._preview.draw.connect(func() -> void: preview_draws += 1)
	await _frames(5)
	_check(town.is_town_idle() and not SaveManager.write_blocked, "town is interactive")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _world(cell: Vector2i) -> Vector2:
	return IsoGrid.grid_to_world_elev(cell, TownMapLayout.get_elevation(cell))


func _screen(cell: Vector2i) -> Vector2:
	return town.get_canvas_transform() * _world(cell)


func _touch(pos: Vector2, down: bool, finger := 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = pos
	event.pressed = down
	get_viewport().push_input(event, true)


func _drag(pos: Vector2, finger := 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = pos
	get_viewport().push_input(event, true)


func _tap(pos: Vector2) -> void:
	_touch(pos, true)
	_touch(pos, false)


func _hit_tests() -> void:
	var camera: Camera2D = town._camera
	var initial_zoom := camera.zoom.x
	for zoom in [0.28, 0.88, 1.65]:
		camera.set_target_zoom_immediate(zoom)
		await _frames()
		var view := town.get_canvas_transform()
		for cell in [Vector2i(15, 19), Vector2i(22, 15), Vector2i(16, 14), Vector2i(22, 7), Vector2i(18, 3), Vector2i(35, 22)]:
			_check(IsoGrid.world_to_grid_smart(view.affine_inverse() * _screen(cell)) == cell, "pick %s at %.2f" % [cell, zoom])
		for id in ["producer_pier", MEAL, "shop_grooming", "shop_grilled_fish"]:
			var node: Node2D = town._instances[id]
			var art: Sprite2D = node._sprite
			var image := art.texture.get_image()
			if image.is_compressed():
				_check(image.decompress() == OK, "read alpha " + id)
			var samples := 0
			var missed := 0
			var false_hits := 0
			for x in range(0, image.get_width(), 6):
				for y in range(0, image.get_height(), 6):
					var alpha := image.get_pixel(x, y).a
					var point := art.to_global(art.get_rect().position + Vector2(x + 0.5, y + 0.5))
					var picked := view.affine_inverse() * (view * point)
					if alpha >= 0.6:
						samples += 1
						if town._building_at(picked) != node:
							missed += 1
					elif alpha == 0 and node.contains_art(picked):
						false_hits += 1
			_check(samples > 0 and missed == 0 and false_hits == 0, "%s %.2f alpha misses %d, false hits %d" % [id, zoom, missed, false_hits])
	var front: Node2D = town._instances.shop_grooming
	var old := front.position
	front.position = town._instances[MEAL].position + Vector2(0, 25)
	_check(town._building_at(front.position + Vector2(0, -100)) == front, "overlap chooses foreground")
	front.position = old
	camera.set_target_zoom_immediate(initial_zoom)
	await _frames()
	var pos := _screen(town._instances[MEAL].grid_origin)
	_touch(pos, true)
	_drag(pos + Vector2(70, 0))
	_drag(pos)
	_touch(pos, false)
	_check(town.is_town_idle(), "drag returning to press point is not a tap")
	_tap(pos)
	_check(town._overlay_layer.get_child_count() == 1, "touch opens inspector")
	town.request_back()
	await _frames()


func _construction() -> void:
	var origin := Vector2i(17, 19)
	var target := Vector2i(18, 19)
	var coins := EconomyManager.coins
	var cost := GameManager.get_build_cost(TREE)
	var initial_draws := ground_draws
	town._start_build(TREE)
	_tap(_screen(origin))
	await _frames()
	_check(town._preview_pinned and town._preview_cell == origin, "tap pins preview")
	var static_draws := preview_draws
	for i in 10:
		town._on_world_tapped(_world(origin))
		await _frames(1)
	_check(preview_draws == static_draws, "stationary preview is cached")
	_touch(_screen(origin), true)
	_drag(_screen(target))
	_touch(_screen(target), false)
	await _frames()
	_check(town._preview_cell == target and town._ground.preview_cells == [target], "drag moves ghost")
	var pinch := _screen(target)
	var zoom: float = town._camera._target_zoom
	_touch(pinch, true)
	_touch(pinch + Vector2(100, 0), true, 1)
	_drag(pinch + Vector2(125, 0), 1)
	_touch(pinch + Vector2(125, 0), false, 1)
	_touch(pinch, false)
	_check(town._camera._target_zoom > zoom and town._preview_cell == target, "pinch preserves preview")
	town.request_back()
	_check(EconomyManager.coins == coins and town._ground.preview_cells.is_empty(), "cancel costs nothing")
	town._start_build(TREE)
	town._on_world_tapped(_world(PLAZA))
	town._confirm_placement()
	_check(EconomyManager.coins == coins and town._placement_confirm.disabled, "blocked tile")
	EconomyManager.coins = cost - 1
	town._on_world_tapped(_world(target))
	town._confirm_placement()
	_check(EconomyManager.coins == cost - 1 and town._placement_confirm.disabled, "insufficient coins")
	EconomyManager.add_coins(coins - EconomyManager.coins)
	_check(not town._placement_confirm.disabled, "funds refresh same tile")
	town._placement_confirm.pressed.emit()
	town._confirm_placement()
	_check(EconomyManager.coins == coins - cost and town._occupied_cells.has(target), "confirm once")
	var tree: Node2D = town._occupied_cells[target]
	town._on_edit_toggle_pressed()
	town._select_building_for_edit(tree)
	town._on_move_selected_pressed()
	town._on_world_tapped(_world(origin))
	town.request_back()
	_check(tree.grid_origin == target and town._occupied_cells[target] == tree, "move cancel")
	town._select_building_for_edit(tree)
	town._on_move_selected_pressed()
	town._on_world_tapped(_world(origin))
	town._confirm_placement()
	_check(tree.grid_origin == origin and not town._occupied_cells.has(target), "move commit")
	town._select_building_for_edit(tree)
	town._on_demolish_selected_pressed()
	await _frames()
	_check(town._overlay_layer.get_child_count() == 1, "demolition confirmation")
	town.request_back()
	await _frames()
	_check(town._occupied_cells.get(origin) == tree and EconomyManager.coins == coins - cost, "demolition cancel")
	town._on_demolish_selected_pressed()
	await _frames()
	var buttons: Array = town._overlay_layer.get_child(0).find_children("*", "Button", true, false)
	buttons.back().pressed.emit()
	buttons.back().pressed.emit()
	await _frames()
	_check(not town._occupied_cells.has(origin) and EconomyManager.coins == coins - cost + floori(cost * 0.5), "refund once")
	town._exit_edit_mode(false)
	_check(ground_draws == initial_draws, "no full redraw during placement")


func _routes() -> void:
	for id in town._ground._fog_by_district:
		var fog: Node2D = town._ground._fog_by_district[id]
		_check(fog.visible != GameManager.unlocked_districts.has(id), "fog state " + str(id))
	var unreachable := 0
	var roads := 0
	var wrong_solids := 0
	for x in TownMapLayout.WORLD_SIZE:
		for y in TownMapLayout.WORLD_SIZE:
			var cell := Vector2i(x, y)
			var expected := bool(TownMapLayout.get_cell_info(cell).is_road) and TownMapLayout.is_cell_unlocked(cell, GameManager.unlocked_districts)
			for obstacle in BLOCKED:
				if obstacle.has_point(cell):
					expected = false
			if town._astar.is_point_solid(cell) == expected:
				wrong_solids += 1
			if expected:
				roads += 1
				if town._astar.get_id_path(PLAZA, cell).is_empty() or town._astar.get_id_path(cell, PLAZA).is_empty():
					unreachable += 1
	_check(wrong_solids == 0 and roads == town._road_list.size(), "road solids disagree on %d tiles" % wrong_solids)
	_check(unreachable == 0, "%d unreachable road tiles" % unreachable)
	print("MAP_ROUTES roads=", roads, " wrong_solids=", wrong_solids, " unreachable=", unreachable)


func _unlock_routes() -> void:
	_routes()
	var residents := ResidentManager.residents.size()
	EconomyManager.fame = 30
	EconomyManager.coins = 350
	town._on_district_unlock_requested("dog_park", 0, 0)
	town._on_confirm_repair_bridge()
	_check(EconomyManager.coins == 350 and not PackLoader.is_district_unlocked("dog_park"), "real level gate")
	EconomyManager.fame = 80
	EconomyManager.coins = 349
	town._on_confirm_repair_bridge()
	_check(EconomyManager.coins == 349 and not PackLoader.is_district_unlocked("dog_park"), "one coin short")
	EconomyManager.coins = 350
	var locked := Vector2i(36, 20)
	town._start_build(TREE)
	town._on_world_tapped(_world(locked))
	_check(not town._ground.preview_valid, "locked placement")
	town._on_confirm_repair_bridge()
	town._on_confirm_repair_bridge()
	_check(EconomyManager.coins == 0 and ResidentManager.residents.size() == residents + 1, "one unlock, one resident")
	EconomyManager.add_coins(10000)
	_check(town._ground.preview_valid, "same tile becomes available")
	town._start_build("producer_garden")
	town._on_world_tapped(_world(locked))
	_check(town._ground.preview_cells.size() == 4, "same tile changed footprint")
	town.request_back()
	_routes()
	EconomyManager.fame = 1400
	for id in ["north_terrace", "capybara_onsen", "south_lighthouse", "sakura_shrine"]:
		town._on_district_unlock_requested(id, 0, 0)
		_check(GameManager.unlocked_districts.has(id), "unlocked " + id)
		_routes()
	await _frames()
	_check(SaveManager.save_game(), "save unlocked map")


func _reload() -> void:
	town.queue_free()
	await _frames()
	SaveManager.reset_all_state()
	await _load_town()
	_check(GameManager.unlocked_districts.size() == TownMapLayout.STAGE_DEFS.size(), "restore districts")
	_check(town._instances.has("producer_supply_dock"), "restore port")
	_routes()


func _benchmark() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "map benchmark requires actual rendering")
		return
	print("MAP_DEVICE ", RenderingServer.get_video_adapter_name(), " window=", get_window().size, " zoom=", town._camera.zoom)
	await _frames(30)
	for round_index in 3:
		await _sample("town%d" % round_index)
	town._start_build(TREE)
	town._on_world_tapped(_world(Vector2i(18, 19)))
	await _sample("still")
	await _sample("drag")
	town._cancel_build_mode()
	town._camera.set_target_zoom_immediate(0.28)
	await _sample("far")
	town._camera.set_target_zoom_immediate(1.65)
	await _sample("near")

	# 放在采样末尾，避免 10 秒静置期间触发的随机访客干扰前后对照。
	town._camera.set_target_zoom_immediate(1.0)
	town._start_build(TREE)
	town._on_world_tapped(_world(Vector2i(18, 19)))
	await _frames(8)
	var initial_ground := ground_draws
	var initial_preview := preview_draws
	var start := Time.get_ticks_msec()
	var count := 0
	while Time.get_ticks_msec() - start < 10000:
		await RenderingServer.frame_post_draw
		count += 1
	print("MAP_STILL 10s frames=%d ground=%d preview=%d" % [count, ground_draws - initial_ground, preview_draws - initial_preview])
	_check(town._preview_pinned and ground_draws == initial_ground and preview_draws == initial_preview, "ten seconds of cached preview")


func _sample(mode: String) -> void:
	await _frames(8)
	var elapsed: Array[float] = []
	await RenderingServer.frame_post_draw
	var terrain := ground_draws
	var preview := preview_draws
	var previous := Time.get_ticks_usec()
	for i in 90:
		if mode == "drag":
			town._on_world_tapped(_world(Vector2i(15 + i % 6, 19)))
		await RenderingServer.frame_post_draw
		var current := Time.get_ticks_usec()
		elapsed.append((current - previous) * 0.001)
		previous = current
	elapsed.sort()
	print("MAP_PERF %s n=90 median=%.2f p95=%.2f max=%.2f ms calls=%d ground=%d preview=%d" % [
		mode, (elapsed[44] + elapsed[45]) * 0.5, elapsed[85], elapsed.back(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		ground_draws - terrain, preview_draws - preview])
	_check(ground_draws == terrain, "unexpected terrain redraw in " + mode)
	if mode == "drag":
		_check(preview_draws - preview == elapsed.size(), "drag updates only the ghost every tile")
	elif mode == "still":
		_check(preview_draws == preview, "static preview does not redraw")
