extends Node2D

## 2.5D 猫咪生活小镇主场景（等距建造、Y-Sort 建筑、AStarGrid2D 小猫逛街、小游戏桥接）

const BUILDING_SCRIPT := preload("res://world/town_building.gd")
const PROP_SCRIPT := preload("res://world/town_prop.gd")
const ANIMAL_SCENE := preload("res://world/agents/animal_agent.tscn")

@onready var _ground: Node2D = $IsoGround
@onready var _ysort_objects: Node2D = $YSortObjects
@onready var _camera: Camera2D = $TownCamera
@onready var _top_hbox: HBoxContainer = $HUD/TopBar/HBox
@onready var _resource_label: Label = $HUD/TopBar/HBox/ResourceLabel
@onready var _toast_label: Label = $HUD/ToastLabel
@onready var _build_vbox: VBoxContainer = $HUD/BottomBar/VBox
@onready var _build_grid: GridContainer = $HUD/BottomBar/VBox/BuildGrid
@onready var _minigame_layer: CanvasLayer = $MinigameLayer

var _astar := AStarGrid2D.new()
var _road_list: Array[Vector2i] = []
var _occupied_cells: Dictionary = {} # Vector2i -> building_node
var _building_nodes: Dictionary = {} # building_id -> Array[Node2D]
var _pending_build_id: String = ""
var _toast_timer: float = 0.0


func _ready() -> void:
	_setup_astar()
	_setup_hud_buttons()
	_connect_signals()

	# 聚焦到小镇中央
	_camera.position = IsoGrid.grid_to_world(Vector2i(6, 6))

	# 优先读取本地存档，否则初始化完整开场小镇（3家核心店 + 钓鱼码头 + 猫爬架）
	var loaded := SaveManager.load_game()
	if SaveManager.apply_loaded_data(loaded) and not loaded.get("buildings", []).is_empty():
		for b_entry in loaded["buildings"]:
			var bid: String = str(b_entry.get("building_id", ""))
			if GameManager.building_catalog.has(bid):
				var cell := Vector2i(int(b_entry.get("x", 4)), int(b_entry.get("y", 4)))
				var lv := int(b_entry.get("level", GameManager.get_shop_level(bid)))
				_place_building_internal(bid, cell, true, lv)
		_ensure_starter_spots_present()
		SaveManager.save_game()
		GameManager.show_toast("欢迎回到猫咪生活小镇！3 家店铺与码头已就位，直接点击开玩~")
	else:
		_ensure_starter_spots_present()
		SaveManager.save_game()
		GameManager.show_toast("欢迎来到猫咪生活小镇！直接点击 3 家店铺或钓鱼码头开玩~")

	# 生成常驻小猫与小镇街景装饰（喷泉/断桥/小树/路灯/长椅）
	_spawn_ambient_props()
	for species in ResidentManager.residents:
		_spawn_cat_agent(species)

	_refresh_resource_hud(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false

	# 建造模式实时显示网格预览
	if _pending_build_id != "" and not MiniGameBridge.is_in_minigame:
		var hovered_cell := IsoGrid.world_to_grid(get_global_mouse_position())
		var b_data: BuildingData = GameManager.building_catalog[_pending_build_id]
		var cells := _get_footprint_cells(hovered_cell, b_data.footprint)
		_ground.set_build_preview(cells, _can_place_building(b_data, hovered_cell))


func _setup_astar() -> void:
	_astar.region = Rect2i(0, 0, _ground.MAP_SIZE, _ground.MAP_SIZE)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.update()
	_road_list.clear()
	for x in range(_ground.MAP_SIZE):
		for y in range(_ground.MAP_SIZE):
			var c := Vector2i(x, y)
			# 中央 (6, 6) 留给鱼形喷泉，其余十字广场与道路均可通行
			if _ground.is_road(c) and c != Vector2i(6, 6):
				_road_list.append(c)
			else:
				_astar.set_point_solid(c, true)


func _spawn_ambient_props() -> void:
	# 1. 中央广场鱼形喷泉
	var fountain := PROP_SCRIPT.new()
	fountain.setup("prop_fish_fountain", IsoGrid.grid_to_world(Vector2i(6, 6)), 0.36, 22.0, 44.0, true)
	_ysort_objects.add_child(fountain)

	# 2. 东侧断桥预告（未来狗狗公园区入口）
	var bridge := PROP_SCRIPT.new()
	bridge.setup("prop_broken_bridge", IsoGrid.grid_to_world(Vector2i(_ground.MAP_SIZE, 6)) + Vector2(12, 8), 0.44, 24.0, 40.0, false)
	_ysort_objects.add_child(bridge)

	# 3. 周边草坪绘本小树与花丛（放在外圈避免占用中心可建造空地）
	var tree_cells: Array[Vector2i] = [
		Vector2i(0, 1), Vector2i(2, 1), Vector2i(11, 1), Vector2i(12, 3),
		Vector2i(0, 10), Vector2i(12, 10), Vector2i(1, 5), Vector2i(12, 8),
	]
	for tc in tree_cells:
		if not _occupied_cells.has(tc):
			var tree := PROP_SCRIPT.new()
			tree.setup("prop_tree_bush", IsoGrid.grid_to_world(tc), 0.36, 16.0, 32.0, true)
			_ysort_objects.add_child(tree)

	# 4. 沿街复古暖光街灯
	var lamp_cells: Array[Vector2i] = [
		Vector2i(3, 5), Vector2i(10, 5), Vector2i(5, 10), Vector2i(9, 8),
	]
	for lc in lamp_cells:
		if not _occupied_cells.has(lc):
			var lamp := PROP_SCRIPT.new()
			lamp.setup("prop_street_lamp", IsoGrid.grid_to_world(lc), 0.30, 14.0, 18.0, true)
			_ysort_objects.add_child(lamp)

	# 5. 街角暖木长椅与纸箱
	var bench_cells: Array[Vector2i] = [Vector2i(8, 10), Vector2i(3, 8)]
	for bc in bench_cells:
		if not _occupied_cells.has(bc):
			var bench := PROP_SCRIPT.new()
			bench.setup("prop_cardboard_bench", IsoGrid.grid_to_world(bc), 0.32, 16.0, 30.0, true)
			_ysort_objects.add_child(bench)


func _setup_hud_buttons() -> void:
	for bid in ["shop_cat_meal", "shop_grooming", "shop_grilled_fish", "decor_cat_tree"]:
		var data: BuildingData = GameManager.building_catalog[bid]
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 74)
		btn.add_theme_font_size_override("font_size", 24)
		btn.text = "建 %s (%d)" % [data.display_name, data.build_cost]
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			_pending_build_id = bid
			GameManager.show_toast("点击草地空位放置「%s」" % data.display_name)
		)
		_build_grid.add_child(btn)

	var cancel_btn := Button.new()
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.custom_minimum_size = Vector2(0, 56)
	cancel_btn.add_theme_font_size_override("font_size", 22)
	cancel_btn.text = "取消建造"
	cancel_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_cancel_build_mode()
	)
	_build_vbox.add_child(cancel_btn)

	# 顶部栏快捷音频开关，方便随时试听或静音
	var audio_btn := Button.new()
	audio_btn.custom_minimum_size = Vector2(146, 68)
	audio_btn.add_theme_font_size_override("font_size", 24)
	audio_btn.text = "声音: 开"
	audio_btn.pressed.connect(func() -> void:
		var enabled := AudioManager.toggle_mute()
		audio_btn.text = "声音: 开" if enabled else "声音: 关"
		if enabled:
			AudioManager.play_sfx("ui_click")
	)
	_top_hbox.add_child(audio_btn)


func _connect_signals() -> void:
	_camera.world_tapped.connect(_on_world_tapped)
	EconomyManager.resources_changed.connect(_refresh_resource_hud)
	ResidentManager.resident_added.connect(_on_resident_added)
	GameManager.toast_requested.connect(_show_toast)
	GameManager.fever_updated.connect(_on_fever_updated)
	GameManager.shop_level_changed.connect(_on_shop_level_changed)
	MiniGameBridge.minigame_requested.connect(_on_minigame_requested)


func _on_world_tapped(world_pos: Vector2) -> void:
	var cell := IsoGrid.world_to_grid(world_pos)
	if _pending_build_id != "":
		var b_data: BuildingData = GameManager.building_catalog[_pending_build_id]
		if not _can_place_building(b_data, cell):
			GameManager.show_toast("这里不能建造（需放在空闲草地上）")
			return
		if not EconomyManager.spend_coins(b_data.build_cost):
			GameManager.show_toast("小鱼干不足！点进已有店铺赚一点吧~")
			return
		_place_building_internal(_pending_build_id, cell, false, GameManager.get_shop_level(_pending_build_id))
		AudioManager.play_sfx("build_place", -1.0, 0.03)
		EconomyManager.add_fame(15)
		SaveManager.save_game()
		GameManager.show_toast("建成了「%s」！" % b_data.display_name)
		_cancel_build_mode()
		return

	# 非建造模式：检查是否点中建筑
	if _occupied_cells.has(cell):
		var b_node: Node2D = _occupied_cells[cell]
		b_node.play_tap_bounce()
		_interact_with_building(b_node)


func _interact_with_building(b_node: Node2D) -> void:
	var b_data: BuildingData = b_node.data
	if b_data.building_id == "producer_pier":
		AudioManager.play_sfx("coin_earn", -2.0, 0.06)
		EconomyManager.add_fish(3)
		SaveManager.save_game()
		GameManager.show_toast("从钓鱼码头收获 +3 条新鲜鱼！")
		return
	if b_data.minigame_scene_path != "":
		AudioManager.play_sfx("ui_click")
		var ctx := MiniGameContext.new()
		ctx.building_id = b_data.building_id
		ctx.building_name = b_data.display_name
		ctx.building_level = b_node.level
		ctx.available_fish = EconomyManager.fish
		MiniGameBridge.launch_minigame(ctx)
		return
	AudioManager.play_sfx("cat_happy", -3.0, 0.08)
	GameManager.show_toast("小猫们很喜欢「%s」~" % b_data.display_name)


func _on_minigame_requested(ctx: MiniGameContext) -> void:
	var b_data: BuildingData = GameManager.building_catalog.get(ctx.building_id)
	if b_data == null or b_data.minigame_scene_path == "":
		return
	var packed: PackedScene = load(b_data.minigame_scene_path)
	if packed == null:
		return
	var inst := packed.instantiate()
	_minigame_layer.add_child(inst)
	if inst.has_method("start_with_context"):
		inst.start_with_context(ctx)


func _ensure_starter_spots_present() -> void:
	var defaults: Array[Dictionary] = [
		{"id": "producer_pier", "cell": Vector2i(3, 12)},
		{"id": "shop_cat_meal", "cell": Vector2i(4, 4)},
		{"id": "shop_grooming", "cell": Vector2i(8, 4)},
		{"id": "shop_grilled_fish", "cell": Vector2i(4, 8)},
		{"id": "decor_cat_tree", "cell": Vector2i(8, 8)},
	]
	for item in defaults:
		var bid: String = item["id"]
		if _building_nodes.has(bid) and not _building_nodes[bid].is_empty():
			continue
		var cell: Vector2i = item["cell"]
		var b_data: BuildingData = GameManager.building_catalog[bid]
		if _can_place_building(b_data, cell):
			_place_building_internal(bid, cell, true, GameManager.get_shop_level(bid))


func _place_building_internal(building_id: String, origin_cell: Vector2i, is_free_init: bool, b_level: int = 1) -> void:
	var b_data: BuildingData = GameManager.building_catalog[building_id]
	var b_node: Node2D = BUILDING_SCRIPT.new()
	b_node.setup(b_data, origin_cell, b_level)
	_ysort_objects.add_child(b_node)
	for c in b_node.get_occupied_cells():
		_occupied_cells[c] = b_node
	if not _building_nodes.has(building_id):
		_building_nodes[building_id] = []
	_building_nodes[building_id].append(b_node)
	GameManager.register_building(building_id, origin_cell, b_level)
	if not is_free_init:
		b_node.play_tap_bounce()


func _can_place_building(b_data: BuildingData, origin_cell: Vector2i) -> bool:
	var cells := _get_footprint_cells(origin_cell, b_data.footprint)
	for c in cells:
		if not _ground.is_inside_map(c):
			return false
		if _occupied_cells.has(c) or _ground.is_road(c):
			return false
		if b_data.building_id != "producer_pier" and _ground.is_water(c):
			return false
	return true


func _get_footprint_cells(origin: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dx in range(size.x):
		for dy in range(size.y):
			out.append(origin + Vector2i(dx, dy))
	return out


func _spawn_cat_agent(species: SpeciesData) -> void:
	if _road_list.is_empty():
		return
	var cat := ANIMAL_SCENE.instantiate()
	var start_cell: Vector2i = _road_list[randi() % _road_list.size()]
	cat.setup(species, _astar, _road_list, start_cell)
	_ysort_objects.add_child(cat)


func _on_resident_added(species: SpeciesData) -> void:
	_spawn_cat_agent(species)
	_refresh_resource_hud(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)


func _on_fever_updated(building_id: String, remaining_sec: float) -> void:
	if not _building_nodes.has(building_id):
		return
	for b_node in _building_nodes[building_id]:
		b_node.set_fever(remaining_sec > 0.0)


func _on_shop_level_changed(building_id: String, new_level: int) -> void:
	if not _building_nodes.has(building_id):
		return
	for b_node in _building_nodes[building_id]:
		b_node.set_level(new_level)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		SaveManager.save_game()


func _cancel_build_mode() -> void:
	_pending_build_id = ""
	_ground.clear_build_preview()


func _refresh_resource_hud(coins: int, fish: int, fame: int) -> void:
	_resource_label.text = "小鱼干: %d   |   鲜鱼: %d\n繁荣度: %d   |   猫咪居民: %d" % [
		coins, fish, fame, ResidentManager.residents.size()
	]


func _show_toast(message: String) -> void:
	_toast_label.text = message
	_toast_label.visible = true
	_toast_timer = 3.2
