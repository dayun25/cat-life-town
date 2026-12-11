extends Node2D

## 2.5D 猫咪生活小镇主场景（等距建造、Y-Sort 建筑、AStarGrid2D 小猫逛街、小游戏桥接）

const BUILDING_SCRIPT := preload("res://world/town_building.gd")
const ANIMAL_SCENE := preload("res://world/agents/animal_agent.tscn")

@onready var _ground: Node2D = $IsoGround
@onready var _ysort_objects: Node2D = $YSortObjects
@onready var _camera: Camera2D = $TownCamera
@onready var _resource_label: Label = $HUD/TopBar/HBox/ResourceLabel
@onready var _toast_label: Label = $HUD/ToastLabel
@onready var _build_bar: HBoxContainer = $HUD/BottomBar/HBox
@onready var _minigame_layer: CanvasLayer = $MinigameLayer

var _astar := AStarGrid2D.new()
var _road_list: Array[Vector2i] = []
var _occupied_cells: Dictionary = {} # Vector2i -> building_node
var _building_nodes: Dictionary = {} # building_id -> Array[Node2D]
var _pending_build_id: String = ""
var _toast_timer: float = 0.0
var _cancel_build_btn: Button
var _bridge_hud_btn: Button
var _pack_build_buttons: Dictionary = {} # building_id -> Button
var _bridge_landmark: Node2D
var _bridge_sprite: Sprite2D
var _bridge_badge: Label
var _bridge_popup: PanelContainer


func _ready() -> void:
	_setup_astar()
	_setup_hud_buttons()
	_connect_signals()

	# 聚焦到小镇中央
	_camera.position = IsoGrid.grid_to_world(Vector2i(6, 6))

	# 优先读取本地存档，并在还原前先同步已解锁的扩展包目录
	var loaded := SaveManager.load_game()
	if loaded.has("unlocked_districts"):
		PackLoader.sync_unlocked_districts(loaded.get("unlocked_districts", []))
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

	PackLoader.sync_unlocked_packs()
	_setup_bridge_landmark()
	_refresh_pack_hud_controls()

	# 生成常驻动物（含跨区串门好友）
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
			if _ground.is_road(c):
				_road_list.append(c)
			else:
				_astar.set_point_solid(c, true)


func _setup_hud_buttons() -> void:
	for bid in ["shop_cat_meal", "shop_grooming", "shop_grilled_fish", "decor_cat_tree"]:
		var data: BuildingData = GameManager.building_catalog[bid]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(210, 56)
		btn.text = "建 %s (%d)" % [data.display_name, data.build_cost]
		btn.pressed.connect(func() -> void:
			_pending_build_id = bid
			GameManager.show_toast("点击草地空位放置「%s」" % data.display_name)
		)
		_build_bar.add_child(btn)

	_bridge_hud_btn = Button.new()
	_bridge_hud_btn.custom_minimum_size = Vector2(180, 56)
	_bridge_hud_btn.text = "修断桥(狗狗区)"
	_bridge_hud_btn.pressed.connect(_on_bridge_hud_btn_pressed)
	_build_bar.add_child(_bridge_hud_btn)

	_cancel_build_btn = Button.new()
	_cancel_build_btn.custom_minimum_size = Vector2(130, 56)
	_cancel_build_btn.text = "取消建造"
	_cancel_build_btn.pressed.connect(_cancel_build_mode)
	_build_bar.add_child(_cancel_build_btn)


func _connect_signals() -> void:
	_camera.world_tapped.connect(_on_world_tapped)
	EconomyManager.resources_changed.connect(_refresh_resource_hud)
	ResidentManager.resident_added.connect(_on_resident_added)
	GameManager.toast_requested.connect(_show_toast)
	GameManager.fever_updated.connect(_on_fever_updated)
	GameManager.shop_level_changed.connect(_on_shop_level_changed)
	MiniGameBridge.minigame_requested.connect(_on_minigame_requested)
	PackLoader.pack_unlocked.connect(_on_pack_unlocked)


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
		return

	# 检查是否点中东侧断桥区域（通往汪汪公园区扩展包入口）
	if cell.x >= 13 and cell.y >= 5 and cell.y <= 7:
		_on_east_bridge_tapped()


func _interact_with_building(b_node: Node2D) -> void:
	var b_data: BuildingData = b_node.data
	if b_data.building_id == "producer_pier":
		EconomyManager.add_fish(3)
		SaveManager.save_game()
		GameManager.show_toast("从钓鱼码头收获 +3 条新鲜鱼！")
		return
	if b_data.minigame_scene_path != "":
		var ctx := MiniGameContext.new()
		ctx.building_id = b_data.building_id
		ctx.building_name = b_data.display_name
		ctx.building_level = b_node.level
		ctx.available_fish = EconomyManager.fish
		MiniGameBridge.launch_minigame(ctx)
		return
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
	_resource_label.text = "小鱼干: %d   |   鲜鱼: %d   |   繁荣度: %d   |   猫咪居民: %d" % [
		coins, fish, fame, ResidentManager.residents.size()
	]


func _show_toast(message: String) -> void:
	_toast_label.text = message
	_toast_label.visible = true
	_toast_timer = 3.2


func _setup_bridge_landmark() -> void:
	if _bridge_landmark != null:
		_update_bridge_visual()
		return
	_bridge_landmark = Node2D.new()
	_bridge_landmark.name = "EastBridgeLandmark"
	_bridge_landmark.position = IsoGrid.grid_to_world(Vector2i(_ground.MAP_SIZE, 6))
	_ysort_objects.add_child(_bridge_landmark)

	_bridge_sprite = Sprite2D.new()
	_bridge_sprite.position = Vector2(0.0, -14.0)
	_bridge_sprite.scale = Vector2(0.66, 0.66)
	_bridge_sprite.visible = false
	_bridge_landmark.add_child(_bridge_sprite)

	_bridge_badge = Label.new()
	_bridge_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bridge_badge.position = Vector2(-130.0, -96.0)
	_bridge_badge.custom_minimum_size = Vector2(260.0, 46.0)
	_bridge_badge.add_theme_color_override("font_color", Color("#4A3525"))
	_bridge_badge.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_bridge_badge.add_theme_constant_override("outline_size", 5)
	_bridge_badge.add_theme_font_size_override("font_size", 17)
	_bridge_landmark.add_child(_bridge_badge)

	_update_bridge_visual()


func _update_bridge_visual() -> void:
	if _bridge_badge == null or _bridge_sprite == null:
		return
	var unlocked: bool = PackLoader.is_district_unlocked("dog_park")
	if unlocked:
		var bridge_tex := PackLoader.get_texture("prop_repaired_bridge")
		if bridge_tex == null and ResourceLoader.exists("res://packs/pack_dogs/assets/prop_repaired_bridge.png"):
			bridge_tex = load("res://packs/pack_dogs/assets/prop_repaired_bridge.png") as Texture2D
		if bridge_tex != null:
			_bridge_sprite.texture = bridge_tex
			_bridge_sprite.visible = true
		_bridge_badge.text = "通往汪汪公园区 ✓"
		_bridge_badge.add_theme_color_override("font_color", Color("#2D6B45"))
	else:
		_bridge_sprite.visible = false
		var cost: int = PackLoader.get_district_unlock_cost("dog_park")
		_bridge_badge.text = "东侧断桥 (点此修桥)\n解锁汪汪公园区 · %d 小鱼干" % cost
		_bridge_badge.add_theme_color_override("font_color", Color("#8C4A27"))


func _refresh_pack_hud_controls() -> void:
	var dog_unlocked: bool = PackLoader.is_district_unlocked("dog_park")
	if _bridge_hud_btn != null:
		if dog_unlocked:
			_bridge_hud_btn.text = "通往汪汪公园区 ✓"
		else:
			_bridge_hud_btn.text = "修断桥(狗狗区)"

	# 动态注入已解锁扩展包的建筑按钮（零硬编码）
	for b_data in PackLoader.get_unlocked_pack_buildings():
		if _pack_build_buttons.has(b_data.building_id):
			continue
		var bid: String = b_data.building_id
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(235, 56)
		btn.text = "建 %s (%d)" % [b_data.display_name, b_data.build_cost]
		btn.pressed.connect(func() -> void:
			_pending_build_id = bid
			GameManager.show_toast("点击草地空位放置「%s」" % b_data.display_name)
		)
		_build_bar.add_child(btn)
		if _cancel_build_btn != null:
			_build_bar.move_child(btn, _cancel_build_btn.get_index())
		_pack_build_buttons[bid] = btn


func _on_bridge_hud_btn_pressed() -> void:
	_cancel_build_mode()
	var bridge_world: Vector2 = IsoGrid.grid_to_world(Vector2i(_ground.MAP_SIZE - 1, 6))
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_camera, "position", bridge_world, 0.35)
	_on_east_bridge_tapped()


func _on_east_bridge_tapped() -> void:
	if PackLoader.is_district_unlocked("dog_park"):
		GameManager.show_toast("东侧木桥已修通！柯基和柴犬正顺着桥来猫猫主街串门啦~")
		return
	_open_bridge_repair_popup()


func _open_bridge_repair_popup() -> void:
	if _bridge_popup != null:
		_bridge_popup.visible = true
		return
	var cost: int = PackLoader.get_district_unlock_cost("dog_park")
	_bridge_popup = PanelContainer.new()
	_bridge_popup.name = "BridgeRepairPopup"
	_bridge_popup.anchors_preset = Control.PRESET_CENTER
	_bridge_popup.anchor_left = 0.5
	_bridge_popup.anchor_top = 0.5
	_bridge_popup.anchor_right = 0.5
	_bridge_popup.anchor_bottom = 0.5
	_bridge_popup.offset_left = -280.0
	_bridge_popup.offset_top = -150.0
	_bridge_popup.offset_right = 280.0
	_bridge_popup.offset_bottom = 150.0

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_bridge_popup.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "修复东侧断桥 · 开通汪汪公园区"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = "花费 %d 小鱼干修好东侧木桥：\n• 解锁【汪汪公园区】扩展包与烤骨头烧烤摊\n• 迎接第一位跨区好友「柯基」来猫猫主街串门！" % cost
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 18)
	vbox.add_child(desc)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 18)
	vbox.add_child(btn_row)

	var confirm_btn := Button.new()
	confirm_btn.custom_minimum_size = Vector2(210, 52)
	confirm_btn.text = "确认修桥 (%d 小鱼干)" % cost
	confirm_btn.pressed.connect(_on_confirm_repair_bridge)
	btn_row.add_child(confirm_btn)

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(140, 52)
	close_btn.text = "稍后再说"
	close_btn.pressed.connect(func() -> void:
		if _bridge_popup != null:
			_bridge_popup.visible = false
	)
	btn_row.add_child(close_btn)

	$HUD.add_child(_bridge_popup)


func _on_confirm_repair_bridge() -> void:
	if _bridge_popup != null:
		_bridge_popup.visible = false
	if PackLoader.unlock_dog_park():
		GameManager.show_toast("东侧断桥修好啦！「柯基」摇着尾巴来串门，底部已解锁「汪汪大骨头烧烤摊」！")
	else:
		var cost: int = PackLoader.get_district_unlock_cost("dog_park")
		GameManager.show_toast("小鱼干不足（需要 %d 小鱼干）！先进猫咪店铺玩一局赚一点吧~" % cost)


func _on_pack_unlocked(_pack_id: String) -> void:
	_update_bridge_visual()
	_refresh_pack_hud_controls()
	_refresh_resource_hud(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)
