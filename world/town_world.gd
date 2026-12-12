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
@onready var _water_shimmer: MeshInstance2D = $SceneryWaterShimmer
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

const Journey := preload("res://world/town_journey.gd")
var _journey: Node

signal system_menu_requested
signal placement_confirmed(instance_id: String, cell: Vector2i)
signal building_inspected(instance_id: String)

const OverlayStack := preload("res://world/town_overlays.gd")
var _overlay_layer: OverlayStack
var _instances: Dictionary = {} # instance_id -> TownBuilding
var _ambient_props: Dictionary = {} # cell -> Node2D
var _system_btn: Button
var _placement_confirm: Button
var _preview_cell := Vector2i.ZERO
var _preview_pinned := false
var _preview_key: Array = []
var _quoted_cost := -1
var _pending_ledger: Dictionary = {}
var _offline_notices: Array[Dictionary] = []
# 应用暂停和失焦分别配对。重复通知不重设起点，也不重复轮换存档。
var _app_paused := false
var _focus_lost := false
var _suspended_at := 0
var _was_paused := false
var is_new_town := false
var _town_ready := false
var _transaction_busy := false
var _income: Dictionary = {}
var _income_delay := 0.0
var _transition: ColorRect
var _transition_tween: Tween
var _active_game: Node
var _old_auto_quit: bool
var _old_back_quit: bool
var _atmosphere_overlay: Node
var _last_water_zoom: float = -1.0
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
var _neighbor_timer := 0.0
var _animal_agents: Array[Node2D] = []
var _pending_build_id: String = ""
var _toast_timer: float = 0.0

# 折叠建造抽屉 + 建造中提示条（日常收起，释放 85%+ 画面视野！）
var _build_toggle_btn: Button
var _build_drawer: PanelContainer
var _build_cards_row: HBoxContainer
var _build_status_bar: PanelContainer
var _build_status_label: Label
var _cards: Dictionary = {}
var _pack_build_buttons: Dictionary = {} # building_id -> Control

# 扩展包（东侧断桥 / 汪汪公园区）状态
var _bridge_hud_btn: Button
var _broken_bridge_prop: Node2D
var _bridge_landmark: Node2D
var _bridge_sprite: Sprite2D
var _bridge_badge: Label
var _bridge_popup: Control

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
	_old_auto_quit = get_tree().auto_accept_quit
	_old_back_quit = get_tree().quit_on_go_back
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	_overlay_layer = OverlayStack.new()
	_overlay_layer.name = "OverlayLayer"
	_overlay_layer.layer = 8
	add_child(_overlay_layer)
	_overlay_layer.blocked_changed.connect(_on_overlay_changed)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)

	_top_bar.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF8EC", 0.95), StorybookUI.COL_INK, 3, 22, 12.0, 8.0, 5))
	_bottom_bar.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFF6E4", 0.96), StorybookUI.COL_INK, 3, 24, 14.0, 10.0, 6))
	_style_toast_banner()

	_top_bar.offset_top = 10
	_top_bar.offset_bottom = 108
	_bottom_bar.offset_top = -134
	_bottom_bar.offset_bottom = -12
	_setup_hud_buttons()
	_setup_status_strip()
	_setup_build_drawer()
	_setup_build_status_bar()
	_setup_edit_action_bar()
	_connect_signals()

	_toast_label.offset_top = 298
	_toast_label.offset_bottom = 388
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_hud()
	get_viewport().size_changed.connect(_layout_hud)

	# apply_loaded_data 在还原居民和建筑前同步已解锁的扩展包目录。
	var loaded: Dictionary = SaveManager.load_game()
	is_new_town = SaveManager.load_status == "none" and not SaveManager.write_blocked
	var prev_saved_unix: int = int(loaded.get("last_saved_unix", 0))
	var saved_layout_ver: int = int(loaded.get("map_layout_version", 0))
	var raw_buildings_var: Variant = loaded.get("buildings", [])
	var raw_buildings: Array = raw_buildings_var as Array if typeof(raw_buildings_var) == TYPE_ARRAY else []

	var has_loaded_save: bool = SaveManager.apply_loaded_data(loaded)
	GameManager.placed_buildings.clear()
	_ground.set_unlocked_districts(GameManager.unlocked_districts)
	_setup_astar()

	# 按屏幕分辨率与长宽比自适应居中聚焦 48×48 中央渔港喷泉广场
	_apply_responsive_camera_framing()
	_sync_water_shimmer(true)

	if has_loaded_save:
		QuestManager.set_loading_state(true)
		var needs_v4_migration: bool = saved_layout_ver < 4
		for b_entry_var in raw_buildings:
			if typeof(b_entry_var) != TYPE_DICTIONARY:
				continue
			var b_entry: Dictionary = b_entry_var as Dictionary
			var bid: String = str(b_entry.get("building_id", ""))
			if not GameManager.building_catalog.has(bid):
				_protect_save(bid)
				continue
			var b_data: BuildingData = GameManager.building_catalog[bid] as BuildingData
			var cell := Vector2i(int(b_entry.get("x", 17)), int(b_entry.get("y", 20)))
			var iid := str(b_entry.get("instance_id", bid))
			var lv: int = int(b_entry.get("level", GameManager.get_shop_level(iid)))
			if needs_v4_migration or not _can_place_building(b_data, cell):
				cell = _migrate_legacy_cell_to_v4(bid, b_data, cell, saved_layout_ver)
			if _can_place_building(b_data, cell):
				_place_building_internal(bid, cell, true, lv, iid)
			else:
				_protect_save(bid)
		_ensure_starter_spots_present(false)
		_ensure_unlocked_anchor_buildings()
		QuestManager.set_loading_state(false)
		SynergyManager.recalculate(GameManager.placed_buildings)
		if not SaveManager.write_blocked:
			if prev_saved_unix > 0:
				_collect_offline(int(Time.get_unix_time_from_system()) - prev_saved_unix)
			_save_progress()
		if needs_v4_migration:
			GameManager.show_toast("小镇已扩建至 48×48，部分建筑已迁移到可用空地。")
		else:
			GameManager.show_toast("欢迎回到猫咪生活小镇！店铺与码头已就位，点击建筑查看经营详情~")
	else:
		QuestManager.set_loading_state(true)
		_ensure_starter_spots_present(true)
		_ensure_unlocked_anchor_buildings()
		QuestManager.set_loading_state(false)
		SynergyManager.recalculate(GameManager.placed_buildings)
		if not SaveManager.write_blocked:
			_save_progress()
		GameManager.show_toast("听，喷泉旁传来一声小小的喵……")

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
	_town_ready = true
	QuestManager.refresh_available_orders()
	_refresh_cards()
	_journey = Journey.new()
	add_child(_journey)
	_journey.setup(self)
	if SaveManager.write_blocked:
		_system_btn.text = "只读"
		_system_btn.tooltip_text = SaveManager.last_error
	if not SaveManager.recovery_message.is_empty():
		_show_toast(SaveManager.recovery_message)
		_toast_timer = 12.0


func _layout_hud() -> void:
	var extra_top: Array[Control] = [_status_strip]
	var extra_bottom: Array[Control] = [_build_drawer, _build_status_bar, _edit_action_bar]
	SafeAreaHelper.apply_to_town_hud(_top_bar, _toast_label, _bottom_bar, extra_bottom, 1040, extra_top)


func _protect_save(bid: String) -> void:
	SaveManager.write_blocked = true
	SaveManager.last_error = "无法完整恢复建筑 %s，原档已保留，暂停保存。请检查扩展包或恢复备份。" % bid
	SaveManager.recovery_message = SaveManager.last_error


func _save_progress() -> bool:
	if SaveManager.save_game():
		return true
	_show_save_failure.call_deferred()
	return false


func _show_save_failure() -> void:
	_show_toast("未保存进度 · " + SaveManager.last_error)
	_toast_timer = 8.0


func _migrate_legacy_cell_to_v4(bid: String, b_data: BuildingData, old_cell: Vector2i, prev_ver: int = 3) -> Vector2i:
	if bid == "producer_pier":
		return Vector2i(15, 31)
	if bid == "producer_supply_dock" and GameManager.unlocked_districts.has("dog_park") and not _occupied_cells.has(Vector2i(31, 31)):
		return Vector2i(31, 31)
	var offset: Vector2i = Vector2i(8, 8) if prev_ver >= 3 else Vector2i(14, 14)
	var preferred: Vector2i = old_cell + offset if prev_ver < 4 else old_cell
	var fallback: Vector2i = TownMapLayout.find_nearest_free_stage1_cell(preferred, b_data.footprint, _occupied_cells)
	if fallback.x >= 0:
		return fallback
	return TownMapLayout.find_nearest_free_stage1_cell(Vector2i(17, 20), b_data.footprint, _occupied_cells)


func _apply_responsive_camera_framing() -> void:
	# 小镇初始视觉重心落在 48×48 一阶中央渔港喷泉广场 (22, 23)，兼顾环形散步街区与月牙海湾
	_camera.position = IsoGrid.grid_to_world(Vector2i(22, 23)) + Vector2(0.0, 20.0)
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x > 0.0 and vp_size.y > 0.0:
		var ideal_zoom: float = clampf(vp_size.x / 1120.0, 0.78, 1.16)
		_camera.zoom = Vector2(ideal_zoom, ideal_zoom)
		if _camera.has_method("set_target_zoom_immediate"):
			_camera.call("set_target_zoom_immediate", ideal_zoom)
		else:
			_camera.set("_target_zoom", ideal_zoom)


func _process(delta: float) -> void:
	_schedule_neighbors(delta)
	if _water_shimmer != null and _camera != null:
		var z: float = _camera.zoom.x
		if absf(z - _last_water_zoom) > 0.005:
			_last_water_zoom = z
			_water_shimmer.call("set_camera_zoom", z)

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

	if not _pending_ledger.is_empty():
		_show_pending_ledger()
	if _income_delay > 0.0:
		_income_delay -= delta
		if _income_delay <= 0.0:
			_flush_income()


# 在引导发出值班邀请前，归还刚被派驻的席位，包括面板中暂停的居民。
func _check_reservations() -> void:
	for agent in _animal_agents:
		if is_instance_valid(agent):
			agent.check_reservation()


# 每半秒按屏幕投影分桶，每桶仅保留一位候选，密集路口也只查相邻九桶。
func _schedule_neighbors(delta: float) -> void:
	_neighbor_timer -= delta
	if _neighbor_timer > 0:
		return
	_neighbor_timer = 0.5
	# 热读档可能复用 UID，必须比较居民资源本身。
	var roster := ResidentManager.resident_instances
	var rebuild := _animal_agents.size() != roster.size()
	if not rebuild:
		for i in roster.size():
			if not is_instance_valid(_animal_agents[i]) or _animal_agents[i].resident != roster[i]:
				rebuild = true
				break
	if rebuild:
		for old in _animal_agents:
			if is_instance_valid(old):
				old.stop_visit()
				old.set_process(false)
				old.queue_free()
		_animal_agents.clear()
		for species in ResidentManager.residents:
			_spawn_cat_agent(species)

	var nearby := {}
	for agent in _animal_agents:
		if not agent.is_processing():
			agent.check_reservation()
			continue
		if not agent.can_greet():
			continue
		var bucket := Vector2i((agent.position / agent.GREET_RADIUS).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				var key := bucket + Vector2i(x, y)
				if nearby.has(key) and agent.greet(nearby[key]):
					nearby.erase(key)
					break
			if not agent.can_greet():
				break
		if agent.can_greet():
			nearby[bucket] = agent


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
			var walkable: bool = _ground.is_road(c) and not is_fountain_core and not is_windmill_core and not is_shrine_core
			_astar.set_point_solid(c, not walkable)
			if walkable:
				_road_list.append(c)
	# 实时同步给所有在街上漫步的动物，解锁新区域后小猫小狗立刻就能过桥爬石阶逛街！
	for i in range(_animal_agents.size() - 1, -1, -1):
		var ag: Node2D = _animal_agents[i]
		if not is_instance_valid(ag):
			_animal_agents.remove_at(i)
		else:
			ag.refresh_roads(_road_list)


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
		var tree: Node2D = PROP_SCRIPT.new()
		var elev: float = TownMapLayout.get_elevation(tc) if _ground.is_inside_map(tc) else 0.0
		tree.setup("prop_tree_bush", IsoGrid.grid_to_world_elev(tc, elev), 0.38, 16.0, 30.0, true)
		_ysort_objects.add_child(tree)
		_ambient_props[tc] = tree
		tree.visible = not _occupied_cells.has(tc)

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
		var lamp: Node2D = PROP_SCRIPT.new()
		var elev: float = TownMapLayout.get_elevation(lc)
		lamp.setup("prop_street_lamp", IsoGrid.grid_to_world_elev(lc, elev), 0.30, 14.0, 18.0, true)
		_ysort_objects.add_child(lamp)
		_ambient_props[lc] = lamp
		lamp.visible = not _occupied_cells.has(lc)

	# 4. 广场、北坡观景台与滨海栈道暖木长椅与纸箱
	var bench_cells: Array[Vector2i] = [
		Vector2i(20, 24), Vector2i(25, 21), Vector2i(13, 30), Vector2i(25, 30),
		Vector2i(20, 14), Vector2i(39, 21),
	]
	for bc in bench_cells:
		var bench: Node2D = PROP_SCRIPT.new()
		bench.setup("prop_cardboard_bench", IsoGrid.grid_to_world_elev(bc, TownMapLayout.get_elevation(bc)), 0.32, 16.0, 28.0, true)
		_ysort_objects.add_child(bench)
		_ambient_props[bc] = bench
		bench.visible = not _occupied_cells.has(bc)


func _sync_props() -> void:
	for cell in _ambient_props:
		_ambient_props[cell].visible = not _occupied_cells.has(cell)
	if _atmosphere_overlay != null and _atmosphere_overlay.has_method("refresh_world_lights"):
		_atmosphere_overlay.call("refresh_world_lights")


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
	# 早期可在平地建补给站。只有尚未建站的玩家在东港解锁时获得固定补给船埠。
	if GameManager.unlocked_districts.has("dog_park"):
		if not _occupied_cells.has(Vector2i(31, 31)) and (_building_nodes.get("producer_supply_dock", []) as Array).is_empty():
			if GameManager.building_catalog.has("producer_supply_dock"):
				_place_building_internal("producer_supply_dock", Vector2i(31, 31), true, GameManager.get_shop_level("producer_supply_dock"))


func _style_toast_banner() -> void:
	var sb := StorybookUI.make_panel_box(Color("#FFF8EC", 0.96), StorybookUI.COL_INK, 3, 18, 18.0, 8.0, 4)
	_toast_label.add_theme_stylebox_override("normal", sb)
	_toast_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_toast_label.add_theme_constant_override("outline_size", 0)
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _make_resource_pill(title: String, hint: String, icon_path: String, bg_color: Color) -> Label:
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.tooltip_text = title + " · " + hint
	pill.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(bg_color, StorybookUI.COL_INK, 2, 15, 8.0, 4.0, 2))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 5)
	pill.add_child(row)

	var icon_tex := StorybookUI.load_icon(icon_path, 42)
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.custom_minimum_size = Vector2(42, 42)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon_rect)

	var values := VBoxContainer.new()
	values.mouse_filter = Control.MOUSE_FILTER_IGNORE
	values.add_theme_constant_override("separation", 0)
	row.add_child(values)
	var caption := Label.new()
	caption.text = title
	caption.add_theme_font_size_override("font_size", 26)
	caption.add_theme_color_override("font_color", StorybookUI.COL_INK)
	values.add_child(caption)
	var val_lbl := Label.new()
	val_lbl.text = "0"
	val_lbl.clip_text = true
	val_lbl.custom_minimum_size.x = 96
	values.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	val_lbl.add_theme_font_size_override("font_size", 32)
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	values.add_child(val_lbl)

	_top_hbox.add_child(pill)
	return val_lbl


func _setup_hud_buttons() -> void:
	# 顶部一行容纳时间、四类资源、音乐和系统入口。
	_resource_label.visible = false
	_coin_val_label = _make_resource_pill("小鱼干", "建造、升级和扩建时使用", "res://assets/textures/ui/icon_coin_fish.png", Color("#FFF1CF"))
	_fish_val_label = _make_resource_pill("鲜鱼", "从码头钓取，可用于料理", "res://assets/textures/ui/icon_fresh_fish.png", Color("#E4F5FA"))
	_fame_val_label = _make_resource_pill("繁荣度", "提升繁荣度，解锁更多区域", "res://assets/textures/ui/icon_fame_star.png", Color("#FDF0DC"))
	_resident_val_label = _make_resource_pill("居民", "在图鉴中查看居民和派驻情况", "res://assets/textures/ui/icon_cat_paw.png", Color("#FCEAEF"))

	_top_hbox.add_theme_constant_override("separation", 6)
	_system_btn = Button.new()
	_system_btn.name = "SystemMenu"
	_system_btn.custom_minimum_size = Vector2(140, 125)
	_system_btn.text = "菜单"
	_system_btn.tooltip_text = "系统菜单"
	_system_btn.add_theme_font_size_override("font_size", 30)
	StorybookUI.style_cta_button(_system_btn, "cream", 15)
	_system_btn.pressed.connect(_open_system_menu)
	_top_hbox.add_child(_system_btn)

	# 修桥后复用最后一个按钮进入区域扩建。
	_dock_row.add_theme_constant_override("separation", 8)

	_build_toggle_btn = Button.new()
	_build_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_toggle_btn.custom_minimum_size = Vector2(0, 134)
	_build_toggle_btn.add_theme_font_size_override("font_size", 30)
	_build_toggle_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_hammer_build.png", 28)
	_build_toggle_btn.text = "建造"
	StorybookUI.style_cta_button(_build_toggle_btn, "coral", 17)
	_build_toggle_btn.pressed.connect(_on_build_drawer_toggle)
	_dock_row.add_child(_build_toggle_btn)

	var warehouse_btn := Button.new()
	warehouse_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warehouse_btn.custom_minimum_size = Vector2(0, 134)
	warehouse_btn.add_theme_font_size_override("font_size", 30)
	warehouse_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_fresh_fish.png", 28)
	warehouse_btn.text = "仓库"
	StorybookUI.style_cta_button(warehouse_btn, "cream", 17)
	warehouse_btn.pressed.connect(_on_warehouse_button_pressed)
	_dock_row.add_child(warehouse_btn)

	var roster_btn := Button.new()
	roster_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_btn.custom_minimum_size = Vector2(0, 134)
	roster_btn.add_theme_font_size_override("font_size", 30)
	roster_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_cat_paw.png", 28)
	roster_btn.text = "图鉴"
	StorybookUI.style_cta_button(roster_btn, "gold", 17)
	roster_btn.pressed.connect(_on_roster_button_pressed)
	_dock_row.add_child(roster_btn)

	_edit_toggle_btn = Button.new()
	_edit_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_toggle_btn.custom_minimum_size = Vector2(0, 134)
	_edit_toggle_btn.add_theme_font_size_override("font_size", 30)
	_edit_toggle_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bell_serve.png", 28)
	_edit_toggle_btn.text = "整理"
	StorybookUI.style_cta_button(_edit_toggle_btn, "wood", 17)
	_edit_toggle_btn.pressed.connect(_on_edit_toggle_pressed)
	_dock_row.add_child(_edit_toggle_btn)

	_bridge_hud_btn = Button.new()
	_bridge_hud_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bridge_hud_btn.custom_minimum_size = Vector2(0, 134)
	_bridge_hud_btn.add_theme_font_size_override("font_size", 30)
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
	_status_strip.offset_top = 166
	_status_strip.offset_bottom = 278
	_status_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_strip.add_theme_constant_override("separation", 10)
	_status_strip.mouse_filter = Control.MOUSE_FILTER_PASS
	_hud.add_child(_status_strip)

	_time_weather_badge = TIME_BADGE_SCRIPT.new() as Button
	_time_weather_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_time_weather_badge.call("set_overlay_parent", _overlay_layer)
	_top_hbox.add_child(_time_weather_badge)
	_top_hbox.move_child(_time_weather_badge, 1)
	_time_weather_badge.custom_minimum_size = Vector2(238, 124)
	_time_weather_badge.add_theme_font_size_override("font_size", 23)
	_time_weather_badge.ledger_opened.connect(func(_panel: Control) -> void:
		_pending_ledger = {}
	)

	_goal_tracker_strip = GOAL_STRIP_SCRIPT.new() as PanelContainer
	_goal_tracker_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_goal_tracker_strip.connect("open_board_requested", _on_open_quest_board)
	_status_strip.add_child(_goal_tracker_strip)

	_event_banner = EVENT_BANNER_SCRIPT.new() as PanelContainer
	_event_banner.name = "EventBanner"
	_event_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_banner.connect("vip_focus_requested", _on_vip_focus_requested)
	_status_strip.add_child(_event_banner)
	for strip in [_goal_tracker_strip, _event_banner]:
		for caption: Label in strip.find_children("*", "Label", true, false):
			if caption.clip_text:
				caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				caption.max_lines_visible = 3
				caption.size_flags_vertical = Control.SIZE_FILL
				caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				caption.add_theme_font_size_override("font_size", 26)
		for button in strip.find_children("*", "Button", true, false):
			button.custom_minimum_size.y = 108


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
	_build_drawer.offset_top = -548
	_build_drawer.offset_bottom = -190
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
	title.text = "街区布置"
	title.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title.add_theme_font_size_override("font_size", 30)
	header.add_child(title)

	_expand_btn = Button.new()
	_expand_btn.custom_minimum_size = Vector2(124, 114)
	_expand_btn.add_theme_font_size_override("font_size", 30)
	_expand_btn.text = "扩建土地"
	StorybookUI.style_cta_button(_expand_btn, "gold", 12)
	_expand_btn.pressed.connect(_on_expand_town_pressed)
	header.add_child(_expand_btn)

	_capybara_btn = Button.new()
	_capybara_btn.custom_minimum_size = Vector2(138, 114)
	_capybara_btn.add_theme_font_size_override("font_size", 30)
	_capybara_btn.text = "水豚温泉街"
	StorybookUI.style_cta_button(_capybara_btn, "mint", 12)
	_capybara_btn.pressed.connect(_on_capybara_pack_pressed)
	header.add_child(_capybara_btn)

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(110, 114)
	close_btn.add_theme_font_size_override("font_size", 30)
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
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(scroll)

	_build_cards_row = HBoxContainer.new()
	_build_cards_row.add_theme_constant_override("separation", 12)
	scroll.add_child(_build_cards_row)

	for bid in ["decor_bench", "decor_flowers", "decor_lanterns", "decor_cat_tree", "housing_cat_house", "producer_garden", "producer_supply_dock", "shop_cat_meal", "shop_grooming", "shop_grilled_fish", "shop_massage", "shop_catnip_cafe"]:
		var data: BuildingData = GameManager.building_catalog.get(bid) as BuildingData
		if data != null:
			_add_build_card(data, "res://assets/textures/buildings/%s.png" % bid)


func _add_build_card(data: BuildingData, tex_path: String) -> Control:
	var bid: String = data.building_id
	var card_btn := Button.new()
	card_btn.custom_minimum_size = Vector2(226, 176)
	card_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	card_btn.add_theme_font_size_override("font_size", 25)
	if tex_path != "":
		card_btn.icon = StorybookUI.load_icon(tex_path, 74)
	_cards[bid] = card_btn
	StorybookUI.style_cta_button(card_btn, "cream", 18)
	card_btn.pressed.connect(_start_build.bind(bid))
	_build_cards_row.add_child(card_btn)
	return card_btn


func _build_available(data: BuildingData) -> bool:
	if data == null:
		return false
	if not data.district_id.is_empty() and not GameManager.unlocked_districts.has(data.district_id):
		return false
	return not "req_level" in data or QuestManager.get_mayor_rank_level() >= int(data.get("req_level"))


func _refresh_cards() -> void:
	for bid in _cards:
		var data := GameManager.building_catalog.get(bid) as BuildingData
		var card: Button = _cards[bid]
		card.visible = data != null
		if data != null:
			card.disabled = not _build_available(data)
			card.text = "%s\n%d 小鱼干" % [data.display_name, GameManager.get_build_cost(bid)]


func _start_build(bid: String) -> void:
	var data := GameManager.building_catalog.get(bid) as BuildingData
	if not _build_available(data) or not is_town_interactive():
		return
	AudioManager.play_sfx("ui_click")
	_exit_edit_mode(false)
	_cancel_build_mode()
	_build_drawer.hide()
	_pending_build_id = bid
	_build_status_bar.show()
	_placement_confirm.text = "确认建造"
	_build_status_label.text = "%s · %d 小鱼干\n点选空地，拖动建筑调整位置" % [data.display_name, GameManager.get_build_cost(bid)]
	_placement_confirm.disabled = true


func _setup_build_status_bar() -> void:
	_build_status_bar = PanelContainer.new()
	_build_status_bar.visible = false
	_build_status_bar.anchor_left = 0.0
	_build_status_bar.anchor_right = 1.0
	_build_status_bar.anchor_top = 1.0
	_build_status_bar.anchor_bottom = 1.0
	_build_status_bar.offset_left = 20.0
	_build_status_bar.offset_right = -20.0
	_build_status_bar.offset_top = -336
	_build_status_bar.offset_bottom = -190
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
	_build_status_label.add_theme_font_size_override("font_size", 30)
	_build_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_build_status_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_build_status_label)

	_placement_confirm = Button.new()
	_placement_confirm.name = "ConfirmPlacement"
	_placement_confirm.custom_minimum_size = Vector2(168, 100)
	_placement_confirm.text = "确认建造"
	_placement_confirm.add_theme_font_size_override("font_size", 30)
	StorybookUI.style_cta_button(_placement_confirm, "gold", 14)
	_placement_confirm.pressed.connect(_confirm_placement)
	row.add_child(_placement_confirm)

	var cancel_btn := Button.new()
	cancel_btn.custom_minimum_size = Vector2(144, 100)
	cancel_btn.add_theme_font_size_override("font_size", 30)
	cancel_btn.text = "取消"
	StorybookUI.style_cta_button(cancel_btn, "danger", 14)
	cancel_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		if _is_moving_building:
			_clear_edit_selection()
		else:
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
	_edit_action_bar.offset_top = -310
	_edit_action_bar.offset_bottom = -190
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
	_edit_info_label.add_theme_font_size_override("font_size", 30)
	vbox.add_child(_edit_info_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	_edit_move_btn = Button.new()
	_edit_move_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_move_btn.custom_minimum_size = Vector2(0, 124)
	_edit_move_btn.add_theme_font_size_override("font_size", 30)
	_edit_move_btn.text = "移动建筑"
	StorybookUI.style_cta_button(_edit_move_btn, "mint", 15)
	_edit_move_btn.pressed.connect(_on_move_selected_pressed)
	btn_row.add_child(_edit_move_btn)

	_edit_demolish_btn = Button.new()
	_edit_demolish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_demolish_btn.custom_minimum_size = Vector2(0, 124)
	_edit_demolish_btn.add_theme_font_size_override("font_size", 30)
	_edit_demolish_btn.text = "拆除返还50%"
	StorybookUI.style_cta_button(_edit_demolish_btn, "danger", 15)
	_edit_demolish_btn.pressed.connect(_on_demolish_selected_pressed)
	btn_row.add_child(_edit_demolish_btn)

	var edit_cancel_btn := Button.new()
	edit_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_cancel_btn.custom_minimum_size = Vector2(0, 124)
	edit_cancel_btn.add_theme_font_size_override("font_size", 30)
	edit_cancel_btn.text = "取消"
	StorybookUI.style_cta_button(edit_cancel_btn, "cream", 15)
	edit_cancel_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		_clear_edit_selection()
	)
	btn_row.add_child(edit_cancel_btn)


func _connect_signals() -> void:
	_camera.world_tapped.connect(_on_world_tapped)
	_camera.world_hovered.connect(_on_world_hovered)
	_camera.placement_dragged.connect(_on_world_tapped)
	_camera.placement_anchor = _placement_anchor
	SynergyManager.synergies_updated.connect(_refresh_preview)
	MiniGameBridge.launch_failed.connect(_on_launch_failed)
	MiniGameBridge.shift_settled.connect(_on_shift_settled)
	EconomyManager.resources_changed.connect(_refresh_resource_hud)
	ResidentManager.resident_added.connect(_on_resident_added)
	ResidentManager.manual_assignment_changed.connect(_check_reservations)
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
	if _build_drawer.visible:
		_refresh_cards()


func _on_warehouse_button_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	if not is_town_interactive():
		return
	var panel: Control = WAREHOUSE_SCRIPT.new() as Control
	_overlay_layer.add_child(panel)


func _on_open_quest_board() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	if not is_town_interactive():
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


func _on_building_shortage_changed(instance_id: String, shortage_text: String) -> void:
	var b_node: Node2D = _instances.get(instance_id)
	if is_instance_valid(b_node):
		b_node.set_shortage_text(shortage_text)


func _sync_all_shortage_badges() -> void:
	for iid in _instances:
		_on_building_shortage_changed(iid, GameManager.get_building_shortage_text(iid))
		_on_fever_updated(iid, float(GameManager.fever_timers.get(iid, 0.0)))


func _on_day_ended(summary: Dictionary) -> void:
	if QuestManager != null and TimeWeatherManager != null:
		QuestManager.refresh_daily_orders_for_day(TimeWeatherManager.day_number)
	_save_progress()
	_pending_ledger = summary.duplicate(true)
	_show_pending_ledger()


func _show_pending_ledger() -> void:
	if not is_town_idle() or _pending_ledger.is_empty():
		return
	var panel: Control = LEDGER_PANEL_SCRIPT.new()
	panel.setup(_pending_ledger)
	_pending_ledger = {}
	_overlay_layer.add_child(panel)


func _on_mayor_rank_changed(new_level: int, title: String) -> void:
	AudioManager.play_sfx("stage_sparkle", -1.0, 0.03)
	GameManager.show_toast("恭喜晋升镇长 Lv.%d「%s」！" % [new_level, title])
	_refresh_signpost_affordability()
	_refresh_cards()
	_refresh_preview()


func _on_expand_town_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_build_drawer.visible = false
	_cancel_build_mode()
	_exit_edit_mode(false)
	if not is_town_interactive():
		return
	var popup: Control = EXPAND_POPUP_SCRIPT.new() as Control
	var mayor_lv: int = QuestManager.get_mayor_rank_level() if QuestManager != null else 1
	popup.call("setup_districts", GameManager.unlocked_districts, mayor_lv)
	popup.connect("district_unlock_requested", _on_district_unlock_requested)
	_overlay_layer.add_child(popup)


# 所有入口只信任目录里的实时条件，不信任按钮显示的旧价格或调用者传入的等级。
func _on_district_unlock_requested(district_id: String, _cost: int = 0, _req_level: int = 0) -> void:
	var rule := TownMapLayout.get_stage_def(district_id)
	if _transaction_busy or rule.is_empty() or GameManager.unlocked_districts.has(district_id):
		return
	var cost := int(rule["cost"])
	var req_level := int(rule["req_level"])
	if QuestManager.get_mayor_rank_level() < req_level:
		GameManager.show_toast("镇长达到 Lv.%d 后可解锁此区域" % req_level)
		return
	if EconomyManager.coins < cost:
		GameManager.show_toast("解锁还差 %d 小鱼干" % (cost - EconomyManager.coins))
		return
	_transaction_busy = true
	var unlocked_ok := false
	var has_pack := PackLoader.get_all_district_ids().has(district_id)
	if has_pack or district_id in ["dog_park", "capybara_onsen"]:
		# 扩展包负责扣款、居民和授权，同步信号在下方统一刷新。
		if has_pack and PackLoader.get_district_unlock_cost(district_id) == cost:
			unlocked_ok = PackLoader.unlock_district(district_id)
	elif EconomyManager.spend_coins(cost):
		GameManager.unlocked_districts.append(district_id)
		EconomyManager.add_fame(40)
		unlocked_ok = true
	if unlocked_ok:
		_on_world_districts_changed(district_id)
	_transaction_busy = false
	_refresh_preview()
	if not unlocked_ok:
		GameManager.show_toast("未能开通区域，请检查扩展包后重试")
		return
	AudioManager.play_sfx("stage_sparkle", -1.0, 0.03)
	AudioManager.play_sfx("build_place", -1.0, 0.04)
	_save_progress()

	var st_title: String = str(rule.get("title", district_id))
	GameManager.show_toast("云雾散开！成功解锁「%s」新区域与专属地标锚点~" % st_title)

	# 镜头温柔平移至新解锁区域入口庆祝
	var focus_cell: Vector2i = rule.get("signpost_cell", Vector2i(22, 22)) as Vector2i
	var focus_pos: Vector2 = IsoGrid.grid_to_world_elev(focus_cell, TownMapLayout.get_elevation(focus_cell))
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_camera, "position", focus_pos, 0.45)


func _sync_water_shimmer(immediate: bool = false) -> void:
	if _water_shimmer == null:
		return
	_water_shimmer.call("rebuild_for_districts", GameManager.unlocked_districts)
	if TimeWeatherManager != null:
		_water_shimmer.call("set_phase_style", TimeWeatherManager.current_phase_id, TimeWeatherManager.current_weather, immediate)
	if _camera != null:
		_last_water_zoom = _camera.zoom.x
		_water_shimmer.call("set_camera_zoom", _last_water_zoom)


func _on_world_districts_changed(_district_id: String = "") -> void:
	_ground.set_unlocked_districts(GameManager.unlocked_districts)
	_sync_water_shimmer(false)
	_setup_astar()
	_ensure_unlocked_anchor_buildings()
	_sync_world_anchors()
	_sync_region_signposts()
	SynergyManager.recalculate(GameManager.placed_buildings)
	if _atmosphere_overlay != null and _atmosphere_overlay.has_method("refresh_world_lights"):
		_atmosphere_overlay.call("refresh_world_lights")
	_update_bridge_visual()
	_refresh_pack_hud_controls()
	_refresh_preview()


func _on_capybara_pack_pressed() -> void:
	if not is_town_interactive() or PackLoader.is_district_unlocked("capybara_onsen"):
		return
	AudioManager.play_sfx("ui_click")
	_build_drawer.hide()
	var rule := TownMapLayout.get_stage_def("capybara_onsen")
	_overlay_layer.confirm("开通%s" % rule.title, "需要镇长 Lv.%d 和 %d 小鱼干。%s" % [rule.req_level, rule.cost, rule.summary],
		"确认开通", _on_district_unlock_requested.bind("capybara_onsen"))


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
	if not is_town_idle():
		return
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
	_edit_move_btn.disabled = _is_fixed(b_node)
	_edit_demolish_btn.disabled = not _may_demolish(b_node)
	if _edit_move_btn.disabled:
		_edit_info_label.text += " · 固定地标"
	_ground.set_build_preview(b_node.get_occupied_cells(), true)


func _clear_edit_selection() -> void:
	if _selected_edit_building != null and is_instance_valid(_selected_edit_building):
		_selected_edit_building.modulate = Color.WHITE
	_selected_edit_building = null
	_is_moving_building = false
	_cancel_build_mode()
	if _edit_action_bar != null:
		_edit_action_bar.visible = false
	_ground.clear_build_preview()


func _is_fixed(node: Node2D) -> bool:
	return node.data.building_id == "producer_pier" or (node.data.building_id == "producer_supply_dock" and node.grid_origin == Vector2i(31, 31))


func _may_demolish(node: Node2D) -> bool:
	if not is_instance_valid(node) or _is_fixed(node):
		return false
	var bid: String = node.data.building_id
	return not (bid in CORE_BUILDING_IDS and _building_nodes[bid].size() <= 1)


func _on_move_selected_pressed() -> void:
	if not is_instance_valid(_selected_edit_building) or _is_fixed(_selected_edit_building):
		return
	AudioManager.play_sfx("ui_click")
	_is_moving_building = true
	_selected_edit_building.modulate = Color(1, 1, 1, 0.28)
	_edit_action_bar.hide()
	_build_status_bar.show()
	_preview_pinned = true
	_update_preview(_selected_edit_building.grid_origin)


func _on_demolish_selected_pressed() -> void:
	if not _may_demolish(_selected_edit_building) or _is_moving_building or not is_town_interactive():
		return
	var data: BuildingData = _selected_edit_building.data
	var refund := floori(data.build_cost * 0.5)
	_overlay_layer.confirm("拆除「%s」？" % data.display_name,
		"返还 %d 小鱼干（基础造价的 50%%）。驻店员工将离岗，建筑等级不会保留。此操作无法撤回。" % refund,
		"确认拆除", _demolish.bind(_selected_edit_building, refund), true)


func _demolish(b_node: Node2D, refund: int) -> void:
	if not _may_demolish(b_node) or b_node != _selected_edit_building or _transaction_busy:
		return
	var b_data: BuildingData = b_node.data
	var bid := b_data.building_id
	_transaction_busy = true
	if not GameManager.remove_building(bid, b_node.grid_origin):
		_transaction_busy = false
		GameManager.show_toast("建筑状态已改变，请重新选择")
		return
	for c in b_node.get_occupied_cells():
		_occupied_cells.erase(c)
	_building_nodes[bid].erase(b_node)
	_instances.erase(b_node.instance_id)
	_clear_edit_selection()
	_puff(b_node.position)
	b_node.hide()
	b_node.queue_free()
	_sync_props()
	if refund > 0:
		EconomyManager.add_coins(refund, "refund")
	_transaction_busy = false
	AudioManager.play_sfx("coin_earn", -1.5, 0.05)
	_save_progress()
	GameManager.show_toast("已拆除「%s」，返还 %d 小鱼干" % [b_data.display_name, refund])


func _can_move_building_to(b_node: Node2D, origin_cell: Vector2i) -> bool:
	if _is_fixed(b_node) or origin_cell == b_node.grid_origin:
		return false
	return _can_place_building(b_node.data, origin_cell, b_node)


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
	if not GameManager.move_building(b_data.building_id, old_origin, new_origin):
		GameManager.show_toast("移动未完成，请重新选择")
		return
	for c in b_node.get_occupied_cells():
		if _occupied_cells.get(c) == b_node:
			_occupied_cells.erase(c)

	b_node.setup(b_data, new_origin, b_node.level)
	for c in b_node.get_occupied_cells():
		_occupied_cells[c] = b_node

	_sync_props()
	_puff(b_node.position)
	b_node.play_tap_bounce()
	AudioManager.play_sfx("build_place", -1.0, 0.03)
	_save_progress()
	_clear_edit_selection()
	placement_confirmed.emit(b_node.instance_id, new_origin)
	GameManager.show_toast("已将「%s」移动到新位置！" % b_data.display_name)


func _placement_anchor(point: Vector2) -> Variant:
	if _build_status_bar.visible and _ground.preview_contains(point):
		return IsoGrid.grid_to_world_elev(_preview_cell, TownMapLayout.get_elevation(_preview_cell))
	return null


func _on_world_hovered(point: Vector2) -> void:
	if _build_status_bar.visible and not _preview_pinned and is_town_interactive():
		_update_preview(IsoGrid.world_to_grid_smart(point))


func _refresh_preview() -> void:
	if not _transaction_busy and _build_status_bar != null and _build_status_bar.visible and not _preview_key.is_empty():
		_preview_key.clear()
		_update_preview(_preview_cell)


func _update_preview(cell: Vector2i) -> void:
	var moving := _is_moving_building and is_instance_valid(_selected_edit_building)
	var data: BuildingData = _selected_edit_building.data if moving else GameManager.building_catalog.get(_pending_build_id)
	if data == null:
		return
	var cost := 0 if moving else GameManager.get_build_cost(data.building_id)
	var key := [cell, data.building_id, data.footprint, moving, _preview_pinned, cost, EconomyManager.coins >= cost]
	if key == _preview_key:
		return
	_preview_key = key
	_quoted_cost = cost
	_preview_cell = cell
	var valid := _can_move_building_to(_selected_edit_building, cell) if moving else _can_place_building(data, cell)
	var hint := "需选择已开放的平整空地"
	if moving and cell == _selected_edit_building.grid_origin:
		hint = "拖动建筑或点选新位置"
	elif not moving and not _build_available(data):
		valid = false
		hint = "尚未解锁此建筑"
	elif cost < 0 or EconomyManager.coins < cost:
		valid = false
		hint = "小鱼干不足"
	elif valid:
		var combos: Array[Dictionary]
		if moving:
			combos = SynergyManager.preview_synergies_at(data.building_id, cell, GameManager.placed_buildings, _selected_edit_building.grid_origin)
		else:
			combos = SynergyManager.preview_synergies_at(data.building_id, cell, GameManager.placed_buildings)
		var names: Array[String] = []
		for combo in combos:
			names.append("%s +%d%%" % [combo.name, roundi(float(combo.bonus) * 100)])
		hint = " · ".join(names) if not names.is_empty() else "可放置 · 无额外商圈加成"
		if not _preview_pinned:
			hint = "点击选定 · " + hint
	_ground.set_build_preview(_get_footprint_cells(cell, data.footprint), valid, data)
	_build_status_label.text = "%s · %s\n%s" % [data.display_name, "移动" if moving else "%d 小鱼干" % cost, hint]
	_placement_confirm.text = "确认移动" if moving else "确认建造"
	_placement_confirm.disabled = not valid or not _preview_pinned


func _confirm_placement() -> void:
	if not is_town_interactive() or not _preview_pinned or _camera.has_active_gesture():
		return
	if _is_moving_building:
		_try_commit_building_move(_preview_cell)
		return
	var bid := _pending_build_id
	var data := GameManager.building_catalog.get(bid) as BuildingData
	if not _build_available(data) or not _can_place_building(data, _preview_cell):
		_refresh_preview()
		return
	var cost := GameManager.get_build_cost(bid)
	if cost < 0 or _preview_key.is_empty() or cost != _quoted_cost:
		_refresh_preview()
		GameManager.show_toast("价格已变更，请重新确认")
		return
	_transaction_busy = true
	if not EconomyManager.spend_coins(cost):
		_transaction_busy = false
		_refresh_preview()
		GameManager.show_toast("小鱼干不足，请先经营店铺")
		return
	var cell := _preview_cell
	_cancel_build_mode()
	_place_building_internal(bid, cell, false)
	GameManager.reward_first_build(bid)
	_transaction_busy = false
	_sync_props()
	AudioManager.play_sfx("build_place", -1.0, 0.03)
	_save_progress()
	GameManager.show_toast("建成了「%s」！" % data.display_name)
	placement_confirmed.emit(_occupied_cells[cell].instance_id, cell)


func _building_at(point: Vector2) -> Node2D:
	var front: Node2D = null
	for node: Node2D in _instances.values():
		if not node.is_visible_in_tree() or node.is_queued_for_deletion():
			continue
		if front != null and (node.position.y < front.position.y or (node.position.y == front.position.y and node.get_index() < front.get_index())):
			continue
		if node.hit_test(point):
			front = node
	return front


func _on_world_tapped(world_pos: Vector2) -> void:
	if not is_town_interactive():
		return
	if _build_drawer.visible:
		_build_drawer.hide()
		return
	var cell: Vector2i = IsoGrid.world_to_grid_smart(world_pos)
	if _pending_build_id != "" or _is_moving_building:
		_preview_pinned = true
		_update_preview(cell)
		return
	var hit := _building_at(world_pos)
	if _edit_mode:
		if hit == null:
			hit = _occupied_cells.get(cell)
		if hit != null:
			_select_building_for_edit(hit)
		else:
			_clear_edit_selection()
		return

	# 检查是否点击了未解锁区域的桥头/石阶浮动路标
	for sp_node in _region_signposts:
		if is_instance_valid(sp_node) and sp_node.has_method("is_point_inside") and bool(sp_node.call("is_point_inside", world_pos)):
			sp_node.call("play_tap_bounce")
			AudioManager.play_sfx("ui_click")
			var dist_id: String = str(sp_node.get("district_id"))
			if dist_id == "dog_park":
				_on_east_bridge_tapped()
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

	var animal: Node2D = null
	for candidate in _animal_agents:
		if not is_instance_valid(candidate) or not candidate.is_point_inside(world_pos):
			continue
		if hit != null and hit.position.y > candidate.position.y:
			continue
		if animal == null or candidate.position.y > animal.position.y:
			animal = candidate
	if animal != null and animal.resident != null:
		_journey.show_resident(animal)
		animal.check_reservation()
		return

	if hit != null:
		hit.play_tap_bounce()
		_interact_with_building(hit)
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
	var salons: Array = _building_nodes.get(ctx.building_id, [])
	if not salons.is_empty():
		ctx.instance_id = salons.front().instance_id
	ctx.building_level = GameManager.get_shop_level(ctx.instance_id)
	ctx.available_fish = EconomyManager.fish
	ctx.trigger_reason = "stray_rescue"
	ctx.target_species_id = sp.species_id if sp != null else ""
	var assigned: SpeciesData = ResidentManager.get_assigned_species(ctx.instance_id)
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
	_active_game = null
	_on_overlay_changed(_overlay_layer.get_child_count() > 0)
	_fade_transition()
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


func _collect_offline(elapsed_sec: int) -> void:
	if elapsed_sec < 60:
		return
	var calc: Dictionary = GameManager.calculate_offline_earnings(elapsed_sec)
	var earned_coins: int = int(calc.get("coins", 0))
	var earned_fish: int = int(calc.get("fish", 0))
	var was_capped: bool = bool(calc.get("was_capped", false))
	if earned_coins <= 0 and earned_fish <= 0:
		return
	if earned_coins > 0:
		EconomyManager.add_coins(earned_coins, "offline")
	if earned_fish > 0:
		earned_fish = EconomyManager.add_fish(earned_fish)

	var overflow := maxi(0, int(calc.get("fish", 0)) - earned_fish)
	TimeWeatherManager.record_daily_income("", earned_coins, earned_fish)
	SaveManager.story["offline"] = {"coins": earned_coins, "fish": earned_fish, "overflow": overflow, "day": TimeWeatherManager.day_number}
	_offline_notices.append({"elapsed": elapsed_sec, "coins": earned_coins, "fish": earned_fish, "capped": was_capped, "overflow": overflow})


func has_pending_offline() -> bool:
	return not _offline_notices.is_empty()


func show_pending_offline() -> void:
	if not is_town_idle() or _offline_notices.is_empty():
		return
	var notice: Dictionary = _offline_notices.pop_front()
	var popup: Control = OFFLINE_POPUP_SCRIPT.new()
	popup.setup(notice.elapsed, notice.coins, notice.fish, notice.capped, notice.overflow)
	_overlay_layer.add_child(popup)


func _interact_with_building(b_node: Node2D) -> void:
	if not is_town_interactive() or not is_instance_valid(b_node):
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
	building_inspected.emit(b_node.instance_id)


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
	ctx.instance_id = b_node.instance_id
	ctx.building_name = b_data.display_name
	ctx.building_level = b_node.level
	ctx.available_fish = EconomyManager.fish
	var assigned: SpeciesData = ResidentManager.get_assigned_species(ctx.instance_id)
	if assigned != null:
		ctx.assigned_staff_ids = [assigned.species_id]
	MiniGameBridge.launch_minigame(ctx)


func _on_inspector_harvest_requested(b_node: Node2D) -> void:
	if b_node == null or not is_instance_valid(b_node):
		return
	var b_data: BuildingData = b_node.data
	if b_data == null:
		return
	var res: Dictionary = GameManager.harvest_producer(b_node.instance_id)
	if bool(res.get("ok", false)):
		b_node.play_tap_bounce()
		AudioManager.play_sfx("coin_earn", -1.0, 0.04)
		_save_progress()
	else:
		AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
	GameManager.show_toast(str(res.get("message", "")))


func _on_minigame_requested(ctx: MiniGameContext) -> void:
	var data := GameManager.building_catalog.get(ctx.building_id) as BuildingData
	if data == null or data.minigame_scene_path.is_empty() or not ResourceLoader.exists(data.minigame_scene_path):
		MiniGameBridge.abort_launch()
		return
	var packed := load(data.minigame_scene_path) as PackedScene
	var game := packed.instantiate() if packed != null and packed.can_instantiate() else null
	if game == null or not game.has_method("start_with_context"):
		if game != null:
			game.free()
		MiniGameBridge.abort_launch()
		return
	_active_game = game
	_on_overlay_changed(true)
	_minigame_layer.add_child(game)
	game.tree_exited.connect(_on_game_exited.bind(ctx.shift_id), CONNECT_ONE_SHOT)
	game.call("start_with_context", ctx)
	_fade_transition()


func _on_game_exited(shift_id: int) -> void:
	if not is_inside_tree():
		return
	if MiniGameBridge.current != null and MiniGameBridge.current.shift_id == shift_id:
		MiniGameBridge.abort_launch()


func _on_launch_failed(_reason: String) -> void:
	_active_rescue_stray = null
	if is_instance_valid(_active_game) and _active_game.is_inside_tree():
		_active_game.queue_free()
	_active_game = null
	_on_overlay_changed(_overlay_layer.get_child_count() > 0)


func _on_shift_settled(_result: MiniGameResult, saved: bool) -> void:
	if not saved:
		_show_save_failure.call_deferred()


func _fade_transition() -> void:
	if _transition == null:
		var layer := CanvasLayer.new()
		layer.layer = 11
		add_child(layer)
		_transition = ColorRect.new()
		_transition.color = Color("#FFF2DC")
		_transition.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_transition.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_transition)
	if _transition_tween != null:
		_transition_tween.kill()
	_transition.modulate.a = 0.0
	_transition_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_transition_tween.tween_property(_transition, "modulate:a", 0.75, 0.09)
	_transition_tween.tween_property(_transition, "modulate:a", 0.0, 0.20)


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
		if b_data == null:
			continue
		if not _can_place_building(b_data, cell):
			cell = _migrate_legacy_cell_to_v4(bid, b_data, cell, 4)
		if _can_place_building(b_data, cell):
			_place_building_internal(bid, cell, true, GameManager.get_shop_level(bid))
		else:
			_protect_save(bid)


func _place_building_internal(building_id: String, origin_cell: Vector2i, is_free_init: bool, b_level: int = 1, instance_id: String = "") -> void:
	var b_data: BuildingData = GameManager.building_catalog[building_id] as BuildingData
	var b_node: Node2D = BUILDING_SCRIPT.new()
	b_node.setup(b_data, origin_cell, b_level)
	_ysort_objects.add_child(b_node)
	for c in b_node.get_occupied_cells():
		_occupied_cells[c] = b_node
	if not _building_nodes.has(building_id):
		_building_nodes[building_id] = []
	(_building_nodes[building_id] as Array).append(b_node)
	var entry := GameManager.register_building(building_id, origin_cell, b_level, instance_id, is_free_init)
	b_node.instance_id = entry["instance_id"]
	_instances[b_node.instance_id] = b_node
	if not is_free_init:
		b_node.play_tap_bounce()
		_puff(b_node.position)


func _can_place_building(b_data: BuildingData, origin_cell: Vector2i, moving: Node2D = null) -> bool:
	var cells: Array[Vector2i] = _get_footprint_cells(origin_cell, b_data.footprint)
	var base_elev: float = TownMapLayout.get_elevation(origin_cell)
	for c in cells:
		if not _ground.is_inside_map(c):
			return false
		if _occupied_cells.has(c) and _occupied_cells[c] != moving:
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
		if not TownMapLayout.is_anchor_cell(c).is_empty():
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
	if _animal_agents.size() < ResidentManager.resident_instances.size():
		cat.bind_resident(ResidentManager.resident_instances[_animal_agents.size()])
	_ysort_objects.add_child(cat)
	_animal_agents.append(cat)


func _on_resident_added(species: SpeciesData) -> void:
	_spawn_cat_agent(species)
	_refresh_resource_hud(EconomyManager.coins, EconomyManager.fish, EconomyManager.fame)


func _on_fever_updated(instance_id: String, remaining_sec: float) -> void:
	var node: Node2D = _instances.get(instance_id)
	if is_instance_valid(node):
		node.set_fever(remaining_sec > 0.0)


func _on_shop_level_changed(instance_id: String, new_level: int) -> void:
	var node: Node2D = _instances.get(instance_id)
	if is_instance_valid(node):
		node.set_level(new_level)


func is_town_interactive() -> bool:
	return _town_ready and not _transaction_busy and not MiniGameBridge.is_in_minigame and _overlay_layer.get_child_count() == 0


func is_town_idle() -> bool:
	return (
		is_town_interactive() and not _build_drawer.visible and not _edit_mode
		and _pending_build_id.is_empty() and not _camera.has_active_gesture()
	)


func open_town_panel(panel: Control) -> bool:
	if panel == null or not is_town_interactive():
		return false
	_build_drawer.hide()
	_exit_edit_mode(false)
	_cancel_build_mode()
	_overlay_layer.add_child(panel)
	return true


func _open_system_menu() -> void:
	if not is_town_interactive():
		return
	if system_menu_requested.get_connections().is_empty():
		_request_quit()
	else:
		system_menu_requested.emit()


func _on_overlay_changed(blocked: bool) -> void:
	blocked = blocked or MiniGameBridge.is_in_minigame
	_camera.input_blocked = blocked
	for ctrl in _hud.get_children():
		if ctrl is Control:
			ctrl.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if blocked else Control.FOCUS_BEHAVIOR_INHERITED
			ctrl.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if blocked else Control.MOUSE_BEHAVIOR_INHERITED


func _on_focus_changed(control: Control) -> void:
	if not _overlay_layer.owns_focus(control) and not MiniGameBridge.is_in_minigame:
		control.release_focus()
		return
	if control is Button and control.get_theme_stylebox("focus") is StyleBoxEmpty:
		control.add_theme_stylebox_override("focus", StorybookUI.make_focus_box(14))


func _input(event: InputEvent) -> void:
	if not _town_ready or not event is InputEventKey or not event.pressed or event.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		if event.keycode == KEY_ESCAPE:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		request_back()
	elif is_town_idle() and event.keycode >= KEY_1 and event.keycode <= KEY_4 and not event.is_command_or_control_pressed() and not event.alt_pressed:
		var bid := CORE_BUILDING_IDS[event.keycode - KEY_1]
		var buildings: Array = _building_nodes.get(bid, [])
		if not buildings.is_empty():
			get_viewport().set_input_as_handled()
			_on_vip_focus_requested(bid)


func request_back() -> void:
	if MiniGameBridge.is_in_minigame:
		if is_instance_valid(_active_game):
			if _active_game.has_method("request_back"):
				_active_game.call("request_back")
			elif _active_game.has_method("_on_back_pressed"):
				_active_game.call("_on_back_pressed")
			elif _active_game.has_method("_on_close_pressed"):
				_active_game.call("_on_close_pressed")
		return
	if _overlay_layer.close_top():
		return
	if _selected_edit_building != null:
		_clear_edit_selection()
	elif _edit_mode:
		_exit_edit_mode(true)
	elif _pending_build_id != "":
		_cancel_build_mode()
	elif _build_drawer.visible:
		_build_drawer.hide()
	else:
		_request_quit()


func _request_quit() -> void:
	var detail := "离开前将保存当前进度。" if not SaveManager.write_blocked else SaveManager.last_error
	_overlay_layer.confirm("离开小镇？", detail, "退出", _quit_after_save)


func _quit_after_save() -> void:
	if SaveManager.write_blocked or SaveManager.save_game():
		AudioManager.quit_cleanly()
	else:
		_overlay_layer.confirm("保存失败", SaveManager.last_error + " 取消后可重试。", "不保存退出", AudioManager.quit_cleanly, true)


func _notification(what: int) -> void:
	if not _town_ready:
		return
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED,
			NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_handle_lifecycle(what, int(Time.get_unix_time_from_system()))
		return
	if _app_paused or _focus_lost:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _overlay_layer.get_child_count() > 0:
		# 具备原生返回处理的面板会收到同一通知，避免一次返回同时取消改名并关闭图鉴。
		var top := _overlay_layer.get_child(-1)
		if not top.get_script() in [ROSTER_PANEL_SCRIPT, INSPECTOR_SCRIPT]:
			request_back()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		request_back()


func _cancel_town_presses() -> void:
	# 复用滚动手势接管时的按钮取消逻辑，只撤销尚未完成的按下。
	# 不清空键盘焦点，不修改开关值，也不向面板或小游戏派发额外输入。
	for layer in [_hud, _overlay_layer]:
		for button in layer.find_children("*", "BaseButton", true, false):
			button.notification(Control.NOTIFICATION_SCROLL_BEGIN)


func _handle_lifecycle(what: int, now: int) -> void:
	var was_background := _app_paused or _focus_lost
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focus_lost = true
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focus_lost = false
	var background := _app_paused or _focus_lost
	if background == was_background:
		return
	var tree := get_tree()
	if background:
		_cancel_town_presses()
		_was_paused = tree.paused
		tree.paused = true
		# 小游戏仅在结算时扣料。快照只包含已经确认的主城状态。
		if not SaveManager.write_blocked and not _transaction_busy:
			_save_progress()
		_suspended_at = maxi(now, SaveManager.last_saved_unix)
		return

	var elapsed := maxi(0, now - _suspended_at)
	_suspended_at = 0
	if elapsed > 0 and not SaveManager.write_blocked:
		GameManager.apply_runtime_dict(GameManager.runtime_to_dict(), elapsed)
		_sync_all_shortage_badges()
		_collect_offline(elapsed)
		_save_progress()
	tree.paused = _was_paused


func _exit_tree() -> void:
	_town_ready = false
	if _app_paused or _focus_lost:
		get_tree().paused = _was_paused
	get_tree().auto_accept_quit = _old_auto_quit
	get_tree().quit_on_go_back = _old_back_quit


func _cancel_build_mode() -> void:
	_pending_build_id = ""
	_preview_pinned = false
	_preview_key.clear()
	if _build_status_bar != null:
		_build_status_bar.visible = false
	_ground.clear_build_preview()


func _refresh_resource_hud(coins: int, fish: int, fame: int) -> void:
	_set_counter(_coin_val_label, coins, "小鱼干")
	_set_counter(_fish_val_label, fish, "鲜鱼")
	_set_counter(_fame_val_label, fame, "繁荣度")
	_set_counter(_resident_val_label, ResidentManager.residents.size(), "居民")
	_refresh_signpost_affordability()
	if _build_status_bar.visible and not _preview_key.is_empty() and not _transaction_busy:
		_update_preview(_preview_cell)


func _counter_text(value: int) -> String:
	return "%.1f万" % (float(value) / 10000.0) if value >= 10000 else str(value)


func _set_counter(label: Label, value: int, title: String) -> void:
	var old := int(label.get_meta("amount", 0))
	label.set_meta("amount", value)
	if not _town_ready:
		label.text = _counter_text(value)
		return
	if value == old:
		return
	if value > old:
		_income[title] = int(_income.get(title, 0)) + value - old
		if _income_delay <= 0.0:
			_income_delay = 0.4
	var previous := label.get_meta("anim", null) as Tween if label.has_meta("anim") else null
	if previous != null:
		previous.kill()
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2.ONE * 1.18
	var tween := label.create_tween().set_parallel()
	label.set_meta("anim", tween)
	tween.tween_property(label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(n: int) -> void: label.text = _counter_text(n), old, value, 0.24)


func _flush_income() -> void:
	var parts: Array[String] = []
	for item in _income:
		parts.append("%s +%d" % [item, _income[item]])
	_income.clear()
	if not is_town_idle() or parts.is_empty():
		return
	var label := Label.new()
	label.text = "   ".join(parts)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color("#265438"))
	label.add_theme_color_override("font_outline_color", Color("#FFF6DC"))
	label.add_theme_constant_override("outline_size", 8)
	_hud.add_child(label)
	var top := _toast_label.get_global_rect().end.y if _toast_label.visible else _status_strip.get_global_rect().end.y
	label.position = Vector2(_top_bar.position.x + 16, top + 46)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y - 40, 1.2)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.7)
	tween.tween_callback(label.queue_free)


func _puff(point: Vector2) -> void:
	for i in range(10):
		var dust := Polygon2D.new()
		var vertices := PackedVector2Array()
		for side in range(12):
			vertices.append(Vector2.RIGHT.rotated(TAU * side / 12) * (6 + i % 4 * 3))
		dust.polygon = vertices
		dust.color = Color("#FFF1CF", 0.83)
		dust.z_index = 5
		dust.position = point + Vector2((i - 4.5) * 15, 0)
		add_child(dust)
		var tween := dust.create_tween()
		tween.tween_property(dust, "position", dust.position + Vector2((i - 4.5) * 14, -36 - i % 3 * 16), 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(dust, "modulate:a", 0.0, 0.48)
		tween.tween_callback(dust.queue_free)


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
	_bridge_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bridge_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bridge_badge.position = Vector2(-140.0, -142.0)
	_bridge_badge.custom_minimum_size = Vector2(280.0, 52.0)
	_bridge_badge.add_theme_color_override("font_color", Color("#4A3525"))
	_bridge_badge.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_bridge_badge.add_theme_constant_override("outline_size", 5)
	_bridge_badge.add_theme_font_size_override("font_size", 30)
	_bridge_landmark.add_child(_bridge_badge)

	_update_bridge_visual()


func _update_bridge_visual() -> void:
	if _bridge_badge == null or _bridge_sprite == null:
		return
	var unlocked: bool = PackLoader.is_district_unlocked("dog_park")
	if _broken_bridge_prop != null and is_instance_valid(_broken_bridge_prop):
		_broken_bridge_prop.visible = not unlocked
	_bridge_badge.visible = unlocked
	if unlocked:
		var bridge_tex := PackLoader.get_texture("prop_repaired_bridge")
		if bridge_tex == null and ResourceLoader.exists("res://packs/pack_dogs/assets/prop_repaired_bridge.png"):
			bridge_tex = load("res://packs/pack_dogs/assets/prop_repaired_bridge.png") as Texture2D
		if bridge_tex != null:
			_bridge_sprite.texture = bridge_tex
			_bridge_sprite.scale = Vector2.ONE * (215.0 / bridge_tex.get_width())
			_bridge_sprite.position = Vector2(0, -82)
			_bridge_sprite.visible = true
		_bridge_badge.text = "通往汪汪公园区 ✓"
		_bridge_badge.add_theme_color_override("font_color", Color("#2D6B45"))
	else:
		_bridge_sprite.visible = false


func _refresh_pack_hud_controls() -> void:
	var dog_unlocked: bool = PackLoader.is_district_unlocked("dog_park")
	if _bridge_hud_btn != null:
		_bridge_hud_btn.text = "扩建" if dog_unlocked else "修断桥"
	var capy_unlocked: bool = PackLoader.is_district_unlocked("capybara_onsen")
	if _capybara_btn != null:
		_capybara_btn.visible = not capy_unlocked
		_capybara_btn.text = "温泉街(%d)" % int(TownMapLayout.get_stage_def("capybara_onsen").cost)

	for b_data in PackLoader.get_unlocked_pack_buildings():
		if _pack_build_buttons.has(b_data.building_id):
			continue
		var pack_tex_path: String = PackLoader.get_texture_path(b_data.building_id)
		var card := _add_build_card(b_data, pack_tex_path)
		_pack_build_buttons[b_data.building_id] = card
	_refresh_cards()


func _on_bridge_hud_btn_pressed() -> void:
	if PackLoader.is_district_unlocked("dog_park"):
		_on_expand_town_pressed()
		return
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


func _open_bridge_repair_popup() -> void:
	if not is_town_interactive() or PackLoader.is_district_unlocked("dog_park"):
		return
	var rule := TownMapLayout.get_stage_def("dog_park")
	_bridge_popup = _overlay_layer.confirm("修复东侧断桥",
		"需要镇长 Lv.%d 和 %d 小鱼干。修桥后开通汪汪公园与东港，迎接柯基入住。\n当前 Lv.%d · 持有 %d 小鱼干" % [
			rule.req_level, rule.cost, QuestManager.get_mayor_rank_level(), EconomyManager.coins
		], "确认修桥", _on_confirm_repair_bridge)
	_bridge_popup.name = "BridgeRepairPopup"


func _on_confirm_repair_bridge() -> void:
	if is_instance_valid(_bridge_popup):
		_bridge_popup.queue_free()
	_on_district_unlock_requested("dog_park")


func _on_pack_unlocked(pack_id: String) -> void:
	if not _transaction_busy:
		_on_world_districts_changed(pack_id)
