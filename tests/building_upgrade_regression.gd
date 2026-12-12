extends Node

## 「建筑成长外观」无头回归测试（仅在 CatLifeSaveTest_ 隔离副本运行）
## 覆盖：
## 1. 全部 10 座可升级 shop / producer（含狗狗烧烤、卡皮巴拉温泉、码头、菜园、补给站）Lv1–Lv4 差异几何、严守 label_y 不遮挡与层级顺序
## 2. 非可升级建筑（decor / housing）、幽灵预览（setup_ghost / BuildPreview）、无贴图回退与通用回退
## 3. 单次升级庆祝播放、同级重复通知/降级/搬迁/读档/重挂绝不重播、静止后零重绘与零多余子节点
## 4. 暂停恢复冻结庆祝重绘、连续 remove_child/add_child 重挂与重复 setup 幂等
## 5. 真实主城升级流程（含面板点击升级）、同店不同等级分店、保存重载、移动建筑、拆除重建、夜间光照预算守恒
## 6. 720x1600 与 1080x1920 双竖屏、远中近三档缩放（0.55 / 1.0 / 1.5）下点击命中、层级与稳定节点数

const BUILDING_SCRIPT := preload("res://world/town_building.gd")
const UPGRADE_ART_SCRIPT := preload("res://world/building_upgrade_art.gd")
const BUILD_PREVIEW_SCRIPT := preload("res://world/build_preview.gd")

const OUT := NOTIFICATION_APPLICATION_FOCUS_OUT
const IN_FOCUS := NOTIFICATION_APPLICATION_FOCUS_IN
const PAUSE := NOTIFICATION_APPLICATION_PAUSED
const RESUME := NOTIFICATION_APPLICATION_RESUMED

const ALL_UPGRADEABLE_IDS: PackedStringArray = [
	"shop_cat_meal",
	"shop_grooming",
	"shop_grilled_fish",
	"shop_massage",
	"shop_catnip_cafe",
	"shop_dog_bbq",
	"shop_capybara_onsen",
	"producer_pier",
	"producer_garden",
	"producer_supply_dock",
]

const NON_UPGRADEABLE_IDS: PackedStringArray = [
	"decor_cat_tree",
	"decor_bench",
	"decor_flowers",
	"decor_lanterns",
	"housing_cat_house",
]

var town: Node
var checks := 0
var failures := 0


func _ready() -> void:
	var project := str(ProjectSettings.get_setting("application/config/name", ""))
	if not project.begins_with("CatLifeSaveTest_") \
			or OS.get_user_data_dir().get_file() != project \
			or bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)):
		push_error("Refusing to run outside an isolated CatLifeSaveTest_ copy: " + project)
		get_tree().quit(2)
		return

	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene = null
	await _frames(2)

	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(false)
	GameManager.set_process(false)
	EventManager.set_process(false)
	TimeWeatherManager.set_process(false)

	await _run_all()
	await _leave_town()

	if failures == 0:
		print("BUILDING_UPGRADE_REGRESSION_OK %d checks" % checks)
		get_tree().quit(0)
	else:
		push_error("BUILDING_UPGRADE_REGRESSION_FAILED passed=%d failed=%d" % [checks - failures, failures])
		get_tree().quit(1)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("BUILDING_UPGRADE_CHECK_FAILED: " + label)
	return ok


func _frames(count := 4) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _set_viewport_size(sz: Vector2i) -> void:
	var win := get_window()
	if win != null:
		win.size = sz
	var root := get_tree().root
	if root != null:
		root.size = sz
	await _frames(4)


func _push_mouse(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	get_viewport().push_input(ev, true)


func _click_control(ctrl: BaseButton) -> void:
	var p: Node = ctrl.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(ctrl)
			break
		p = p.get_parent()
	await _frames(2)
	var center := ctrl.get_global_rect().get_center()
	_push_mouse(center, true)
	_push_mouse(center, false)
	await _frames(2)


func _enter_town() -> bool:
	var tree := get_tree()
	tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _frames(4)
	var title := tree.current_scene
	if not _check(title != null and tree.paused, "Title loaded in paused state"):
		return false
	title._start.pressed.emit()
	await _frames(8)
	town = tree.current_scene
	if not _check(town != null and town.scene_file_path == "res://world/town_world.tscn", "Entered real TownWorld"):
		return false
	if not _check(not tree.paused and town.is_town_idle(), "TownWorld active and idle"):
		return false
	if town._journey != null and town._journey._skip != null and town._journey._guide != null and town._journey._guide.visible:
		town._journey._skip.pressed.emit()
		await _frames(3)
	return true


func _leave_town() -> void:
	if get_tree().current_scene != null:
		get_tree().current_scene.queue_free()
	town = null
	get_tree().paused = false
	await _frames(3)
	SaveManager.reset_all_state()


func _load_all_building_datas() -> Dictionary:
	var all: Dictionary = MvpCatalog.get_all_buildings()
	var dog_manifest := DogPackManifest.new()
	for k in dog_manifest.get_buildings().keys():
		all[k] = dog_manifest.get_buildings()[k]
	var capy_manifest := CapybaraPackManifest.new()
	for k in capy_manifest.get_buildings().keys():
		all[k] = capy_manifest.get_buildings()[k]
	return all


func _run_all() -> void:
	await _test_all_buildings_matrix_and_isolation()
	await _test_ghost_notex_pause_reattach_repeat_setup()
	await _test_real_town_upgrade_branch_move_reload_demolish_and_viewports()


func _test_all_buildings_matrix_and_isolation() -> void:
	var catalog := _load_all_building_datas()
	var holder := Node2D.new()
	add_child(holder)

	# 1a. 全部 10 座可升级建筑 Lv1 -> Lv4 全覆盖验证
	for bid in ALL_UPGRADEABLE_IDS:
		var b_data := catalog.get(bid) as BuildingData
		if not _check(b_data != null, "Catalog contains upgradeable building " + bid):
			continue
		var node: Node2D = BUILDING_SCRIPT.new()
		holder.add_child(node)
		node.setup(b_data, Vector2i(20, 20), 1)
		await _frames(1)

		var art := node.get_node_or_null("BuildingUpgradeArt")
		if not _check(art != null and art.get_script() == UPGRADE_ART_SCRIPT, bid + " mounts BuildingUpgradeArt"):
			node.queue_free()
			continue

		var occ_before: Array[Vector2i] = node.get_occupied_cells()
		var hit_center_before: bool = node.hit_test(node.position + Vector2(0.0, -70.0))
		var art_hit_before: bool = node.contains_art(node.position + Vector2(0.0, -70.0))

		# Lv.1 保持原画，零覆盖几何、零庆祝、零活跃进程
		var st1: Dictionary = art.call("get_debug_state")
		_check(int(st1.visual_tier) == 1 and not bool(st1.visible) and int(st1.command_count) == 0, bid + " Lv1 keeps pure original art")
		_check(int(st1.celebrate_count) == 0 and not bool(st1.is_processing) and int(st1.child_count) == 0, bid + " Lv1 idle with zero celebration and zero children")
		_check(str(st1.profile) == bid, bid + " uses dedicated art profile (not generic)")

		# 检查子节点顺序：_sprite -> BuildingUpgradeArt -> Labels -> BuildingVisitFX
		var sprite_idx: int = node._sprite.get_index() if node._sprite != null else -1
		var art_idx: int = art.get_index()
		var label_idx: int = node._label.get_index()
		_check(art_idx > sprite_idx and art_idx < label_idx and art.z_index == 0, bid + " layer order keeps upgrade art above sprite and below labels with z_index=0")

		var prev_cmds := 0
		var prev_parts := 0
		for target_lv in [2, 3, 4]:
			node.set_level(target_lv)
			var st_mid: Dictionary = art.call("get_debug_state")
			_check(int(st_mid.visual_tier) == target_lv and bool(st_mid.visible), "%s Lv%d activates upgrade art" % [bid, target_lv])
			_check(bool(st_mid.is_celebrating) and int(st_mid.celebrate_count) == target_lv - 1, "%s Lv%d triggers single upgrade celebration" % [bid, target_lv])
			# 步进庆祝至结束（0.85s）
			for _t in range(30):
				art._process(0.035)
			var st_done: Dictionary = art.call("get_debug_state")
			_check(not bool(st_done.is_celebrating) and not bool(st_done.is_processing), "%s Lv%d celebration settles and disables _process" % [bid, target_lv])
			_check(int(st_done.command_count) > prev_cmds, "%s Lv%d adds distinct geometry over Lv%d (%d > %d)" % [bid, target_lv, target_lv - 1, int(st_done.command_count), prev_cmds])
			_check((st_done.active_parts as Array).size() > prev_parts, "%s Lv%d adds named tier parts" % [bid, target_lv])
			_check(bool(st_done.clears_label), "%s Lv%d geometry stays strictly below label bottom (bounds=%s label_y=%.1f)" % [bid, target_lv, str(st_done.local_bounds), float(st_done.label_y)])
			_check(int(st_done.child_count) == 0, "%s Lv%d creates zero extra child nodes" % [bid, target_lv])
			prev_cmds = int(st_done.command_count)
			prev_parts = (st_done.active_parts as Array).size()

		# 静止后连续空转 25 帧零重绘
		art.call("reset_redraw_counter")
		for _f in range(25):
			art._process(0.05)
		_check(int(art.call("get_debug_state").redraw_count) == 0, bid + " Lv4 stationary incurs zero redraws")

		# 重复同级与超上限通知不得重播庆祝
		var cel_before_dup := int(art.call("get_debug_state").celebrate_count)
		node.set_level(4)
		node.set_level(5)
		var st_dup: Dictionary = art.call("get_debug_state")
		_check(int(st_dup.celebrate_count) == cel_before_dup and not bool(st_dup.is_celebrating) and int(st_dup.visual_tier) == 4, bid + " duplicate/clamped set_level never replays celebration")

		# 降级切换不播庆祝，回到 Lv1 清空
		node.set_level(2)
		_check(int(art.call("get_debug_state").visual_tier) == 2 and int(art.call("get_debug_state").celebrate_count) == cel_before_dup, bid + " downgrade Lv4->Lv2 updates art without celebration")
		node.set_level(1)
		var st_back1: Dictionary = art.call("get_debug_state")
		_check(int(st_back1.visual_tier) == 1 and not bool(st_back1.visible) and int(st_back1.command_count) == 0, bid + " downgrade to Lv1 restores pure original art")

		# 命中与占地丝毫不变
		_check(node.get_occupied_cells() == occ_before, bid + " footprint unchanged")
		_check(node.hit_test(node.position + Vector2(0.0, -70.0)) == hit_center_before and node.contains_art(node.position + Vector2(0.0, -70.0)) == art_hit_before, bid + " hit_test and contains_art unchanged")

		node.queue_free()
	await _frames(2)

	# 1b. 非可升级建筑（decor / housing）绝不挂载 BuildingUpgradeArt
	for nbid in NON_UPGRADEABLE_IDS:
		var nb_data := catalog.get(nbid) as BuildingData
		if nb_data == null:
			continue
		var nb_node: Node2D = BUILDING_SCRIPT.new()
		holder.add_child(nb_node)
		nb_node.setup(nb_data, Vector2i(20, 20), 4)
		nb_node.set_level(4)
		_check(nb_node.get_node_or_null("BuildingUpgradeArt") == null, nbid + " (non-upgradeable) does not mount BuildingUpgradeArt")
		nb_node.queue_free()

	holder.queue_free()
	await _frames(2)


func _test_ghost_notex_pause_reattach_repeat_setup() -> void:
	var holder := Node2D.new()
	holder.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(holder)

	var catalog := _load_all_building_datas()
	var meal_data := catalog["shop_cat_meal"] as BuildingData
	var decor_data := catalog["decor_bench"] as BuildingData

	# 2a. 幽灵预览（TownBuilding.setup_ghost 与 BuildPreview）绝不显示成长外观或庆祝
	var ghost: Node2D = BUILDING_SCRIPT.new()
	holder.add_child(ghost)
	ghost.setup_ghost(meal_data)
	ghost.set_level(4)
	_check(ghost.get_node_or_null("BuildingUpgradeArt") == null, "Ghost building mounts zero BuildingUpgradeArt even if set_level called")
	_check(ghost.contains_art(ghost.position + Vector2(0.0, -70.0)), "Ghost building contains_art remains intact")
	ghost.queue_free()

	var preview: Node2D = BUILD_PREVIEW_SCRIPT.new()
	holder.add_child(preview)
	var preview_cells: Array[Vector2i] = [Vector2i(20, 20), Vector2i(21, 20), Vector2i(20, 21), Vector2i(21, 21)]
	preview.call("update_preview", preview_cells, true, meal_data)
	await _frames(2)
	var p_ghost: Node2D = preview.get("_ghost") as Node2D
	_check(p_ghost != null and p_ghost.get_node_or_null("BuildingUpgradeArt") == null, "BuildPreview ghost never mounts BuildingUpgradeArt")
	preview.queue_free()

	# 2b. 无贴图回退（自定义缺失 PNG 的 shop 与 producer）
	for cat in ["shop", "producer"]:
		var notex := BuildingData.new()
		notex.building_id = cat + "_missing_tex_probe"
		notex.display_name = "无贴图测试建筑"
		notex.category = cat
		notex.footprint = Vector2i(2, 2)
		var nt_node: Node2D = BUILDING_SCRIPT.new()
		holder.add_child(nt_node)
		nt_node.setup(notex, Vector2i(20, 20), 1)
		var nt_art := nt_node.get_node_or_null("BuildingUpgradeArt")
		_check(nt_art != null and not bool(nt_node._has_texture), "No-texture " + cat + " mounts BuildingUpgradeArt in fallback mode")
		nt_node.set_level(4)
		for _t in range(30):
			nt_art._process(0.035)
		var nt_st: Dictionary = nt_art.call("get_debug_state")
		_check(not bool(nt_st.has_texture) and int(nt_st.visual_tier) == 4 and int(nt_st.command_count) > 0 and bool(nt_st.clears_label), "No-texture " + cat + " Lv4 draws cleanly within fallback box and clears label")
		_check(nt_node.hit_test(nt_node.position + Vector2(0.0, -30.0)), "No-texture " + cat + " fallback hit_test works")
		nt_node.queue_free()

	# 2c. 重复 setup（含 shop -> decor -> ghost -> shop 切换）零节点泄漏且绝不触发庆祝
	var reuse: Node2D = BUILDING_SCRIPT.new()
	holder.add_child(reuse)
	reuse.setup(meal_data, Vector2i(18, 20), 3)
	reuse.setup(meal_data, Vector2i(19, 20), 3)
	reuse.setup(decor_data, Vector2i(19, 20), 1)
	_check(reuse.find_children("BuildingUpgradeArt*", "", false, false).size() == 0, "Switching setup from shop to decor removes BuildingUpgradeArt immediately")
	reuse.setup(meal_data, Vector2i(18, 20), 4)
	reuse.setup_ghost(meal_data)
	_check(reuse.find_children("BuildingUpgradeArt*", "", false, false).size() == 0, "Switching setup to setup_ghost removes BuildingUpgradeArt immediately")
	reuse.setup(meal_data, Vector2i(18, 20), 4)
	var reuse_arts: Array = reuse.find_children("BuildingUpgradeArt*", "", false, false)
	_check(reuse_arts.size() == 1, "Repeated setup keeps single BuildingUpgradeArt node")
	var r_st: Dictionary = reuse_arts[0].call("get_debug_state")
	_check(int(r_st.visual_tier) == 4 and int(r_st.celebrate_count) == 0 and not bool(r_st.is_celebrating), "Repeated setup restores Lv4 silently without celebration")

	# 2d. 暂停/恢复冻结升级庆祝重绘 + 连续 3 次 remove_child / add_child 重挂不重播庆祝
	reuse.set_level(1)
	reuse.set_level(3)
	var r_art := reuse.get_node_or_null("BuildingUpgradeArt")
	_check(bool(r_art.call("is_celebrating")), "Celebration active before pause")
	r_art.call("reset_redraw_counter")
	get_tree().paused = true
	await _frames(8)
	r_art._process(0.05)
	_check(int(r_art.call("get_debug_state").redraw_count) == 0, "SceneTree pause freezes celebration redraws")
	get_tree().paused = false
	r_art._process(0.05)
	await _frames(4)
	_check(int(r_art.call("get_debug_state").redraw_count) > 0, "Unpausing resumes celebration smoothly")
	for _t in range(30):
		r_art._process(0.035)
	_check(not bool(r_art.call("is_celebrating")) and not bool(r_art.is_processing()), "Celebration finishes cleanly after resume")

	var cel_before_reattach := int(r_art.call("get_debug_state").celebrate_count)
	for i in range(3):
		holder.remove_child(reuse)
		await _frames(1)
		holder.add_child(reuse)
		await _frames(2)
		var st_re: Dictionary = r_art.call("get_debug_state")
		_check(int(st_re.celebrate_count) == cel_before_reattach and not bool(st_re.is_celebrating), "Reattach #%d never replays celebration" % (i + 1))
		_check(reuse.find_children("BuildingUpgradeArt*", "", false, false).size() == 1 and int(st_re.child_count) == 0, "Reattach #%d preserves single node with zero leaks" % (i + 1))

	# 2e. 精确复现回归：烤鱼摊庆祝中途暂停/恢复 + 移出重挂不续播；Lv2->Lv3 播 4 帧后降级 Lv2 立即终止庆祝；同级不重播、新升级再次播放
	var fish_data := catalog["shop_grilled_fish"] as BuildingData
	var fish_node: Node2D = BUILDING_SCRIPT.new()
	holder.add_child(fish_node)
	fish_node.setup(fish_data, Vector2i(18, 25), 1)
	var fish_art := fish_node.get_node_or_null("BuildingUpgradeArt")
	fish_node.set_level(2)
	for _k in range(8):
		fish_art._process(0.0166)
	var st_fish_mid: Dictionary = fish_art.call("get_debug_state")
	_check(bool(st_fish_mid.is_celebrating) and float(st_fish_mid.celebrate_elapsed) > 0.05, "shop_grilled_fish mid-celebration active after 8 frames")
	get_tree().paused = true
	await _frames(3)
	get_tree().paused = false
	await _frames(1)
	var cel_after_lv2 := int(fish_art.call("get_debug_state").celebrate_count)
	holder.remove_child(fish_node)
	await _frames(1)
	var st_fish_det: Dictionary = fish_art.call("get_debug_state")
	_check(not bool(st_fish_det.is_celebrating) and is_equal_approx(float(st_fish_det.celebrate_elapsed), 0.0) and not bool(st_fish_det.is_processing), "Detaching mid-celebration immediately stops celebration and clears elapsed")
	holder.add_child(fish_node)
	await _frames(1)
	fish_art.call("reset_redraw_counter")
	for _k in range(8):
		fish_art._process(0.0166)
	var st_fish_re: Dictionary = fish_art.call("get_debug_state")
	_check(not bool(st_fish_re.is_celebrating) and not bool(st_fish_re.is_processing) and is_equal_approx(float(st_fish_re.celebrate_elapsed), 0.0), "Reattaching same instance does not resume old celebration")
	_check(int(st_fish_re.visual_tier) == 2 and bool(st_fish_re.visible) and int(st_fish_re.command_count) > 0 and int(st_fish_re.redraw_count) == 0, "Reattached shop_grilled_fish renders clean Lv2 with zero idle redraws")
	# 同等级不重新触发
	fish_node.set_level(2)
	_check(int(fish_art.call("get_debug_state").celebrate_count) == cel_after_lv2 and not bool(fish_art.call("is_celebrating")), "Same-level set_level(2) after reattach does not retrigger celebration")

	# Lv2 -> Lv3 播 4 帧后降级到 Lv2，立即终止旧庆祝
	fish_node.set_level(3)
	for _k in range(4):
		fish_art._process(0.0166)
	_check(bool(fish_art.call("is_celebrating")) and int(fish_art.call("get_debug_state").visual_tier) == 3, "Fresh upgrade Lv2->Lv3 starts new celebration after reattach")
	var cel_after_lv3 := int(fish_art.call("get_debug_state").celebrate_count)
	fish_node.set_level(2)
	var st_down: Dictionary = fish_art.call("get_debug_state")
	_check(int(st_down.visual_tier) == 2 and not bool(st_down.is_celebrating) and not bool(st_down.is_processing) and is_equal_approx(float(st_down.celebrate_elapsed), 0.0), "Downgrade Lv3->Lv2 immediately terminates in-progress celebration")
	fish_art.call("reset_redraw_counter")
	for _k in range(10):
		fish_art._process(0.03)
	_check(int(fish_art.call("get_debug_state").redraw_count) == 0, "Downgraded Lv2 stays stationary with zero redraws")
	fish_node.set_level(2)
	_check(int(fish_art.call("get_debug_state").celebrate_count) == cel_after_lv3 and not bool(fish_art.call("is_celebrating")), "Same-level set_level(2) after downgrade does not retrigger celebration")

	# 再次新升级 Lv2 -> Lv3 正常再次播放庆祝并完整收尾
	fish_node.set_level(3)
	var st_reup: Dictionary = fish_art.call("get_debug_state")
	_check(int(st_reup.visual_tier) == 3 and bool(st_reup.is_celebrating) and bool(st_reup.is_processing) and int(st_reup.celebrate_count) == cel_after_lv3 + 1, "New upgrade Lv2->Lv3 after downgrade plays celebration again")
	for _k in range(30):
		fish_art._process(0.035)
	_check(not bool(fish_art.call("is_celebrating")) and not bool(fish_art.is_processing()), "Re-triggered Lv3 celebration settles cleanly")
	fish_node.queue_free()

	holder.queue_free()
	await _frames(2)


func _test_real_town_upgrade_branch_move_reload_demolish_and_viewports() -> void:
	await _set_viewport_size(Vector2i(720, 1600))
	if not await _enter_town():
		return

	# 暂停动物走动避免点击建筑时被刚好路过的居民抢走命中
	for ag in town._animal_agents:
		ag.set_process(false)
		ag.visit_landmark(Vector2i(22, 24), "")
	for stray in town._stray_cats:
		if is_instance_valid(stray):
			stray.queue_free()
	town._stray_cats.clear()

	# 给足小鱼干与镇长等级，以便测试真实主城升级、分店与扩展包建筑
	EconomyManager.add_coins(50000)
	EconomyManager.add_fame(2000)

	var meal_nodes: Array = town._building_nodes.get("shop_cat_meal", [])
	var pier_nodes: Array = town._building_nodes.get("producer_pier", [])
	var groom_nodes: Array = town._building_nodes.get("shop_grooming", [])
	if not _check(not meal_nodes.is_empty() and not pier_nodes.is_empty() and not groom_nodes.is_empty(), "Starter buildings exist in TownWorld"):
		return
	var meal_main: Node2D = meal_nodes[0]
	var pier: Node2D = pier_nodes[0]
	var groom: Node2D = groom_nodes[0]

	var meal_art := meal_main.get_node_or_null("BuildingUpgradeArt")
	var pier_art := pier.get_node_or_null("BuildingUpgradeArt")
	_check(meal_art != null and pier_art != null, "Real TownWorld shop and producer mount BuildingUpgradeArt")

	# 3a. 真实主城点击店铺打开详情面板 -> 点击真实「升级」按钮升到 Lv.2
	town._camera.set_target_zoom_immediate(1.0)
	town._camera.position = meal_main.position + Vector2(0.0, -70.0)
	await _frames(3)
	var tap_pt: Vector2 = town.get_viewport().get_canvas_transform() * (meal_main.position + Vector2(0.0, -70.0))
	_push_mouse(tap_pt, true)
	_push_mouse(tap_pt, false)
	await _frames(4)
	_check(town._overlay_layer.get_child_count() == 1, "720x1600 tapping shop opens real BuildingInspectorPopup")
	if town._overlay_layer.get_child_count() == 1:
		var inspector: Control = town._overlay_layer.get_child(-1) as Control
		var up_btn := inspector.find_child("UpgradeButton", true, false) as Button
		_check(up_btn != null and not up_btn.disabled, "Inspector exposes enabled UpgradeButton")
		if up_btn != null:
			await _click_control(up_btn)
			await _frames(3)
			var st_up2: Dictionary = meal_art.call("get_debug_state")
			_check(meal_main.level == 2 and int(st_up2.visual_tier) == 2 and int(st_up2.celebrate_count) == 1, "Real inspector UpgradeButton advances shop_cat_meal to Lv2 with celebration")
		town.request_back()
		await _frames(3)

	# 通过真实 GameManager.upgrade_shop 升至 Lv.3 -> Lv.4，并同步升码头至 Lv.4
	_check(GameManager.upgrade_shop(meal_main.instance_id) and GameManager.upgrade_shop(meal_main.instance_id), "GameManager.upgrade_shop advances shop_cat_meal to Lv4")
	_check(GameManager.upgrade_shop(pier.instance_id) and GameManager.upgrade_shop(pier.instance_id) and GameManager.upgrade_shop(pier.instance_id), "GameManager.upgrade_shop advances producer_pier to Lv4")
	await _frames(2)
	for _t in range(30):
		meal_art._process(0.035)
		pier_art._process(0.035)
	_check(int(meal_art.call("get_debug_state").visual_tier) == 4 and not bool(meal_art.call("is_celebrating")), "shop_cat_meal reaches Lv4 and settles")
	_check(int(pier_art.call("get_debug_state").visual_tier) == 4 and not bool(pier_art.call("is_celebrating")), "producer_pier reaches Lv4 and settles")

	# 验证叠加缺料/热潮与 BuildingVisitFX 共存且不遮挡
	meal_main.set_fever(true)
	meal_main.set_shortage_text("缺鲜鱼!")
	_check(meal_main.get_node_or_null("BuildingVisitFX") != null and meal_main._badge.visible and meal_main._shortage_badge.visible, "Lv4 shop coexists cleanly with BuildingVisitFX, fever and shortage badges")
	_check(bool(meal_art.call("get_debug_state").clears_label), "Lv4 shop_cat_meal clears label/fever/shortage band")
	meal_main.set_fever(false)
	meal_main.set_shortage_text("")

	# 3b. 同店不同等级分店（新建 shop_cat_meal#2 保持 Lv.1，再升至 Lv.2，原店保持 Lv.4）
	var branch_cell := TownMapLayout.find_nearest_free_stage1_cell(Vector2i(14, 20), meal_main.data.footprint, town._occupied_cells)
	_check(branch_cell.x >= 0, "Found free build cell for shop_cat_meal branch")
	town._place_building_internal("shop_cat_meal", branch_cell, false)
	await _frames(2)
	var branch_nodes: Array = town._building_nodes.get("shop_cat_meal", [])
	_check(branch_nodes.size() == 2, "Second shop_cat_meal branch placed cleanly")
	var meal_branch: Node2D = branch_nodes[1]
	var branch_art := meal_branch.get_node_or_null("BuildingUpgradeArt")
	_check(meal_branch.instance_id != meal_main.instance_id, "Branch has unique instance_id: " + meal_branch.instance_id)
	_check(int(meal_art.call("get_debug_state").visual_tier) == 4 and int(branch_art.call("get_debug_state").visual_tier) == 1, "Main store Lv4 and branch store Lv1 display independent growth tiers")
	_check(GameManager.upgrade_shop(meal_branch.instance_id), "Upgrade branch store independently to Lv2")
	for _t in range(30):
		branch_art._process(0.035)
	_check(int(meal_art.call("get_debug_state").visual_tier) == 4 and int(branch_art.call("get_debug_state").visual_tier) == 2, "Main store remains Lv4 while branch advances to Lv2")

	# 3c. 解锁扩展包并放置狗狗烧烤、温泉屋、小菜园、补给站，升级后校验夜间灯光预算守恒
	var dog_ok: bool = PackLoader.unlock_district("dog_park")
	var capy_ok: bool = PackLoader.unlock_district("capybara_onsen")
	town._on_world_districts_changed("dog_park")
	town._on_world_districts_changed("capybara_onsen")
	await _frames(2)
	_check(dog_ok and capy_ok, "Unlocked dog_park and capybara_onsen expansion districts")

	var exp_ids := ["shop_dog_bbq", "shop_capybara_onsen", "producer_garden"]
	var exp_nodes: Array[Node2D] = []
	for ebid in exp_ids:
		var edata := GameManager.building_catalog.get(ebid) as BuildingData
		var ecell := TownMapLayout.find_nearest_free_stage1_cell(Vector2i(14, 16), edata.footprint, town._occupied_cells)
		if _check(ecell.x >= 0, "Found cell for " + ebid):
			town._place_building_internal(ebid, ecell, false)
			var enode: Node2D = (town._building_nodes[ebid] as Array).back()
			exp_nodes.append(enode)
	await _frames(2)

	# 切到夜间记录升级前 PointLight2D 预算
	TimeWeatherManager.current_phase_id = "night"
	TimeWeatherManager.phase_changed.emit("night", "夜市", TimeWeatherManager.get_phase_tint())
	town._atmosphere_overlay.call("refresh_world_lights")
	await _frames(2)
	var lights_before: int = int(town._atmosphere_overlay.call("get_point_light_count"))
	var active_lights_before: int = int(town._atmosphere_overlay.call("get_active_light_count"))

	for enode in exp_nodes:
		for _u in range(3):
			_check(GameManager.upgrade_shop(enode.instance_id), "Upgrade " + enode.data.building_id)
		var eart := enode.get_node_or_null("BuildingUpgradeArt")
		for _t in range(30):
			eart._process(0.035)
		var est: Dictionary = eart.call("get_debug_state")
		_check(int(est.visual_tier) == 4 and bool(est.is_night) and bool(est.clears_label), enode.data.building_id + " reaches Lv4 cleanly at night")

	var supply_nodes: Array = town._building_nodes.get("producer_supply_dock", [])
	if _check(not supply_nodes.is_empty(), "producer_supply_dock anchor spawned after dog_park unlock"):
		var snode: Node2D = supply_nodes[0]
		for _u in range(3):
			GameManager.upgrade_shop(snode.instance_id)
		var sart := snode.get_node_or_null("BuildingUpgradeArt")
		for _t in range(30):
			sart._process(0.035)
		_check(int(sart.call("get_debug_state").visual_tier) == 4 and bool(sart.call("get_debug_state").clears_label), "producer_supply_dock reaches Lv4 and clears label")

	town._atmosphere_overlay.call("refresh_world_lights")
	await _frames(2)
	var lights_after: int = int(town._atmosphere_overlay.call("get_point_light_count"))
	var active_lights_after: int = int(town._atmosphere_overlay.call("get_active_light_count"))
	_check(lights_after == lights_before and active_lights_after == active_lights_before, "Upgrading buildings to Lv4 preserves exact night PointLight2D budget (%d==%d)" % [lights_after, lights_before])

	# 切回白天
	TimeWeatherManager.current_phase_id = "morning"
	TimeWeatherManager.phase_changed.emit("morning", "清晨", TimeWeatherManager.get_phase_tint())
	await _frames(2)

	# 3d. 真实移动建筑流程（Lv.2 分店移动后保留 Lv.2 外观、不重播庆祝、不重复节点）
	var move_target := TownMapLayout.find_nearest_free_stage1_cell(Vector2i(26, 26), meal_branch.data.footprint, town._occupied_cells)
	if _check(move_target.x >= 0 and move_target != meal_branch.grid_origin, "Found relocation target for branch store"):
		var cel_before_move := int(branch_art.call("get_debug_state").celebrate_count)
		town._select_building_for_edit(meal_branch)
		town._try_commit_building_move(move_target)
		await _frames(2)
		var st_moved: Dictionary = branch_art.call("get_debug_state")
		_check(meal_branch.grid_origin == move_target and int(st_moved.visual_tier) == 2, "Moved branch preserves Lv2 upgrade art at new cell")
		_check(int(st_moved.celebrate_count) == cel_before_move and not bool(st_moved.is_celebrating), "Moving building never replays upgrade celebration")
		_check(meal_branch.find_children("BuildingUpgradeArt*", "", false, false).size() == 1, "Moving building never duplicates BuildingUpgradeArt")
		_check(meal_branch.hit_test(meal_branch.position + Vector2(0.0, -70.0)), "Moved Lv2 branch hit_test works at new position")

	# 3e. 保存并完整重载主城（校验多级主店/分店/产区/扩展包恢复准确，且零庆祝重播、零常驻重绘）
	_check(SaveManager.save_game(), "Saved town with upgraded main/branch/producer/expansion buildings")
	var saved_main_iid: String = meal_main.instance_id
	var saved_branch_iid: String = meal_branch.instance_id
	var saved_pier_iid: String = pier.instance_id
	var saved_bbq_iid: String = (town._building_nodes["shop_dog_bbq"] as Array)[0].instance_id
	var saved_onsen_iid: String = (town._building_nodes["shop_capybara_onsen"] as Array)[0].instance_id

	# 销毁当前主城但不清空磁盘存档，再通过标题页真实读档重进
	get_tree().current_scene.queue_free()
	town = null
	get_tree().paused = false
	await _frames(4)
	if not await _enter_town():
		return
	for ag in town._animal_agents:
		ag.set_process(false)
		ag.visit_landmark(Vector2i(22, 24), "")
	for stray in town._stray_cats:
		if is_instance_valid(stray):
			stray.queue_free()
	town._stray_cats.clear()

	var reload_checks := {
		saved_main_iid: 4,
		saved_branch_iid: 2,
		saved_pier_iid: 4,
		saved_bbq_iid: 4,
		saved_onsen_iid: 4,
	}
	for iid in reload_checks.keys():
		var rnode: Node2D = town._instances.get(iid)
		if _check(rnode != null and is_instance_valid(rnode), "Reloaded instance exists: " + iid):
			var rart := rnode.get_node_or_null("BuildingUpgradeArt")
			var rst: Dictionary = rart.call("get_debug_state")
			_check(int(rst.visual_tier) == int(reload_checks[iid]), "Reloaded %s restores exact tier Lv%d" % [iid, int(reload_checks[iid])])
			_check(int(rst.celebrate_count) == 0 and not bool(rst.is_celebrating) and not bool(rst.is_processing), "Reloaded %s plays zero celebration and stays idle" % iid)
			rart.call("reset_redraw_counter")
			for _f in range(15):
				rart._process(0.05)
			_check(int(rart.call("get_debug_state").redraw_count) == 0, "Reloaded %s incurs zero stationary redraws" % iid)

	# 3f. 拆除 Lv.2 分店并原地重建 -> 干净销毁、重建归 Lv.1
	var reload_branch: Node2D = town._instances.get(saved_branch_iid)
	var rebuild_cell: Vector2i = reload_branch.grid_origin
	var ysort_before: int = int(town._ysort_objects.get_child_count())
	town._select_building_for_edit(reload_branch)
	town._demolish(reload_branch, 50)
	await _frames(4)
	_check(not is_instance_valid(reload_branch) and not town._instances.has(saved_branch_iid), "Demolished Lv2 branch freed cleanly")
	_check(town._ysort_objects.get_child_count() == ysort_before - 1, "Demolish leaves zero orphan nodes in YSortObjects")

	town._place_building_internal("shop_cat_meal", rebuild_cell, false)
	await _frames(2)
	var rebuilt: Node2D = town._occupied_cells.get(rebuild_cell)
	if _check(rebuilt != null and is_instance_valid(rebuilt), "Rebuilt shop_cat_meal at vacated cell"):
		var rb_art := rebuilt.get_node_or_null("BuildingUpgradeArt")
		var rb_st: Dictionary = rb_art.call("get_debug_state")
		_check(rebuilt.level == 1 and int(rb_st.visual_tier) == 1 and not bool(rb_st.visible) and int(rb_st.celebrate_count) == 0, "Rebuilt shop starts cleanly at Lv1 with pure original art")

	# 3g. 双竖屏尺寸（720x1600 / 1080x1920）与远中近三档缩放（0.55 / 1.0 / 1.5）实测点击、层级、节点数与暂停恢复
	var focus_shop: Node2D = town._instances.get(saved_main_iid)
	var focus_art := focus_shop.get_node_or_null("BuildingUpgradeArt")
	for vp_sz in [Vector2i(720, 1600), Vector2i(1080, 1920)]:
		await _set_viewport_size(vp_sz)
		var vp_tag := "%dx%d" % [vp_sz.x, vp_sz.y]
		var nodes_before: int = int(town._ysort_objects.get_child_count())
		for z in [0.55, 1.0, 1.5]:
			town._camera.set_target_zoom_immediate(z)
			town._camera.position = focus_shop.position + Vector2(0.0, -70.0)
			await _frames(3)
			_check(focus_shop.hit_test(focus_shop.position + Vector2(0.0, -70.0)), "%s zoom=%.2f Lv4 hit_test accurate" % [vp_tag, z])
			var sp_pt: Vector2 = town.get_viewport().get_canvas_transform() * (focus_shop.position + Vector2(0.0, -70.0))
			_push_mouse(sp_pt, true)
			_push_mouse(sp_pt, false)
			await _frames(3)
			_check(town._overlay_layer.get_child_count() == 1, "%s zoom=%.2f real tap opens inspector on Lv4 shop" % [vp_tag, z])
			town.request_back()
			await _frames(3)
			_check(town._overlay_layer.get_child_count() == 0, "%s zoom=%.2f inspector closes cleanly" % [vp_tag, z])

		# 暂停/恢复后节点数与停用状态稳定
		get_tree().root.propagate_notification(OUT)
		get_tree().root.propagate_notification(PAUSE)
		await _frames(4)
		get_tree().root.propagate_notification(IN_FOCUS)
		get_tree().root.propagate_notification(RESUME)
		await _frames(4)
		_check(town._ysort_objects.get_child_count() == nodes_before, "%s pause/resume preserves exact YSortObjects child count" % vp_tag)
		_check(not bool(focus_art.is_processing()) and int(focus_art.get_child_count()) == 0, "%s Lv4 upgrade art remains idle with zero children after pause/resume" % vp_tag)
