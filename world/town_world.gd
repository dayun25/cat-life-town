extends Node2D

## 2.5D 猫咪生活小镇主场景（等距建造、Y-Sort 建筑、AStarGrid2D 小猫逛街、流浪猫救助、图鉴派驻、编辑建筑、离线收益与动物扩展包）

const BUILDING_SCRIPT := preload("res://world/town_building.gd")
const PROP_SCRIPT := preload("res://world/town_prop.gd")
const ANIMAL_SCENE := preload("res://world/agents/animal_agent.tscn")
const STRAY_CAT_SCRIPT := preload("res://world/stray_cat_agent.gd")
const ATMOSPHERE_SCRIPT := preload("res://world/atmosphere_overlay.gd")
const ROSTER_PANEL_SCRIPT := preload("res://ui/resident_roster_panel.gd")
const OFFLINE_POPUP_SCRIPT := preload("res://ui/offline_earnings_popup.gd")
const TIME_BADGE_SCRIPT := preload("res://ui/time_weather_badge.gd")
const GOAL_STRIP_SCRIPT := preload("res://ui/goal_tracker_strip.gd")
const INSPECTOR_SCRIPT := preload("res://ui/building_inspector_popup.gd")
const WAREHOUSE_SCRIPT := preload("res://ui/warehouse_panel.gd")
const QUEST_BOARD_SCRIPT := preload("res://ui/quest_board_panel.gd")
const LEDGER_PANEL_SCRIPT := preload("res://ui/daily_ledger_panel.gd")
const RECIPE_BOOK_SCRIPT := preload("res://ui/recipe_book_panel.gd")
const EVENT_BANNER_SCRIPT := preload("res://ui/event_banner.gd")
const VIP_VISITOR_SCRIPT := preload("res://world/vip_visitor_agent.gd")
const EXPAND_POPUP_SCRIPT := preload("res://ui/town_expand_popup.gd")
const REGION_SIGNPOST_SCRIPT := preload("res://world/region_signpost.gd")

const MAX_STRAY_CATS: int = 1
const STRAY_INITIAL_DELAY: float = 25.0
const STRAY_RESPAWN_DELAY: float = 150.0
const CORE_BUILDING_IDS: Array[String] = [
	"producer_pier",
	"shop_cat_meal",
	"shop_grooming",
	"shop_grilled_fish",
]

@onready var _ground: Node2D = $IsoGround
@onready var _ysort_objects: Node2D = $YSortObjects
@onready var _camera: Camera2D = $TownCamera
@onready var _hud: CanvasLayer = $HUD
@onready var _top_bar: PanelContainer = $HUD/TopBar
@onready var _top_hbox: HBoxContainer = $HUD/TopBar/HBox
@onready var _resource_label: Label = $HUD/TopBar/HBox/ResourceLabel
@onready var _toast_label: Label = $HUD/ToastLabel
@onready var _bottom_bar: PanelContainer = $HUD/BottomBar
@onready var _dock_row: HBoxContainer = $HUD/BottomBar/DockRow
@onready var _minigame_layer: CanvasLayer = $MinigameLayer

var _overlay_layer: CanvasLayer
var _atmosphere_overlay: Node
var _status_strip: HBoxContainer
var _time_weather_badge: Button
var _goal_tracker_strip: PanelContainer
var _event_banner: PanelContainer
var _vip_visitor_agent: Node2D
var _capybara_btn: Button
var _expand_btn: Button
var _coin_val_label: Label
var _fish_val_label: Label
var _fame_val_label: Label
var _resident_val_label: Label

var _astar := AStarGrid2D.new()
var _road_list: Array[Vector2i] = []
var _occupied_cells: Dictionary = {} # Vector2i -> building_node
var _building_nodes: Dictionary = {} # building_id -> Array[Node2D]
var _anchor_prop_nodes: Dictionary = {} # anchor_id -> Node2D
var _region_signposts: Array[Node2D] = []
var _animal_agents: Array[Node2D] = []
var _pending_build_id: String = ""
var _toast_timer: float = 0.0

# 折叠建造抽屉 + 建造中提示条（日常收起，释放 85%+ 画面视野！）
var _build_toggle_btn: Button
var _build_drawer: PanelContainer
var _build_cards_row: HBoxContainer
var _build_status_bar: PanelContainer
var _build_status_label: Label
var _pack_build_buttons: Dictionary = {} # building_id -> Control

# 扩展包（东侧断桥 / 汪汪公园区）状态
var _bridge_hud_btn: Button
var _broken_bridge_prop: Node2D
var _bridge_landmark: Node2D
var _bridge_sprite: Sprite2D
var _bridge_badge: Label
var _bridge_popup: PanelContainer

# 街角脏流浪猫刷新状态
var _stray_cats: Array[Node2D] = []
var _active_rescue_stray: Node2D = null
var _stray_spawn_timer: float = STRAY_INITIAL_DELAY

# 建筑编辑模式（移动 / 拆除）状态
var _edit_mode: bool = false
var _selected_edit_building: Node2D = null
var _is_moving_building: bool = false
var _edit_toggle_btn: Button
var _edit_action_bar: PanelContainer
var _edit_info_label: Label
var _edit_move_btn: Button
var _edit_demolish_btn: Button


func _ready() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "OverlayLayer"
	_overlay_layer.layer = 8
	add_child(_overlay_layer)

	_top_bar.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF8EC", 0.95), StorybookUI.COL_INK, 3, 22, 12.0, 8.0, 5))
	_bottom_bar.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF6E4", 0.96), StorybookUI.COL_INK, 3, 24, 14.0, 10.0, 6))
	_style_toast_banner()

	_setup_hud_buttons()
	_setup_status_strip()
	_setup_build_drawer()
	_setup_build_status_bar()
	_setup_edit_action_bar()
	_connect_signals()

	# 调整 Toast 位置避开顶部昼夜/目标状态条与活动横幅，并统一应用多比例自适应限宽 + 移动端安全区
	_toast_label.offset_top = 226.0
	_toast_label.offset_bottom = 286.0
	var extra_top: Array[Control] = [_status_strip, _event_banner]
	var extra_bottom: Array[Control] = [_build_drawer, _build_status_bar, _edit_action_bar]
	SafeAreaHelper.apply_to_town_hud(_top_bar, _toast_label, _bottom_bar, extra_bottom, SafeAreaHelper.DEFAULT_HUD_MAX_W, extra_top)

	# 优先读取本地存档，并在还原前先同步已解锁的扩展包目录（确保跨区动物与建筑正常恢复）
	var loaded: Dictionary = SaveManager.load_game()
	var prev_saved_unix: int = int(loaded.get("last_saved_unix", 0))
	var saved_layout_ver: int = int(loaded.get("map_layout_version", 0))
	if loaded.has("unlocked_districts"):
		var raw_districts: Variant = loaded.get("unlocked_districts", [])
		if typeof(raw_districts) == TYPE_ARRAY:
			PackLoader.sync_unlocked_districts(raw_districts as Array)
	var raw_buildings_var: Variant = loaded.get("buildings", [])
	var raw_buildings: Array = raw_buildings_var as Array if typeof(raw_buildings_var) == TYPE_ARRAY else []

	var has_loaded_save: bool = SaveManager.apply_loaded_data(loaded) and not raw_buildings.is_empty()
	_ground.set_unlocked_districts(GameManager.unlocked_districts)
	_setup_astar()

	# 按屏幕分辨率与长宽比自适应居中聚焦 48×48 中央渔港喷泉广场
	_apply_responsive_camera_framing()
	get_viewport().size_changed.connect(_on_viewport_resized)

	if has_loaded_save:
		QuestManager.set_loading_state(true)
		GameManager.placed_buildings.clear()
		var needs_v4_migration: bool = saved_layout_ver < 4
		for b_entry_var in raw_buildings:
			if typeof(b_entry_var) != TYPE_DICTIONARY:
				continue
			var b_entry: Dictionary = b_entry_var as Dictionary
			var bid: String = str(b_entry.get("building_id", ""))
			if not GameManager.building_catalog.has(bid):
				continue
			var b_data: BuildingData = GameManager.building_catalog[bid] as BuildingData
			var cell := Vector2i(int(b_entry.get("x", 17)), int(b_entry.get("y", 20)))
			var lv: int = int(b_entry.get("level", GameManager.get_shop_level(bid)))
			if needs_v4_migration:
				cell = _migrate_legacy_cell_to_v4(bid, b_data, cell, saved_layout_ver)
			elif not _can_place_building(b_data, cell):
				cell = _migrate_legacy_cell_to_v4(bid, b_data, cell, saved_layout_ver)
			if cell.x >= 0 and cell.y >= 0:
				_place_building_internal(bid, cell, true, lv)
		_ensure_starter_spots_present(false)
		_ensure_unlocked_anchor_buildings()
		QuestManager.set_loading_state(false)
		SynergyManager.recalculate(GameManager.placed_buildings)
		_check_and_show_offline_earnings(prev_saved_unix)
		SaveManager.save_game()
		if needs_v4_migration:
			GameManager.show_toast("小镇已无损扩建至 48×48 宽敞六阶大世界！猫猫们的散步街区宽敞多啦~")
		else:
			GameManager.show_toast("欢迎回到猫咪生活小镇！店铺与码头已就位，点击建筑查看经营详情~")
	else:
		QuestManager.set_loading_state(true)
		_ensure_starter_spots_present(true)
		_ensure_unlocked_anchor_buildings()
		QuestManager.set_loading_state(false)
		SynergyManager.recalculate(GameManager.placed_buildings)
		SaveManager.save_game()
		GameManager.show_toast("欢迎来到 48×48 宽敞猫咪生活小镇！点击店铺营业，提升镇长等级逐步解锁六大区域~")

	# 生成固定地形锚点地标、外围树林、沿街路灯、浮动解锁路标、常驻动物与昼夜光影氛围层
	PackLoader.sync_unlocked_packs()
	_spawn_ambient_props()
	_sync_world_anchors()
	_sync_region_signposts()
	_setup_bridge_landmark()
	if _camera.has_method("update_bounds_for_map_size"):
		_camera.call("update_bounds_for_map_size", _ground.MAP_SIZE)
	_refresh_pack_hud_controls()
	for species in ResidentManager.residents:
		_spawn_cat_agent(species)

	_atmosphere_overlay = ATMOSPHERE_SCRIPT.new()
	_atmosphere_overlay.name = "AtmosphereOverlay"
	add_child(_atmosphere_overlay)
	_atmosphere_overlay.call("setup", self, _hud)

	_sync_all_shortage_badges()
	_sync_vip_visitor_from_event_manager()
	_refresh_resource_hud(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)


func _migrate_legacy_cell_to_v4(bid: String, b_data: BuildingData, old_cell: Vector2i, prev_ver: int = 3) -> Vector2i:
	if bid == "producer_pier":
		return Vector2i(15, 31)
	if bid == "producer_supply_dock" and GameManager.unlocked_districts.has("dog_park"):
		return Vector2i(31, 31)
	var offset: Vector2i = Vector2i(8, 8) if prev_ver >= 3 else Vector2i(14, 14)
	var preferred: Vector2i = old_cell + offset
	var fallback: Vector2i = TownMapLayout.find_nearest_free_stage1_cell(preferred, b_data.footprint, _occupied_cells)
	if fallback.x >= 0:
		return fallback
	return TownMapLayout.find_nearest_free_stage1_cell(Vector2i(17, 20), b_data.footprint, _occupied_cells)


func _apply_responsive_camera_framing() -> void:
	# 小镇初始视觉重心落在 48×48 一阶中央渔港喷泉广场 (22, 23)，兼顾环形散步街区与月牙海湾
	_camera.position = IsoGrid.grid_to_world(Vector2i(22, 23)) + Vector2(0.0, 20.0)
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x > 0.0 and vp_size.y > 0.0:
		var ideal_zoom: float = clampf(vp_size.x / 1380.0, 0.62, 1.08)
		_camera.zoom = Vector2(ideal_zoom, ideal_zoom)
		if _camera.has_method("set_target_zoom_immediate"):
			_camera.call("set_target_zoom_immediate", ideal_zoom)
		else:
			_camera.set("_target_zoom", ideal_zoom)


func _on_viewport_resized() -> void:
	if _bridge_popup != null and is_instance_valid(_bridge_popup):
		_resize_bridge_popup()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false

	# 街角流浪猫定时刷新（雨天刷新速度翻倍，其余天气舒缓刷新，最多同时存在 1 只）
	_prune_invalid_strays()
	if not MiniGameBridge.is_in_minigame and _stray_cats.size() < MAX_STRAY_CATS:
		var stray_speed: float = TimeWeatherManager.get_stray_spawn_multiplier() if TimeWeatherManager != null else 1.0
		_stray_spawn_timer -= delta * stray_speed
		if _stray_spawn_timer <= 0.0:
			_spawn_stray_cat()
			_stray_spawn_timer = STRAY_RESPAWN_DELAY

	# 建造模式 / 移动建筑模式实时显示网格预览（支持三层高程智能拾取） + 邻接商圈组合提示
	if not MiniGameBridge.is_in_minigame:
		if _pending_build_id != "":
			var hovered_cell: Vector2i = IsoGrid.world_to_grid_smart(get_global_mouse_position())
			var b_data: BuildingData = GameManager.building_catalog[_pending_build_id] as BuildingData
			if b_data != null:
				var cells: Array[Vector2i] = _get_footprint_cells(hovered_cell, b_data.footprint)
				var can_place: bool = _can_place_building(b_data, hovered_cell)
				_ground.set_build_preview(cells, can_place)
				if can_place:
					var preview_combos: Array[Dictionary] = SynergyManager.preview_synergies_at(_pending_build_id, hovered_cell, GameManager.placed_buildings)
					if not preview_combos.is_empty():
						var names: Array[String] = []
						for c_dict in preview_combos:
							names.append("【%s +%d%%】" % [str(c_dict["name"]), int(round(float(c_dict["bonus"]) * 100.0))])
						_build_status_label.text = "建造「%s」· 触发 %s" % [b_data.display_name, " ".join(names)]
					else:
						_build_status_label.text = "正在建造「%s」— 点击已解锁空闲草地放置" % b_data.display_name
		elif _edit_mode and _is_moving_building and _selected_edit_building != null and is_instance_valid(_selected_edit_building):
			var hovered_cell: Vector2i = IsoGrid.world_to_grid_smart(get_global_mouse_position())
			var b_data: BuildingData = _selected_edit_building.data
			if b_data != null:
				var cells: Array[Vector2i] = _get_footprint_cells(hovered_cell, b_data.footprint)
				var can_move: bool = _can_move_building_to(_selected_edit_building, hovered_cell)
				_ground.set_build_preview(cells, can_move)
				if can_move:
					var preview_combos: Array[Dictionary] = SynergyManager.preview_synergies_at(b_data.building_id, hovered_cell, GameManager.placed_buildings, _selected_edit_building.grid_origin)
					if not preview_combos.is_empty():
						var names: Array[String] = []
						for c_dict in preview_combos:
							names.append("【%s +%d%%】" % [str(c_dict["name"]), int(round(float(c_dict["bonus"]) * 100.0))])
						_edit_info_label.text = "移动「%s」· 触发 %s" % [b_data.display_name, " ".join(names)]
					else:
						_edit_info_label.text = "移动「%s」：点击地图空位放置" % b_data.display_name


func _setup_astar() -> void:
	_astar.region = Rect2i(0, 0, TownMapLayout.WORLD_SIZE, TownMapLayout.WORLD_SIZE)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.update()
	_road_list.clear()
	for x in range(TownMapLayout.WORLD_SIZE):
		for y in range(TownMapLayout.WORLD_SIZE):
			var c := Vector2i(x, y)
			# 中央鱼形喷泉、北坡风车水塔与山巅神社本体不可穿透，其余已解锁道路/石阶/跨河桥均可漫步通行
			var is_fountain_core: bool = x >= 22 and x <= 23 and y >= 22 and y <= 23
			var is_windmill_core: bool = x >= 22 and x <= 23 and y >= 9 and y <= 10
			var is_shrine_core: bool = x >= 22 and x <= 23 and y >= 1 and y <= 2
			if _ground.is_road(c) and not is_fountain_core and not is_windmill_core and not is_shrine_core:
				_road_list.append(c)
			else:
				_astar.set_point_solid(c, true)
	# 实时同步给所有在街上漫步的动物，解锁新区域后小猫小狗立刻就能过桥爬石阶逛街！
	for i in range(_animal_agents.size() - 1, -1, -1):
		var ag: Node2D = _animal_agents[i]
		if not is_instance_valid(ag):
			_animal_agents.remove_at(i)
		else:
			ag.set("walkable_cells", _road_list)


func _spawn_ambient_props() -> void:
	# 1. 东侧溪流原木断桥视觉（修通东桥开通汪汪区后隐藏）
	var east_bridge_world := IsoGrid.grid_to_world(Vector2i(35, 22)) + Vector2(18.0, 12.0)
	_broken_bridge_prop = PROP_SCRIPT.new()
	_broken_bridge_prop.setup("prop_broken_bridge", east_bridge_world, 0.42, 22.0, 40.0, false)
	_ysort_objects.add_child(_broken_bridge_prop)

	# 2. 48×48 宽敞大世界外围田园树林与各风貌区点缀绿荫（绝不侵占自由建造沙盒）
	var tree_cells: Array[Vector2i] = [
		Vector2i(2, 3), Vector2i(6, 2), Vector2i(9, 4), Vector2i(11, 2), Vector2i(11, 5),
		Vector2i(34, 2), Vector2i(34, 5), Vector2i(37, 3), Vector2i(41, 2), Vector2i(45, 4),
		Vector2i(0, 10), Vector2i(0, 20), Vector2i(0, 29), Vector2i(4, 30),
		Vector2i(46, 10), Vector2i(46, 20), Vector2i(46, 29), Vector2i(41, 30),
		Vector2i(-3, 14), Vector2i(-3, 25), Vector2i(50, 15), Vector2i(50, 26),
		Vector2i(17, -3), Vector2i(28, -3),
	]
	for tc in tree_cells:
		if not _occupied_cells.has(tc):
			var tree: Node2D = PROP_SCRIPT.new()
			var elev: float = TownMapLayout.get_elevation(tc) if _ground.is_inside_map(tc) else 0.0
			tree.setup("prop_tree_bush", IsoGrid.grid_to_world_elev(tc, elev), 0.38, 16.0, 30.0, true)
			_ysort_objects.add_child(tree)

	# 3. 沿六大风貌街区与石阶广场均匀分布复古暖光路灯（自动带地形高程，间距舒适、夜景通透不拥挤）
	var lamp_cells: Array[Vector2i] = [
		Vector2i(19, 19), Vector2i(26, 19), Vector2i(19, 26), Vector2i(26, 26),
		Vector2i(13, 16), Vector2i(32, 16), Vector2i(13, 29), Vector2i(28, 29),
		Vector2i(21, 30), Vector2i(24, 30),
		Vector2i(15, 14), Vector2i(20, 12), Vector2i(25, 12), Vector2i(30, 14),
		Vector2i(37, 21), Vector2i(37, 24), Vector2i(44, 14), Vector2i(44, 27),
		Vector2i(8, 21), Vector2i(8, 24), Vector2i(3, 14), Vector2i(3, 27),
		Vector2i(21, 38), Vector2i(24, 38), Vector2i(14, 39), Vector2i(32, 39),
		Vector2i(21, 4), Vector2i(24, 4), Vector2i(16, 4), Vector2i(29, 4),
	]
	for lc in lamp_cells:
		if not _occupied_cells.has(lc):
			var lamp: Node2D = PROP_SCRIPT.new()
			var elev: float = TownMapLayout.get_elevation(lc)
			lamp.setup("prop_street_lamp", IsoGrid.grid_to_world_elev(lc, elev), 0.30, 14.0, 18.0, true)
			_ysort_objects.add_child(lamp)

	# 4. 广场、北坡观景台与滨海栈道暖木长椅与纸箱
	var bench_cells: Array[Vector2i] = [
		Vector2i(20, 24), Vector2i(25, 21), Vector2i(13, 30), Vector2i(25, 30),
		Vector2i(20, 14), Vector2i(39, 21),
	]
	for bc in bench_cells:
		if not _occupied_cells.has(bc):
			var bench: Node2D = PROP_SCRIPT.new()
			bench.setup("prop_cardboard_bench", IsoGrid.grid_to_world_elev(bc, TownMapLayout.get_elevation(bc)), 0.32, 16.0, 28.0, true)
			_ysort_objects.add_child(bench)


func _sync_world_anchors() -> void:
	# 固定地形地标锚点（鱼形喷泉、山坡风车水塔、汪汪飞盘广场、天然热泉眼、暖光海滨灯塔、招财樱花神社）
	var prop_scales: Dictionary = {
		"prop_fish_fountain": 0.44,
		"prop_windmill_tower": 0.56,
		"prop_dog_frisbee_plaza": 0.54,
		"prop_hot_spring_source": 0.54,
		"prop_coastal_lighthouse": 0.60,
		"prop_sakura_shrine": 0.58,
	}
	for anchor in TownMapLayout.ANCHOR_DEFS:
		if str(anchor.get("kind", "")) != "prop":
			continue
		var aid: String = str(anchor.get("id", ""))
		if not prop_scales.has(aid):
			continue
		var origin: Vector2i = anchor["origin"] as Vector2i
		var fp: Vector2i = anchor["footprint"] as Vector2i
		var front_cell: Vector2i = origin + Vector2i(fp.x - 1, fp.y - 1)
		var elev: float = float(anchor.get("elev", TownMapLayout.get_elevation(origin)))
		var dist_id: String = str(anchor.get("district_id", "cat_main_street"))
		var unlocked: bool = dist_id == "cat_main_street" or GameManager.unlocked_districts.has(dist_id)

		var node: Node2D = _anchor_prop_nodes.get(aid) as Node2D
		if node == null or not is_instance_valid(node):
			node = PROP_SCRIPT.new()
			var sc: float = float(prop_scales.get(aid, 0.52))
			node.setup(aid, IsoGrid.grid_to_world_elev(front_cell, elev), sc, 24.0, 44.0, true)
			_ysort_objects.add_child(node)
			_anchor_prop_nodes[aid] = node

		node.modulate = Color(1.0, 1.0, 1.0, 1.0) if unlocked else Color(0.86, 0.88, 0.94, 0.48)


func _sync_region_signposts() -> void:
	for sp in _region_signposts:
		if is_instance_valid(sp):
			sp.queue_free()
	_region_signposts.clear()

	var mayor_lv: int = QuestManager.get_mayor_rank_level() if QuestManager != null else 1
	for stage_def in TownMapLayout.STAGE_DEFS:
		var dist_id: String = str(stage_def.get("district_id", ""))
		if dist_id == "cat_main_street" or GameManager.unlocked_districts.has(dist_id):
			continue
		var cell: Vector2i = stage_def.get("signpost_cell", Vector2i(22, 22)) as Vector2i
		var elev: float = TownMapLayout.get_elevation(cell)
		var sp_node: Node2D = REGION_SIGNPOST_SCRIPT.new() as Node2D
		sp_node.call(
			"setup",
			dist_id,
			str(stage_def.get("title", "")),
			int(stage_def.get("req_level", 1)),
			int(stage_def.get("cost", 0)),
			IsoGrid.grid_to_world_elev(cell, elev)
		)
		sp_node.call("refresh_affordability", mayor_lv, EconomyManager.coins)
		_ysort_objects.add_child(sp_node)
		_region_signposts.append(sp_node)


func _refresh_signpost_affordability() -> void:
	var mayor_lv: int = QuestManager.get_mayor_rank_level() if QuestManager != null else 1
	for sp in _region_signposts:
		if is_instance_valid(sp) and sp.has_method("refresh_affordability"):
			sp.call("refresh_affordability", mayor_lv, EconomyManager.coins)


func _ensure_unlocked_anchor_buildings() -> void:
	# 解锁三阶汪汪公园与东港后，自动在东渔港 (31, 31) 落成固定海港补给船埠（若玩家尚未建）
	if GameManager.unlocked_districts.has("dog_park"):
		if not _building_nodes.has("producer_supply_dock") or (_building_nodes["producer_supply_dock"] as Array).is_empty():
			if GameManager.building_catalog.has("producer_supply_dock"):
				_place_building_internal("producer_supply_dock", Vector2i(31, 31), true, GameManager.get_shop_level("producer_supply_dock"))


func _style_toast_banner() -> void:
	var sb := StorybookUI.make_panel_box(Color("#FFF8EC", 0.96), StorybookUI.COL_INK, 3, 18, 18.0, 8.0, 4)
	_toast_label.add_theme_stylebox_override("normal", sb)
	_toast_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_toast_label.add_theme_constant_override("outline_size", 0)
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _make_resource_pill(icon_path: String, bg_color: Color) -> Label:
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(bg_color, StorybookUI.COL_INK, 2, 15, 8.0, 4.0, 2))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 5)
	pill.add_child(row)

	var icon_tex := StorybookUI.load_icon(icon_path, 30)
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(30, 30)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon_rect)

	var val_lbl := Label.new()
	val_lbl.text = "0"
	val_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	val_lbl.add_theme_font_size_override("font_size", 22)
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(val_lbl)

	_top_hbox.add_child(pill)
	return val_lbl


func _setup_hud_buttons() -> void:
	# 顶部栏：4 枚轻盈紧凑的图标资源胶囊 + 音乐开关（单行对齐不拥挤）
	_resource_label.visible = false
	_coin_val_label = _make_resource_pill("res://assets/textures/ui/icon_coin_fish.png", Color("#FFF1CF"))
	_fish_val_label = _make_resource_pill("res://assets/textures/ui/icon_fresh_fish.png", Color("#E4F5FA"))
	_fame_val_label = _make_resource_pill("res://assets/textures/ui/icon_fame_star.png", Color("#FDF0DC"))
	_resident_val_label = _make_resource_pill("res://assets/textures/ui/icon_cat_paw.png", Color("#FCEAEF"))

	var audio_btn := Button.new()
	audio_btn.custom_minimum_size = Vector2(106, 54)
	audio_btn.add_theme_font_size_override("font_size", 20)
	audio_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_sound_on.png", 28)
	audio_btn.text = "开"
	StorybookUI.style_cta_button(audio_btn, "gold", 15)
	audio_btn.pressed.connect(func() -> void:
		var enabled: bool = AudioManager.toggle_mute()
		audio_btn.text = "开" if enabled else "关"
		StorybookUI.style_cta_button(audio_btn, "gold" if enabled else "cream", 15)
		if enabled:
			AudioManager.play_sfx("ui_click")
	)
	_top_hbox.add_child(audio_btn)

	# 底部精简浮动 Dock（1 行 5 键：建造 / 仓库 / 图鉴 / 整理 / 狗区，紧凑易触控）
	_dock_row.add_theme_constant_override("separation", 8)

	_build_toggle_btn = Button.new()
	_build_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_toggle_btn.custom_minimum_size = Vector2(0, 68)
	_build_toggle_btn.add_theme_font_size_override("font_size", 20)
	_build_toggle_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_hammer_build.png", 28)
	_build_toggle_btn.text = "建造"
	StorybookUI.style_cta_button(_build_toggle_btn, "coral", 17)
	_build_toggle_btn.pressed.connect(_on_build_drawer_toggle)
	_dock_row.add_child(_build_toggle_btn)

	var warehouse_btn := Button.new()
	warehouse_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warehouse_btn.custom_minimum_size = Vector2(0, 68)
	warehouse_btn.add_theme_font_size_override("font_size", 20)
	warehouse_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_fresh_fish.png", 28)
	warehouse_btn.text = "仓库"
	StorybookUI.style_cta_button(warehouse_btn, "cream", 17)
	warehouse_btn.pressed.connect(_on_warehouse_button_pressed)
	_dock_row.add_child(warehouse_btn)

	var roster_btn := Button.new()
	roster_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_btn.custom_minimum_size = Vector2(0, 68)
	roster_btn.add_theme_font_size_override("font_size", 20)
	roster_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_cat_paw.png", 28)
	roster_btn.text = "图鉴"
	StorybookUI.style_cta_button(roster_btn, "gold", 17)
	roster_btn.pressed.connect(_on_roster_button_pressed)
	_dock_row.add_child(roster_btn)

	_edit_toggle_btn = Button.new()
	_edit_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_toggle_btn.custom_minimum_size = Vector2(0, 68)
	_edit_toggle_btn.add_theme_font_size_override("font_size", 20)
	_edit_toggle_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bell_serve.png", 28)
	_edit_toggle_btn.text = "整理"
	StorybookUI.style_cta_button(_edit_toggle_btn, "wood", 17)
	_edit_toggle_btn.pressed.connect(_on_edit_toggle_pressed)
	_dock_row.add_child(_edit_toggle_btn)

	_bridge_hud_btn = Button.new()
	_bridge_hud_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bridge_hud_btn.custom_minimum_size = Vector2(0, 68)
	_bridge_hud_btn.add_theme_font_size_override("font_size", 19)
	_bridge_hud_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bridge_dog.png", 28)
	_bridge_hud_btn.text = "狗区"
	StorybookUI.style_cta_button(_bridge_hud_btn, "mint", 17)
	_bridge_hud_btn.pressed.connect(_on_bridge_hud_btn_pressed)
	_dock_row.add_child(_bridge_hud_btn)


func _setup_status_strip() -> void:
	_status_strip = HBoxContainer.new()
	_status_strip.name = "StatusStrip"
	_status_strip.anchor_left = 0.0
	_status_strip.anchor_right = 1.0
	_status_strip.anchor_top = 0.0
	_status_strip.anchor_bottom = 0.0
	_status_strip.offset_left = 20.0
	_status_strip.offset_right = -20.0
	_status_strip.offset_top = 104.0
	_status_strip.offset_bottom = 160.0
	_status_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_strip.add_theme_constant_override("separation", 10)
	_status_strip.mouse_filter = Control.MOUSE_FILTER_PASS
	_hud.add_child(_status_strip)

	_time_weather_badge = TIME_BADGE_SCRIPT.new() as Button
	_time_weather_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_time_weather_badge.call("set_overlay_parent", _overlay_layer)
	_status_strip.add_child(_time_weather_badge)

	_goal_tracker_strip = GOAL_STRIP_SCRIPT.new() as PanelContainer
	_goal_tracker_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_goal_tracker_strip.connect("open_board_requested", _on_open_quest_board)
	_status_strip.add_child(_goal_tracker_strip)

	_event_banner = EVENT_BANNER_SCRIPT.new() as PanelContainer
	_event_banner.name = "EventBanner"
	_event_banner.anchor_left = 0.0
	_event_banner.anchor_right = 1.0
	_event_banner.anchor_top = 0.0
	_event_banner.anchor_bottom = 0.0
	_event_banner.offset_left = 20.0
	_event_banner.offset_right = -20.0
	_event_banner.offset_top = 166.0
	_event_banner.offset_bottom = 220.0
	_event_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_event_banner.connect("vip_focus_requested", _on_vip_focus_requested)
	_hud.add_child(_event_banner)


func _setup_build_drawer() -> void:
	_build_drawer = PanelContainer.new()
	_build_drawer.name = "BuildDrawer"
	_build_drawer.visible = false
	_build_drawer.anchor_left = 0.0
	_build_drawer.anchor_right = 1.0
	_build_drawer.anchor_top = 1.0
	_build_drawer.anchor_bottom = 1.0
	_build_drawer.offset_left = 20.0
	_build_drawer.offset_right = -20.0
	_build_drawer.offset_top = -362.0
	_build_drawer.offset_bottom = -126.0
	_build_drawer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_build_drawer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_drawer.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF8EC", 0.98), StorybookUI.COL_INK, 3, 24, 16.0, 12.0, 6))
	_hud.add_child(_build_drawer)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_build_drawer.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text = "建造新店铺与景观"
	title.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title.add_theme_font_size_override("font_size", 20)
	header.add_child(title)

	_expand_btn = Button.new()
	_expand_btn.custom_minimum_size = Vector2(124, 40)
	_expand_btn.add_theme_font_size_override("font_size", 18)
	_expand_btn.text = "扩建土地"
	StorybookUI.style_cta_button(_expand_btn, "gold", 12)
	_expand_btn.pressed.connect(_on_expand_town_pressed)
	header.add_child(_expand_btn)

	_capybara_btn = Button.new()
	_capybara_btn.custom_minimum_size = Vector2(138, 40)
	_capybara_btn.add_theme_font_size_override("font_size", 18)
	_capybara_btn.text = "水豚温泉街"
	StorybookUI.style_cta_button(_capybara_btn, "mint", 12)
	_capybara_btn.pressed.connect(_on_capybara_pack_pressed)
	header.add_child(_capybara_btn)

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(72, 40)
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.text = "收起"
	StorybookUI.style_cta_button(close_btn, "cream", 12)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_build_drawer.visible = false
	)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(scroll)

	_build_cards_row = HBoxContainer.new()
	_build_cards_row.add_theme_constant_override("separation", 12)
	scroll.add_child(_build_cards_row)

	for bid in ["housing_cat_house", "producer_garden", "producer_supply_dock", "shop_cat_meal", "shop_grooming", "shop_grilled_fish", "shop_massage", "shop_catnip_cafe", "decor_cat_tree"]:
		var data: BuildingData = GameManager.building_catalog.get(bid) as BuildingData
		if data != null:
			_add_build_card(data, "res://assets/textures/buildings/%s.png" % bid)


func _add_build_card(data: BuildingData, tex_path: String) -> Control:
	var bid: String = data.building_id
	var card_btn := Button.new()
	card_btn.custom_minimum_size = Vector2(182, 152)
	card_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	card_btn.add_theme_font_size_override("font_size", 19)
	if tex_path != "":
		card_btn.icon = StorybookUI.load_icon(tex_path, 74)
	card_btn.text = "%s\n%d 小鱼干" % [data.display_name, data.build_cost]
	StorybookUI.style_cta_button(card_btn, "cream", 18)
	card_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_exit_edit_mode(false)
		_build_drawer.visible = false
		_pending_build_id = bid
		_build_status_label.text = "正在建造「%s」— 点击空闲草地放置" % data.display_name
		_build_status_bar.visible = true
		GameManager.show_toast("点击空闲草地放置「%s」" % data.display_name)
	)
	_build_cards_row.add_child(card_btn)
	return card_btn


func _setup_build_status_bar() -> void:
	_build_status_bar = PanelContainer.new()
	_build_status_bar.visible = false
	_build_status_bar.anchor_left = 0.0
	_build_status_bar.anchor_right = 1.0
	_build_status_bar.anchor_top = 1.0
	_build_status_bar.anchor_bottom = 1.0
	_build_status_bar.offset_left = 20.0
	_build_status_bar.offset_right = -20.0
	_build_status_bar.offset_top = -202.0
	_build_status_bar.offset_bottom = -126.0
	_build_status_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_build_status_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_status_bar.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF5DE", 0.98), StorybookUI.COL_CORAL_DARK, 3, 18, 16.0, 10.0, 4))
	_hud.add_child(_build_status_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_build_status_bar.add_child(row)

	_build_status_label = Label.new()
	_build_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_status_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_build_status_label.add_theme_font_size_override("font_size", 21)
	_build_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_build_status_label)

	var cancel_btn := Button.new()
	cancel_btn.custom_minimum_size = Vector2(132, 50)
	cancel_btn.add_theme_font_size_override("font_size", 20)
	cancel_btn.text = "取消建造"
	StorybookUI.style_cta_button(cancel_btn, "danger", 14)
	cancel_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_cancel_build_mode()
	)
	row.add_child(cancel_btn)


func _setup_edit_action_bar() -> void:
	_edit_action_bar = PanelContainer.new()
	_edit_action_bar.visible = false
	_edit_action_bar.anchor_left = 0.0
	_edit_action_bar.anchor_right = 1.0
	_edit_action_bar.anchor_top = 1.0
	_edit_action_bar.anchor_bottom = 1.0
	_edit_action_bar.offset_left = 20.0
	_edit_action_bar.offset_right = -20.0
	_edit_action_bar.offset_top = -246.0
	_edit_action_bar.offset_bottom = -126.0
	_edit_action_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_edit_action_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_edit_action_bar.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF8EC", 0.98), StorybookUI.COL_INK, 3, 20, 16.0, 10.0, 5))
	_hud.add_child(_edit_action_bar)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_edit_action_bar.add_child(vbox)

	_edit_info_label = Label.new()
	_edit_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edit_info_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_edit_info_label.add_theme_font_size_override("font_size", 21)
	vbox.add_child(_edit_info_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	_edit_move_btn = Button.new()
	_edit_move_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_move_btn.custom_minimum_size = Vector2(0, 54)
	_edit_move_btn.add_theme_font_size_override("font_size", 21)
	_edit_move_btn.text = "移动建筑"
	StorybookUI.style_cta_button(_edit_move_btn, "mint", 15)
	_edit_move_btn.pressed.connect(_on_move_selected_pressed)
	btn_row.add_child(_edit_move_btn)

	_edit_demolish_btn = Button.new()
	_edit_demolish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_demolish_btn.custom_minimum_size = Vector2(0, 54)
	_edit_demolish_btn.add_theme_font_size_override("font_size", 21)
	_edit_demolish_btn.text = "拆除返还50%"
	StorybookUI.style_cta_button(_edit_demolish_btn, "danger", 15)
	_edit_demolish_btn.pressed.connect(_on_demolish_selected_pressed)
	btn_row.add_child(_edit_demolish_btn)

	var edit_cancel_btn := Button.new()
	edit_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_cancel_btn.custom_minimum_size = Vector2(0, 54)
	edit_cancel_btn.add_theme_font_size_override("font_size", 21)
	edit_cancel_btn.text = "取消"
	StorybookUI.style_cta_button(edit_cancel_btn, "cream", 15)
	edit_cancel_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_clear_edit_selection()
	)
	btn_row.add_child(edit_cancel_btn)


func _connect_signals() -> void:
	_camera.world_tapped.connect(_on_world_tapped)
	EconomyManager.resources_changed.connect(_refresh_resource_hud)
	ResidentManager.resident_added.connect(_on_resident_added)
	GameManager.toast_requested.connect(_show_toast)
	GameManager.fever_updated.connect(_on_fever_updated)
	GameManager.shop_level_changed.connect(_on_shop_level_changed)
	GameManager.building_shortage_changed.connect(_on_building_shortage_changed)
	MiniGameBridge.minigame_requested.connect(_on_minigame_requested)
	MiniGameBridge.minigame_completed.connect(_on_minigame_completed)
	PackLoader.pack_unlocked.connect(_on_pack_unlocked)
	if TimeWeatherManager != null:
		TimeWeatherManager.day_ended.connect(_on_day_ended)
	if QuestManager != null:
		QuestManager.mayor_rank_changed.connect(_on_mayor_rank_changed)
	if EventManager != null:
		EventManager.event_started.connect(_on_town_event_started)
		EventManager.event_ended.connect(_on_town_event_ended)


func _on_build_drawer_toggle() -> void:
	AudioManager.play_sfx("ui_click")
	_exit_edit_mode(false)
	if _pending_build_id != "":
		_cancel_build_mode()
	_build_drawer.visible = not _build_drawer.visible


func _on_warehouse_button_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	if _overlay_layer.get_child_count() > 0:
		return
	var panel: Control = WAREHOUSE_SCRIPT.new() as Control
	_overlay_layer.add_child(panel)


func _on_open_quest_board() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	if _overlay_layer.get_child_count() > 0:
		return
	var panel: Control = QUEST_BOARD_SCRIPT.new() as Control
	_overlay_layer.add_child(panel)


func _on_roster_button_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	_open_roster_panel(false)


func _open_roster_panel(allow_stack: bool = false) -> void:
	if not allow_stack and _overlay_layer.get_child_count() > 0:
		return
	var panel: Control = ROSTER_PANEL_SCRIPT.new() as Control
	_overlay_layer.add_child(panel)


func _on_building_shortage_changed(building_id: String, shortage_text: String) -> void:
	if not _building_nodes.has(building_id):
		return
	for b_node in _building_nodes[building_id]:
		if is_instance_valid(b_node) and b_node.has_method("set_shortage_text"):
			b_node.call("set_shortage_text", shortage_text)


func _sync_all_shortage_badges() -> void:
	for bid_key in _building_nodes.keys():
		var bid: String = str(bid_key)
		var txt: String = GameManager.get_building_shortage_text(bid)
		_on_building_shortage_changed(bid, txt)


func _on_day_ended(summary: Dictionary) -> void:
	if QuestManager != null and TimeWeatherManager != null:
		QuestManager.refresh_daily_orders_for_day(TimeWeatherManager.day_number)
	SaveManager.save_game()
	if MiniGameBridge.is_in_minigame:
		return
	if _overlay_layer != null and _overlay_layer.get_child_count() == 0:
		var panel: Control = LEDGER_PANEL_SCRIPT.new() as Control
		panel.call("setup", summary)
		_overlay_layer.add_child(panel)


func _on_mayor_rank_changed(new_level: int, title: String) -> void:
	AudioManager.play_sfx("stage_sparkle", -1.0, 0.03)
	GameManager.show_toast("恭喜晋升镇长 Lv.%d「%s」！" % [new_level, title])
	_refresh_signpost_affordability()


func _on_expand_town_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	if _overlay_layer.get_child_count() > 0:
		return
	var popup: Control = EXPAND_POPUP_SCRIPT.new() as Control
	var mayor_lv: int = QuestManager.get_mayor_rank_level() if QuestManager != null else 1
	popup.call("setup_districts", GameManager.unlocked_districts, mayor_lv)
	popup.connect("district_unlock_requested", _on_district_unlock_requested)
	_overlay_layer.add_child(popup)


func _on_district_unlock_requested(district_id: String, cost: int, req_level: int) -> void:
	if district_id.is_empty() or GameManager.unlocked_districts.has(district_id):
		return
	var mayor_lv: int = QuestManager.get_mayor_rank_level() if QuestManager != null else 1
	if mayor_lv < req_level:
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		GameManager.show_toast("需要镇长等级达到 Lv.%d 才可解锁该区域~" % req_level)
		return

	var unlocked_ok: bool = false
	if district_id == "dog_park":
		unlocked_ok = PackLoader.unlock_dog_park()
	elif district_id == "capybara_onsen":
		unlocked_ok = PackLoader.unlock_capybara_onsen()
	else:
		if cost > 0 and not EconomyManager.spend_coins(cost):
			unlocked_ok = false
		else:
			GameManager.unlocked_districts.append(district_id)
			EconomyManager.add_fame(40)
			unlocked_ok = true

	if not unlocked_ok:
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		GameManager.show_toast("小鱼干不足（解锁需要 %d 小鱼干）~" % cost)
		return

	_on_world_districts_changed(district_id)
	AudioManager.play_sfx("stage_sparkle", -1.0, 0.03)
	AudioManager.play_sfx("build_place", -1.0, 0.04)
	SaveManager.save_game()

	var st_def: Dictionary = TownMapLayout.get_stage_def(district_id)
	var st_title: String = str(st_def.get("title", district_id))
	GameManager.show_toast("云雾散开！成功解锁「%s」新区域与专属地标锚点~" % st_title)

	# 镜头温柔平移至新解锁区域入口庆祝
	var focus_cell: Vector2i = st_def.get("signpost_cell", Vector2i(22, 22)) as Vector2i
	var focus_pos: Vector2 = IsoGrid.grid_to_world_elev(focus_cell, TownMapLayout.get_elevation(focus_cell))
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_camera, "position", focus_pos, 0.45)


func _on_world_districts_changed(_district_id: String = "") -> void:
	_ground.set_unlocked_districts(GameManager.unlocked_districts)
	_setup_astar()
	_ensure_unlocked_anchor_buildings()
	_sync_world_anchors()
	_sync_region_signposts()
	SynergyManager.recalculate(GameManager.placed_buildings)
	if _atmosphere_overlay != null and _atmosphere_overlay.has_method("refresh_world_lights"):
		_atmosphere_overlay.call("refresh_world_lights")
	_update_bridge_visual()
	_refresh_pack_hud_controls()


func _on_capybara_pack_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	if PackLoader.is_district_unlocked("capybara_onsen"):
		GameManager.show_toast("卡皮巴拉温泉街已开通！在「建造」抽屉里即可建造「暖汤柚子温泉屋」~")
		return
	var st_def: Dictionary = TownMapLayout.get_stage_def("capybara_onsen")
	_on_district_unlock_requested("capybara_onsen", int(st_def.get("cost", 500)), int(st_def.get("req_level", 5)))


func _on_town_event_started(ev: Dictionary) -> void:
	if str(ev.get("id", "")) == "vip_visit":
		_spawn_vip_visitor(ev)
	else:
		_clear_vip_visitor()


func _on_town_event_ended(_event_id: String) -> void:
	_clear_vip_visitor()


func _sync_vip_visitor_from_event_manager() -> void:
	if EventManager == null:
		return
	var ev: Dictionary = EventManager.get_active_event()
	if str(ev.get("id", "")) == "vip_visit":
		_spawn_vip_visitor(ev)


func _spawn_vip_visitor(ev: Dictionary) -> void:
	_clear_vip_visitor()
	var shop_id: String = str(ev.get("target_shop_id", ""))
	if shop_id.is_empty() or not _building_nodes.has(shop_id):
		return
	var nodes: Array = _building_nodes[shop_id] as Array
	if nodes.is_empty():
		return
	var target_node: Node2D = nodes[0] as Node2D
	if target_node == null or not is_instance_valid(target_node):
		return
	var vip_pos: Vector2 = target_node.position + Vector2(64.0, 36.0)
	var vip: Node2D = VIP_VISITOR_SCRIPT.new() as Node2D
	vip.call("setup", str(ev.get("vip_species_id", "cat_ragdoll")), shop_id, vip_pos, str(ev.get("vip_name", "VIP评审")))
	_ysort_objects.add_child(vip)
	_vip_visitor_agent = vip


func _clear_vip_visitor() -> void:
	if _vip_visitor_agent != null and is_instance_valid(_vip_visitor_agent):
		_vip_visitor_agent.queue_free()
	_vip_visitor_agent = null


func _on_vip_focus_requested(shop_id: String) -> void:
	if not _building_nodes.has(shop_id):
		return
	var nodes: Array = _building_nodes[shop_id] as Array
	if nodes.is_empty():
		return
	var b_node: Node2D = nodes[0] as Node2D
	if b_node == null or not is_instance_valid(b_node):
		return
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_camera, "position", b_node.position, 0.35)
	b_node.play_tap_bounce()
	_interact_with_building(b_node)


func _on_edit_toggle_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	if _edit_mode:
		_exit_edit_mode(true)
	else:
		_cancel_build_mode()
		_edit_mode = true
		_edit_toggle_btn.text = "完成"
		StorybookUI.style_cta_button(_edit_toggle_btn, "coral", 17)
		GameManager.show_toast("已进入整理模式：点击任意建筑可移动或拆除")


func _exit_edit_mode(show_tip: bool) -> void:
	if not _edit_mode:
		return
	_edit_mode = false
	_clear_edit_selection()
	if _edit_toggle_btn != null:
		_edit_toggle_btn.text = "整理"
		StorybookUI.style_cta_button(_edit_toggle_btn, "wood", 17)
	if show_tip:
		GameManager.show_toast("已退出建筑整理模式")


func _select_building_for_edit(b_node: Node2D) -> void:
	_clear_edit_selection()
	_selected_edit_building = b_node
	_is_moving_building = false
	_selected_edit_building.modulate = Color(1.14, 1.07, 0.88, 1.0)
	_selected_edit_building.play_tap_bounce()
	AudioManager.play_sfx("ui_click")

	var b_data: BuildingData = b_node.data
	var refund: int = int(floor(float(b_data.build_cost) * 0.5))
	_edit_info_label.text = "已选中：%s Lv.%d" % [b_data.display_name, b_node.level]
	_edit_move_btn.text = "移动建筑"
	_edit_demolish_btn.text = "拆除 (+%d)" % refund if refund > 0 else "拆除"
	_edit_action_bar.visible = true
	_ground.set_build_preview(b_node.get_occupied_cells(), true)


func _clear_edit_selection() -> void:
	if _selected_edit_building != null and is_instance_valid(_selected_edit_building):
		_selected_edit_building.modulate = Color.WHITE
	_selected_edit_building = null
	_is_moving_building = false
	if _edit_action_bar != null:
		_edit_action_bar.visible = false
	_ground.clear_build_preview()


func _on_move_selected_pressed() -> void:
	if _selected_edit_building == null or not is_instance_valid(_selected_edit_building):
		return
	AudioManager.play_sfx("ui_click")
	_is_moving_building = true
	var b_data: BuildingData = _selected_edit_building.data
	_edit_info_label.text = "移动「%s」：点击地图空位放置" % b_data.display_name
	_edit_move_btn.text = "点空位确认"
	GameManager.show_toast("请点击地图空位放置「%s」" % b_data.display_name)


func _on_demolish_selected_pressed() -> void:
	if _selected_edit_building == null or not is_instance_valid(_selected_edit_building):
		return
	var b_node: Node2D = _selected_edit_building
	var b_data: BuildingData = b_node.data
	var bid: String = b_data.building_id
	var nodes_for_id: Array = _building_nodes.get(bid, []) as Array

	if (bid in CORE_BUILDING_IDS) and nodes_for_id.size() <= 1:
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		GameManager.show_toast("「%s」是小镇唯一核心建筑，不可拆除（可以先移动位置哦~）" % b_data.display_name)
		return

	var refund: int = int(floor(float(b_data.build_cost) * 0.5))
	for c in b_node.get_occupied_cells():
		if _occupied_cells.get(c) == b_node:
			_occupied_cells.erase(c)

	nodes_for_id.erase(b_node)
	GameManager.remove_building(bid, b_node.grid_origin)
	if nodes_for_id.is_empty():
		ResidentManager.unassign_staff(bid)

	_clear_edit_selection()
	b_node.queue_free()

	if refund > 0:
		EconomyManager.add_coins(refund)
	AudioManager.play_sfx("coin_earn", -1.5, 0.05)
	SaveManager.save_game()
	GameManager.show_toast("已拆除「%s」，返还 +%d 小鱼干！" % [b_data.display_name, refund])


func _can_move_building_to(b_node: Node2D, origin_cell: Vector2i) -> bool:
	var b_data: BuildingData = b_node.data
	if b_data.building_id == "producer_pier" or b_data.building_id == "producer_supply_dock":
		return false
	var cells: Array[Vector2i] = _get_footprint_cells(origin_cell, b_data.footprint)
	var base_elev: float = TownMapLayout.get_elevation(origin_cell)
	for c in cells:
		if not _ground.is_inside_map(c):
			return false
		if not TownMapLayout.is_cell_unlocked(c, GameManager.unlocked_districts):
			return false
		if absf(TownMapLayout.get_elevation(c) - base_elev) > 0.01:
			return false
		if not TownMapLayout.is_anchor_cell(c, b_data.building_id).is_empty():
			return false
		var info: Dictionary = TownMapLayout.get_cell_info(c)
		if not bool(info.get("buildable", false)):
			return false
		if _occupied_cells.has(c) and _occupied_cells[c] != b_node:
			return false
	return true


func _try_commit_building_move(new_origin: Vector2i) -> void:
	if _selected_edit_building == null or not is_instance_valid(_selected_edit_building):
		_clear_edit_selection()
		return
	var b_node: Node2D = _selected_edit_building
	var b_data: BuildingData = b_node.data
	if not _can_move_building_to(b_node, new_origin):
		AudioManager.play_sfx("cat_grumpy", -4.0, 0.05)
		var terrain_hint: String = "空闲水域" if b_data.building_id == "producer_pier" else "空闲草地"
		GameManager.show_toast("这里不能放置，请选择%s位置" % terrain_hint)
		return

	var old_origin: Vector2i = b_node.grid_origin
	for c in b_node.get_occupied_cells():
		if _occupied_cells.get(c) == b_node:
			_occupied_cells.erase(c)

	b_node.setup(b_data, new_origin, b_node.level)
	for c in b_node.get_occupied_cells():
		_occupied_cells[c] = b_node

	GameManager.move_building(b_data.building_id, old_origin, new_origin)
	b_node.play_tap_bounce()
	AudioManager.play_sfx("build_place", -1.0, 0.03)
	SaveManager.save_game()
	_clear_edit_selection()
	GameManager.show_toast("已将「%s」移动到新位置！" % b_data.display_name)


func _on_world_tapped(world_pos: Vector2) -> void:
	if _overlay_layer != null and _overlay_layer.get_child_count() > 0:
		return
	if _bridge_popup != null and _bridge_popup.visible:
		return
	if _build_drawer != null and _build_drawer.visible:
		_build_drawer.visible = false
		return

	var cell: Vector2i = IsoGrid.world_to_grid_smart(world_pos)
	if _pending_build_id != "":
		var b_data: BuildingData = GameManager.building_catalog[_pending_build_id] as BuildingData
		if not _can_place_building(b_data, cell):
			GameManager.show_toast("这里不能建造（需放在已解锁的平整空闲草地上）")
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

	if _edit_mode:
		if _is_moving_building and _selected_edit_building != null and is_instance_valid(_selected_edit_building):
			_try_commit_building_move(cell)
			return
		if _occupied_cells.has(cell):
			var b_node: Node2D = _occupied_cells[cell] as Node2D
			if b_node != null:
				_select_building_for_edit(b_node)
		else:
			_clear_edit_selection()
		return

	# 检查是否点击了未解锁区域的桥头/石阶浮动路标
	for sp_node in _region_signposts:
		if is_instance_valid(sp_node) and sp_node.has_method("is_point_inside") and bool(sp_node.call("is_point_inside", world_pos)):
			sp_node.call("play_tap_bounce")
			AudioManager.play_sfx("ui_click")
			var dist_id: String = str(sp_node.get("district_id"))
			var req_lv: int = int(sp_node.get("req_level"))
			var cost: int = int(sp_node.get("unlock_cost"))
			var mayor_lv: int = QuestManager.get_mayor_rank_level() if QuestManager != null else 1
			if mayor_lv >= req_lv and EconomyManager.coins >= cost:
				_on_district_unlock_requested(dist_id, cost, req_lv)
			else:
				_on_expand_town_pressed()
			return

	if _vip_visitor_agent != null and is_instance_valid(_vip_visitor_agent):
		if _vip_visitor_agent.has_method("is_point_inside") and bool(_vip_visitor_agent.call("is_point_inside", world_pos)):
			_vip_visitor_agent.call("play_tap_bounce")
			AudioManager.play_sfx("stage_sparkle", -2.0, 0.04)
			var vip_shop_id: String = str(_vip_visitor_agent.get("shop_id"))
			if _building_nodes.has(vip_shop_id) and not (_building_nodes[vip_shop_id] as Array).is_empty():
				_launch_building_minigame((_building_nodes[vip_shop_id] as Array)[0] as Node2D)
			return

	var tapped_stray: Node2D = _find_stray_at(world_pos)
	if tapped_stray != null:
		_interact_with_stray_cat(tapped_stray)
		return

	if _occupied_cells.has(cell):
		var b_node: Node2D = _occupied_cells[cell] as Node2D
		if b_node != null:
			b_node.play_tap_bounce()
			_interact_with_building(b_node)
		return

	if cell.x >= 34 and cell.x <= 36 and cell.y >= 21 and cell.y <= 23:
		_on_east_bridge_tapped()


func _find_stray_at(world_pos: Vector2) -> Node2D:
	_prune_invalid_strays()
	var closest: Node2D = null
	var closest_dist: float = INF
	for stray in _stray_cats:
		if stray.has_method("is_point_inside") and bool(stray.call("is_point_inside", world_pos)):
			var d: float = world_pos.distance_to(stray.global_position)
			if d < closest_dist:
				closest_dist = d
				closest = stray
	return closest


func _interact_with_stray_cat(stray: Node2D) -> void:
	if stray == null or not is_instance_valid(stray):
		return
	stray.play_tap_bounce()
	AudioManager.play_sfx("cat_happy", -1.5, 0.06)
	AudioManager.play_sfx("ui_click")
	_active_rescue_stray = stray

	var sp: SpeciesData = stray.species
	var grooming_data: BuildingData = GameManager.building_catalog.get("shop_grooming") as BuildingData
	var ctx := MiniGameContext.new()
	ctx.building_id = "shop_grooming"
	ctx.building_name = grooming_data.display_name if grooming_data != null else "蓬松洗护屋"
	ctx.building_level = GameManager.get_shop_level("shop_grooming")
	ctx.available_fish = EconomyManager.fish
	ctx.trigger_reason = "stray_rescue"
	ctx.target_species_id = sp.species_id if sp != null else ""
	var assigned: SpeciesData = ResidentManager.get_assigned_species("shop_grooming")
	if assigned != null:
		ctx.assigned_staff_ids = [assigned.species_id]
	MiniGameBridge.launch_minigame(ctx)


func _spawn_stray_cat() -> void:
	if _road_list.is_empty():
		return
	var active_ids: Array[String] = []
	var used_cells: Dictionary = {}
	for s in _stray_cats:
		if is_instance_valid(s):
			if s.species != null:
				active_ids.append(s.species.species_id)
			used_cells[s.current_cell] = true

	var stray_id: String = ResidentManager.pick_next_stray_species_id(active_ids)
	var sp: SpeciesData = ResidentManager.species_catalog.get(stray_id) as SpeciesData
	if sp == null:
		return

	var candidate_cells: Array[Vector2i] = []
	for c in _road_list:
		if not used_cells.has(c) and c.x >= 12 and c.x <= 33 and c.y >= 16 and c.y <= 31:
			candidate_cells.append(c)
	var start_cell: Vector2i = candidate_cells[randi() % candidate_cells.size()] if not candidate_cells.is_empty() else _road_list[randi() % _road_list.size()]

	var stray: Node2D = STRAY_CAT_SCRIPT.new()
	stray.setup(sp, _astar, _road_list, start_cell)
	_ysort_objects.add_child(stray)
	_stray_cats.append(stray)


func _prune_invalid_strays() -> void:
	for i in range(_stray_cats.size() - 1, -1, -1):
		if not is_instance_valid(_stray_cats[i]):
			_stray_cats.remove_at(i)


func _on_minigame_completed(result: MiniGameResult) -> void:
	if result == null:
		return
	if result.building_id == "shop_grooming":
		if result.completed:
			var removed: bool = false
			if _active_rescue_stray != null and is_instance_valid(_active_rescue_stray):
				_stray_cats.erase(_active_rescue_stray)
				_active_rescue_stray.queue_free()
				removed = true
			elif result.rescued_species_id != "":
				_prune_invalid_strays()
				for stray in _stray_cats:
					if stray.species != null and stray.species.species_id == result.rescued_species_id:
						_stray_cats.erase(stray)
						stray.queue_free()
						removed = true
						break
			if removed:
				_stray_spawn_timer = STRAY_RESPAWN_DELAY
		_active_rescue_stray = null


func _check_and_show_offline_earnings(prev_saved_unix: int) -> void:
	if prev_saved_unix <= 0:
		return
	var now_unix: int = int(Time.get_unix_time_from_system())
	var elapsed_sec: int = now_unix - prev_saved_unix
	if elapsed_sec < 60:
		return
	var calc: Dictionary = GameManager.calculate_offline_earnings(elapsed_sec)
	var earned_coins: int = int(calc.get("coins", 0))
	var earned_fish: int = int(calc.get("fish", 0))
	var was_capped: bool = bool(calc.get("was_capped", false))
	if earned_coins <= 0 and earned_fish <= 0:
		return
	if earned_coins > 0:
		EconomyManager.add_coins(earned_coins)
	if earned_fish > 0:
		EconomyManager.add_fish(earned_fish)

	var popup: Control = OFFLINE_POPUP_SCRIPT.new()
	popup.setup(elapsed_sec, earned_coins, earned_fish, was_capped)
	_overlay_layer.add_child(popup)


func _interact_with_building(b_node: Node2D) -> void:
	if b_node == null or not is_instance_valid(b_node):
		return
	AudioManager.play_sfx("ui_click")
	var inspector: Control = INSPECTOR_SCRIPT.new() as Control
	inspector.call("setup", b_node)
	inspector.connect("enter_minigame_requested", _launch_building_minigame)
	inspector.connect("harvest_requested", _on_inspector_harvest_requested)
	inspector.connect("open_roster_requested", func() -> void:
		_open_roster_panel(true)
	)
	inspector.connect("open_recipe_book_requested", _open_recipe_book_panel)
	_overlay_layer.add_child(inspector)


func _open_recipe_book_panel(shop_id: String = "shop_cat_meal") -> void:
	var panel: Control = RECIPE_BOOK_SCRIPT.new() as Control
	panel.call("setup", shop_id)
	_overlay_layer.add_child(panel)


func _launch_building_minigame(b_node: Node2D) -> void:
	if b_node == null or not is_instance_valid(b_node):
		return
	var b_data: BuildingData = b_node.data
	if b_data == null or b_data.minigame_scene_path == "":
		return
	var ctx := MiniGameContext.new()
	ctx.building_id = b_data.building_id
	ctx.building_name = b_data.display_name
	ctx.building_level = b_node.level
	ctx.available_fish = EconomyManager.fish
	var assigned: SpeciesData = ResidentManager.get_assigned_species(b_data.building_id)
	if assigned != null:
		ctx.assigned_staff_ids = [assigned.species_id]
	MiniGameBridge.launch_minigame(ctx)


func _on_inspector_harvest_requested(b_node: Node2D) -> void:
	if b_node == null or not is_instance_valid(b_node):
		return
	var b_data: BuildingData = b_node.data
	if b_data == null:
		return
	var res: Dictionary = GameManager.harvest_producer(b_data.building_id)
	if bool(res.get("ok", false)):
		b_node.play_tap_bounce()
		AudioManager.play_sfx("coin_earn", -1.0, 0.04)
		SaveManager.save_game()
	else:
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
	GameManager.show_toast(str(res.get("message", "")))


func _on_minigame_requested(ctx: MiniGameContext) -> void:
	var b_data: BuildingData = GameManager.building_catalog.get(ctx.building_id) as BuildingData
	if b_data == null or b_data.minigame_scene_path == "":
		return
	var packed := load(b_data.minigame_scene_path) as PackedScene
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	_minigame_layer.add_child(inst)
	if inst.has_method("start_with_context"):
		inst.call("start_with_context", ctx)


func _ensure_starter_spots_present(include_decor: bool = true) -> void:
	var defaults: Array[Dictionary] = [
		{"id": "producer_pier", "cell": Vector2i(15, 31)},
		{"id": "shop_cat_meal", "cell": Vector2i(17, 20)},
		{"id": "shop_grooming", "cell": Vector2i(27, 20)},
		{"id": "shop_grilled_fish", "cell": Vector2i(18, 25)},
	]
	if include_decor:
		defaults.append({"id": "decor_cat_tree", "cell": Vector2i(26, 25)})

	for item in defaults:
		var bid: String = str(item["id"])
		if _building_nodes.has(bid) and not (_building_nodes[bid] as Array).is_empty():
			continue
		var cell: Vector2i = item["cell"] as Vector2i
		var b_data: BuildingData = GameManager.building_catalog[bid] as BuildingData
		if b_data != null and _can_place_building(b_data, cell):
			_place_building_internal(bid, cell, true, GameManager.get_shop_level(bid))


func _place_building_internal(building_id: String, origin_cell: Vector2i, is_free_init: bool, b_level: int = 1) -> void:
	var b_data: BuildingData = GameManager.building_catalog[building_id] as BuildingData
	var b_node: Node2D = BUILDING_SCRIPT.new()
	b_node.setup(b_data, origin_cell, b_level)
	_ysort_objects.add_child(b_node)
	for c in b_node.get_occupied_cells():
		_occupied_cells[c] = b_node
	if not _building_nodes.has(building_id):
		_building_nodes[building_id] = []
	(_building_nodes[building_id] as Array).append(b_node)
	GameManager.register_building(building_id, origin_cell, b_level)
	if not is_free_init:
		b_node.play_tap_bounce()


func _can_place_building(b_data: BuildingData, origin_cell: Vector2i) -> bool:
	var cells: Array[Vector2i] = _get_footprint_cells(origin_cell, b_data.footprint)
	var base_elev: float = TownMapLayout.get_elevation(origin_cell)
	for c in cells:
		if not _ground.is_inside_map(c):
			return false
		if _occupied_cells.has(c):
			return false
		if not TownMapLayout.is_cell_unlocked(c, GameManager.unlocked_districts):
			return false
		if b_data.building_id == "producer_pier":
			if origin_cell != Vector2i(15, 31):
				return false
			continue
		if b_data.building_id == "producer_supply_dock":
			# 既支持固定东港船埠 (31, 31)，也允许在已解锁平地上自由追加
			if origin_cell == Vector2i(31, 31):
				continue
		if absf(TownMapLayout.get_elevation(c) - base_elev) > 0.01:
			return false
		if not TownMapLayout.is_anchor_cell(c, b_data.building_id).is_empty():
			return false
		var info: Dictionary = TownMapLayout.get_cell_info(c)
		if not bool(info.get("buildable", false)):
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
	var cat: Node2D = ANIMAL_SCENE.instantiate() as Node2D
	var start_cell: Vector2i = _road_list[randi() % _road_list.size()]
	cat.setup(species, _astar, _road_list, start_cell)
	_ysort_objects.add_child(cat)
	_animal_agents.append(cat)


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
	if _build_status_bar != null:
		_build_status_bar.visible = false
	_ground.clear_build_preview()


func _refresh_resource_hud(coins: int, fish: int, fame: int) -> void:
	if _coin_val_label != null:
		_coin_val_label.text = str(coins)
	if _fish_val_label != null:
		_fish_val_label.text = str(fish)
	if _fame_val_label != null:
		_fame_val_label.text = str(fame)
	if _resident_val_label != null:
		_resident_val_label.text = str(ResidentManager.residents.size())
	_resource_label.text = "小鱼干: %d | 鲜鱼: %d | 繁荣度: %d | 居民: %d" % [
		coins, fish, fame, ResidentManager.residents.size()
	]
	_refresh_signpost_affordability()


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
	_bridge_landmark.position = IsoGrid.grid_to_world(Vector2i(35, 22)) + Vector2(18.0, 12.0)
	_ysort_objects.add_child(_bridge_landmark)

	_bridge_sprite = Sprite2D.new()
	_bridge_sprite.position = Vector2(-8.0, -24.0)
	_bridge_sprite.scale = Vector2(0.62, 0.62)
	_bridge_sprite.visible = false
	_bridge_landmark.add_child(_bridge_sprite)

	_bridge_badge = Label.new()
	_bridge_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bridge_badge.position = Vector2(-140.0, -142.0)
	_bridge_badge.custom_minimum_size = Vector2(280.0, 52.0)
	_bridge_badge.add_theme_color_override("font_color", Color("#4A3525"))
	_bridge_badge.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_bridge_badge.add_theme_constant_override("outline_size", 5)
	_bridge_badge.add_theme_font_size_override("font_size", 18)
	_bridge_landmark.add_child(_bridge_badge)

	_update_bridge_visual()


func _update_bridge_visual() -> void:
	if _bridge_badge == null or _bridge_sprite == null:
		return
	var unlocked: bool = PackLoader.is_district_unlocked("dog_park")
	if _broken_bridge_prop != null and is_instance_valid(_broken_bridge_prop):
		_broken_bridge_prop.visible = not unlocked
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
		_bridge_hud_btn.text = "狗区 ✓" if dog_unlocked else "修断桥"
	var capy_unlocked: bool = PackLoader.is_district_unlocked("capybara_onsen")
	if _capybara_btn != null:
		_capybara_btn.text = "温泉街 ✓" if capy_unlocked else "温泉街(500)"

	for b_data in PackLoader.get_unlocked_pack_buildings():
		if _pack_build_buttons.has(b_data.building_id):
			continue
		var pack_tex_path: String = PackLoader.get_texture_path(b_data.building_id)
		var card := _add_build_card(b_data, pack_tex_path)
		_pack_build_buttons[b_data.building_id] = card


func _on_bridge_hud_btn_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	var bridge_world: Vector2 = IsoGrid.grid_to_world(Vector2i(35, 22))
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_camera, "position", bridge_world, 0.35)
	_on_east_bridge_tapped()


func _on_east_bridge_tapped() -> void:
	if PackLoader.is_district_unlocked("dog_park"):
		GameManager.show_toast("东侧木桥已修通！柯基和柴犬正顺着桥来猫猫主街串门啦~")
		return
	_open_bridge_repair_popup()


func _resize_bridge_popup() -> void:
	if _bridge_popup == null or not is_instance_valid(_bridge_popup):
		return
	var vp_w: float = get_viewport_rect().size.x
	var half_w: float = minf(430.0, (vp_w - 56.0) * 0.5)
	_bridge_popup.offset_left = -half_w
	_bridge_popup.offset_right = half_w


func _open_bridge_repair_popup() -> void:
	if _bridge_popup != null:
		_resize_bridge_popup()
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
	_bridge_popup.offset_top = -215.0
	_bridge_popup.offset_bottom = 215.0
	_resize_bridge_popup()

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	_bridge_popup.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "修复东侧断桥 · 开通汪汪公园区"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = "花费 %d 小鱼干修好东侧木桥：\n• 解锁【汪汪公园区】扩展包与大骨头烧烤摊\n• 迎接第一位跨区好友「柯基」来猫猫主街串门！" % cost
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 21)
	vbox.add_child(desc)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	var confirm_btn := Button.new()
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(0, 72)
	confirm_btn.add_theme_font_size_override("font_size", 22)
	confirm_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bridge_dog.png", 34)
	confirm_btn.text = "确认修桥 (%d)" % cost
	StorybookUI.style_cta_button(confirm_btn, "coral", 18)
	confirm_btn.pressed.connect(_on_confirm_repair_bridge)
	btn_row.add_child(confirm_btn)

	var close_btn := Button.new()
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.custom_minimum_size = Vector2(0, 72)
	close_btn.add_theme_font_size_override("font_size", 22)
	close_btn.text = "稍后再说"
	StorybookUI.style_cta_button(close_btn, "cream", 18)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		if _bridge_popup != null:
			_bridge_popup.visible = false
	)
	btn_row.add_child(close_btn)

	_hud.add_child(_bridge_popup)


func _on_confirm_repair_bridge() -> void:
	if _bridge_popup != null:
		_bridge_popup.visible = false
	if PackLoader.unlock_dog_park():
		AudioManager.play_sfx("stage_sparkle", -1.0, 0.03)
		AudioManager.play_sfx("build_place", -1.5, 0.04)
		GameManager.show_toast("东侧断桥修好啦！「柯基」摇着尾巴来串门，点「建造」可放「汪汪大骨头烧烤摊」！")
	else:
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		var cost: int = PackLoader.get_district_unlock_cost("dog_park")
		GameManager.show_toast("小鱼干不足（需要 %d 小鱼干）！先进猫咪店铺玩一局赚一点吧~" % cost)


func _on_pack_unlocked(pack_id: String) -> void:
	_on_world_districts_changed(pack_id)
	_refresh_resource_hud(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)
