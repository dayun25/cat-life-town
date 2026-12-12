extends Node

## 「居民的一天」生活表现与交互无头回归（仅在 CatLifeSaveTest_ 隔离副本运行）
## 覆盖：
## 1. ResidentLifeFX 兼容父节点无 life_snapshot()、未绑定、未就绪与未知活动回退
## 2. 九种活动状态切换、面向/气泡避让、不改父节点变换与零多余子节点
## 3. 相遇（greet）双向呼应、异相节奏、伙伴离场容错
## 4. 多居民错相防同频闪烁与空闲/漫步稳态零重绘开销
## 5. 店铺 BuildingVisitFX 真实到访激活、过路 walk 不误触、空闲归零、移动/重挂不重复、非店铺排除与命中可用
## 6. 暂停/恢复、连续 remove_child/add_child 重挂、夜间与多缩放可读/不报错
## 7. 真实主城点击居民打开详情、活动文案、不同好感等级回应、摸头/喂食原有经济规则不变、720x1600 与 1080x1920 布局实测

const ANIMAL_SCENE := preload("res://world/agents/animal_agent.tscn")
const LIFE_FX_SCRIPT := preload("res://world/agents/resident_life_fx.gd")

const OUT := NOTIFICATION_APPLICATION_FOCUS_OUT
const IN_FOCUS := NOTIFICATION_APPLICATION_FOCUS_IN
const PAUSE := NOTIFICATION_APPLICATION_PAUSED
const RESUME := NOTIFICATION_APPLICATION_RESUMED

var town: Node
var checks := 0
var failures := 0


class _MockLifeAgent extends Node2D:
	var resident: ResidentInstance
	var _body_pivot: Node2D
	var snap: Dictionary = {
		"activity": "idle",
		"elapsed": 0.0,
		"partner_uid": "",
		"target_id": "",
		"facing": 1.0,
		"speaking": false,
	}

	func _init() -> void:
		_body_pivot = Node2D.new()
		_body_pivot.name = "MockPivot"
		add_child(_body_pivot)

	func life_snapshot() -> Dictionary:
		return snap.duplicate()


class _PlainParent extends Node2D:
	pass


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
		print("RESIDENT_LIFE_FX_REGRESSION_OK %d checks" % checks)
		get_tree().quit(0)
	else:
		push_error("RESIDENT_LIFE_FX_REGRESSION_FAILED passed=%d failed=%d" % [checks - failures, failures])
		get_tree().quit(1)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("RESIDENT_LIFE_FX_CHECK_FAILED: " + label)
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


func _notify_root(events: Array) -> void:
	for ev in events:
		get_tree().root.propagate_notification(ev)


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
	if town._journey != null and town._journey._skip != null:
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


func _make_inst(uid: String, nickname: String, bond_lv: int = 1) -> ResidentInstance:
	var inst := ResidentInstance.new()
	inst.uid = uid
	inst.species_id = "cat_orange"
	inst.nickname = nickname
	inst.trait_id = "trait_social"
	inst.bond_level = bond_lv
	return inst


func _run_all() -> void:
	await _test_compat_and_state_machine()
	await _test_bidirectional_greet_and_multi_resident()
	await _test_pause_and_reattach_isolation()
	await _test_real_town_shops_and_resident_panel()


func _test_compat_and_state_machine() -> void:
	# 1a. 无 life_snapshot() 父节点兼容 + 稳态零重绘
	var plain := _PlainParent.new()
	var fx_plain: Node2D = LIFE_FX_SCRIPT.new()
	fx_plain.name = "ResidentLifeFX"
	plain.add_child(fx_plain)
	add_child(plain)
	await _frames(3)
	fx_plain.call("reset_redraw_counter")
	for _i in range(25):
		fx_plain._process(0.05)
	var st_plain: Dictionary = fx_plain.call("get_debug_state")
	_check(st_plain.activity == "idle" and not st_plain.active, "Parent without life_snapshot() degrades cleanly to idle")
	_check(int(st_plain.redraw_count) == 0 and int(st_plain.child_count) == 0, "Plain parent idle redraw overhead is zero with zero child nodes")
	plain.queue_free()
	await _frames(2)

	# 1b. 未 setup / 未 bind_resident 的真实 AnimalAgent 场景节点兼容
	var raw_agent: Node2D = ANIMAL_SCENE.instantiate() as Node2D
	add_child(raw_agent)
	await _frames(3)
	var raw_fx := raw_agent.get_node_or_null("ResidentLifeFX")
	_check(raw_fx != null and raw_fx.get_script() == LIFE_FX_SCRIPT, "animal_agent.tscn mounts single ResidentLifeFX child")
	if raw_fx != null:
		var st_raw: Dictionary = raw_fx.call("get_debug_state")
		_check(st_raw.activity == "idle" and int(st_raw.child_count) == 0, "Unbound/unready AnimalAgent stays idle with zero extra children")
	raw_agent.queue_free()
	await _frames(2)

	# 1c. 完整 9 种活动状态切换 + 未知活动回退 + 气泡/面向/不改父节点变换 + 空闲零重绘
	var mock := _MockLifeAgent.new()
	mock.position = Vector2(320.0, 240.0)
	mock._body_pivot.position = Vector2(0.0, -12.0)
	mock.resident = _make_inst("res_mock_1", "布丁")
	var fx: Node2D = LIFE_FX_SCRIPT.new()
	fx.name = "ResidentLifeFX"
	mock.add_child(fx)
	add_child(mock)
	await _frames(2)

	var active_acts := ["sun", "butterfly", "shelter", "rest", "work", "greet", "visit"]
	for act in active_acts:
		mock.snap = {
			"activity": act,
			"elapsed": 1.2,
			"partner_uid": "",
			"target_id": "shop_cat_meal" if act in ["work", "visit", "shelter"] else "",
			"facing": -1.0 if act in ["butterfly", "rest"] else 1.0,
			"speaking": act in ["greet", "rest"],
		}
		fx.call("reset_redraw_counter")
		for _s in range(6):
			fx._process(0.05)
		var st: Dictionary = fx.call("get_debug_state")
		_check(st.activity == act and st.active and float(st.alpha) > 0.5, "Activity transition activates FX for " + act)
		_check(int(st.redraw_count) >= 1 and int(st.redraw_count) <= 8, "Throttled redraw cadence for " + act)
		_check(int(st.child_count) == 0, "Zero dynamic child nodes during " + act)

	# 验证父节点位置、缩放、旋转与 _body_pivot 丝毫未被改写
	_check(mock.position.is_equal_approx(Vector2(320.0, 240.0)), "ResidentLifeFX never mutates parent position")
	_check(mock.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(mock.rotation, 0.0), "ResidentLifeFX never mutates parent scale/rotation")
	_check(mock._body_pivot.position.is_equal_approx(Vector2(0.0, -12.0)), "ResidentLifeFX never mutates parent _body_pivot")

	# 未知活动安全回退到 idle
	mock.snap = {"activity": "nonexistent_state", "elapsed": 0.5, "partner_uid": "", "target_id": "", "facing": 1.0, "speaking": false}
	for _s in range(12):
		fx._process(0.05)
	var st_unknown: Dictionary = fx.call("get_debug_state")
	_check(st_unknown.activity == "idle" and not st_unknown.active, "Unknown activity falls back cleanly to idle")

	# 切回 walk / idle 淡出后稳态零重绘
	mock.snap["activity"] = "butterfly"
	fx._process(0.06)
	mock.snap["activity"] = "walk"
	for _s in range(10):
		fx._process(0.05)
	fx.call("reset_redraw_counter")
	for _s in range(30):
		fx._process(0.05)
	var st_walk: Dictionary = fx.call("get_debug_state")
	_check(st_walk.activity == "walk" and not st_walk.active and int(st_walk.redraw_count) == 0, "Steady walk state incurs zero redraws")

	mock.snap["activity"] = "idle"
	fx.call("reset_redraw_counter")
	for _s in range(30):
		fx._process(0.05)
	var st_idle: Dictionary = fx.call("get_debug_state")
	_check(st_idle.activity == "idle" and not st_idle.active and int(st_idle.redraw_count) == 0, "Steady idle state incurs zero redraws")

	mock.queue_free()
	await _frames(2)


func _test_bidirectional_greet_and_multi_resident() -> void:
	var street := Node2D.new()
	add_child(street)

	# 2a. 双向邻里相遇（greet）
	var a := _MockLifeAgent.new()
	a.position = Vector2(100.0, 200.0)
	a.resident = _make_inst("res_0001", "大橘座")
	var fx_a: Node2D = LIFE_FX_SCRIPT.new()
	fx_a.name = "ResidentLifeFX"
	a.add_child(fx_a)
	street.add_child(a)

	var b := _MockLifeAgent.new()
	b.position = Vector2(210.0, 200.0)
	b.resident = _make_inst("res_0002", "奶糖")
	var fx_b: Node2D = LIFE_FX_SCRIPT.new()
	fx_b.name = "ResidentLifeFX"
	b.add_child(fx_b)
	street.add_child(b)
	await _frames(2)

	a.snap = {"activity": "greet", "elapsed": 0.6, "partner_uid": "res_0002", "target_id": "", "facing": 1.0, "speaking": true}
	b.snap = {"activity": "greet", "elapsed": 0.6, "partner_uid": "res_0001", "target_id": "", "facing": -1.0, "speaking": false}
	for _s in range(6):
		fx_a._process(0.05)
		fx_b._process(0.05)

	var sta: Dictionary = fx_a.call("get_debug_state")
	var stb: Dictionary = fx_b.call("get_debug_state")
	_check(sta.active and stb.active and sta.activity == "greet" and stb.activity == "greet", "Both neighbors activate greet FX")
	_check(not bool(sta.is_responder) and bool(stb.is_responder), "Encounter assigns complementary initiator/responder roles")
	_check(is_equal_approx(float(sta.partner_dir), 1.0) and is_equal_approx(float(stb.partner_dir), -1.0), "Neighbors orient greet cues toward each other")

	# 伙伴提前退场容错
	b.queue_free()
	await _frames(3)
	for _s in range(4):
		fx_a._process(0.05)
	_check(bool(fx_a.call("get_debug_state").active), "Remaining neighbor handles departed partner without error")

	# 2b. 多居民错相防同步闪烁 + 空闲零开销
	var crowd: Array[Node2D] = []
	var phases := {}
	for i in range(6):
		var m := _MockLifeAgent.new()
		m.position = Vector2(float(i) * 90.0, 320.0)
		m.resident = _make_inst("res_crowd_%02d" % i, "猫%d" % i)
		var f: Node2D = LIFE_FX_SCRIPT.new()
		f.name = "ResidentLifeFX"
		m.add_child(f)
		street.add_child(m)
		crowd.append(f)
	await _frames(2)

	var total_idle_redraws := 0
	for f in crowd:
		var st: Dictionary = f.call("get_debug_state")
		phases[snappedf(float(st.phase_offset), 0.001)] = true
		f.call("reset_redraw_counter")
	for _step in range(20):
		for f in crowd:
			f._process(0.05)
	for f in crowd:
		total_idle_redraws += int(f.call("get_debug_state").redraw_count)
	_check(phases.size() >= 5, "Multiple residents have distinct phase offsets (%d unique / 6)" % phases.size())
	_check(total_idle_redraws == 0, "Six idle residents incur zero redraws (actual=%d)" % total_idle_redraws)

	# 全部激活不同活动后检查节点数恒定与节流重绘
	var multi_acts := ["butterfly", "sun", "rest", "shelter", "work", "visit"]
	for i in range(crowd.size()):
		var parent_m := crowd[i].get_parent() as _MockLifeAgent
		parent_m.snap["activity"] = multi_acts[i]
		crowd[i].call("reset_redraw_counter")
	for _step in range(10):
		for f in crowd:
			f._process(0.02) # 0.2s total at 50Hz input; throttled to ~22Hz
	var total_active_redraws := 0
	var max_children := 0
	for f in crowd:
		var st: Dictionary = f.call("get_debug_state")
		total_active_redraws += int(st.redraw_count)
		max_children = maxi(max_children, int(st.child_count))
	_check(max_children == 0, "Multi-resident active FX creates zero extra child nodes")
	_check(total_active_redraws >= 6 and total_active_redraws <= 42, "Multi-resident redraws throttled cleanly (total=%d for 6x10 ticks)" % total_active_redraws)

	street.queue_free()
	await _frames(2)


func _test_pause_and_reattach_isolation() -> void:
	var holder := Node2D.new()
	holder.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(holder)

	var m := _MockLifeAgent.new()
	m.resident = _make_inst("res_pause", "煤球")
	m.snap = {"activity": "butterfly", "elapsed": 1.0, "partner_uid": "", "target_id": "", "facing": 1.0, "speaking": false}
	var fx: Node2D = LIFE_FX_SCRIPT.new()
	fx.name = "ResidentLifeFX"
	m.add_child(fx)
	holder.add_child(m)
	await _frames(4)

	# 暂停树冻结 _process 重绘
	fx.call("reset_redraw_counter")
	get_tree().paused = true
	await _frames(8)
	var paused_redraws := int(fx.call("get_debug_state").redraw_count)
	_check(paused_redraws == 0, "SceneTree pause halts ResidentLifeFX redraws (got=%d)" % paused_redraws)
	get_tree().paused = false
	await _frames(6)
	var resumed_redraws := int(fx.call("get_debug_state").redraw_count)
	_check(resumed_redraws > 0, "ResidentLifeFX resumes smoothly after unpause (got=%d)" % resumed_redraws)

	# 连续 3 次 remove_child / add_child 重挂：不重复建节点、正确恢复无阴影材质且不报错
	for i in range(3):
		holder.remove_child(m)
		await _frames(1)
		_check(fx.material == null, "Detach #%d releases CanvasItemMaterial cleanly" % (i + 1))
		holder.add_child(m)
		await _frames(2)
		_check(fx.material != null, "Reattach #%d restores unshaded material cleanly" % (i + 1))
		_check(fx.get_child_count() == 0 and m.find_children("ResidentLifeFX*", "", false, false).size() == 1, "Reattach #%d preserves single FX node with zero child leak" % (i + 1))

	holder.queue_free()
	await _frames(2)


func _test_real_town_shops_and_resident_panel() -> void:
	await _set_viewport_size(Vector2i(720, 1600))
	if not await _enter_town():
		return

	# 4a. 真实主城居民与店铺 FX 挂载校验
	_check(town._animal_agents.size() >= 3, "Town spawns starter resident agents")
	for ag in town._animal_agents:
		var fx_list: Array = ag.find_children("ResidentLifeFX*", "", false, false)
		_check(fx_list.size() == 1, "Each TownWorld AnimalAgent has exactly 1 ResidentLifeFX")

	var meal_nodes: Array = town._building_nodes.get("shop_cat_meal", [])
	var groom_nodes: Array = town._building_nodes.get("shop_grooming", [])
	var pier_nodes: Array = town._building_nodes.get("producer_pier", [])
	var tree_nodes: Array = town._building_nodes.get("decor_cat_tree", [])
	_check(not meal_nodes.is_empty() and not groom_nodes.is_empty(), "Starter shops exist in TownWorld")
	var meal_shop: Node2D = meal_nodes[0]
	var groom_shop: Node2D = groom_nodes[0]
	var meal_fx := meal_shop.get_node_or_null("BuildingVisitFX")
	var groom_fx := groom_shop.get_node_or_null("BuildingVisitFX")
	_check(meal_fx != null and groom_fx != null, "Shop buildings mount BuildingVisitFX")
	if not pier_nodes.is_empty():
		_check(pier_nodes[0].get_node_or_null("BuildingVisitFX") == null, "Producer building does not mount BuildingVisitFX")
	if not tree_nodes.is_empty():
		_check(tree_nodes[0].get_node_or_null("BuildingVisitFX") == null, "Decor building does not mount BuildingVisitFX")

	# 4b. 店铺空闲零重绘且零同级扫描、路过 walk 不误触、真实到访激活蒸汽/迎客、离场恢复零重绘
	# 先暂停所有真实居民的巡街，避免干扰本项店铺到访确定性测试
	for ag in town._animal_agents:
		ag.set_process(false)
		ag.stop_visit()
	await _frames(2)

	meal_fx.call("refresh_visit_state", true)
	groom_fx.call("refresh_visit_state", true)
	meal_fx.call("reset_redraw_counter")
	for _s in range(20):
		meal_fx._process(0.05)
	var meal_idle: Dictionary = meal_fx.call("get_debug_state")
	_check(not meal_idle.occupied and is_equal_approx(float(meal_idle.alpha), 0.0) and int(meal_idle.redraw_count) == 0, "Idle shop has zero redraw overhead")
	_check(int(meal_idle.sibling_scan_count) == 0, "Idle shop with no visit_slots entry skips sibling scans (scans=%d)" % int(meal_idle.sibling_scan_count))

	# 放入一位共享接口访客并登记 visit_slots：先处于 walk（前往途中，不应触发蒸汽）
	var visitor := _MockLifeAgent.new()
	visitor.position = meal_shop.position + Vector2(18.0, 22.0)
	visitor.resident = _make_inst("res_shop_vis", "团子")
	visitor.snap = {"activity": "walk", "elapsed": 0.4, "partner_uid": "", "target_id": meal_shop.instance_id, "facing": 1.0, "speaking": false}
	town._ysort_objects.add_child(visitor)
	GameManager.visit_slots[meal_shop.instance_id] = visitor.resident.uid
	meal_fx.call("refresh_visit_state", true)
	_check(not bool(meal_fx.call("get_debug_state").occupied), "Walking-to-shop resident does not falsely trigger shop visit FX")

	# 抵达后进入 visit -> 激活蒸汽模式；再测 groom_shop 的 work -> 激活迎客模式
	visitor.snap["activity"] = "visit"
	meal_fx.call("refresh_visit_state", false)
	for _s in range(8):
		meal_fx._process(0.05)
	var meal_busy: Dictionary = meal_fx.call("get_debug_state")
	_check(bool(meal_busy.occupied) and float(meal_busy.alpha) > 0.5 and meal_busy.mode == "steam", "Active visit triggers restrained steam FX on food shop")

	GameManager.visit_slots.erase(meal_shop.instance_id)
	GameManager.visit_slots[groom_shop.instance_id] = visitor.resident.uid
	visitor.snap = {"activity": "work", "elapsed": 1.5, "partner_uid": "", "target_id": groom_shop.instance_id, "facing": -1.0, "speaking": false}
	groom_fx.call("refresh_visit_state", false)
	for _s in range(8):
		groom_fx._process(0.05)
	var groom_busy: Dictionary = groom_fx.call("get_debug_state")
	_check(bool(groom_busy.occupied) and float(groom_busy.alpha) > 0.5 and groom_busy.mode == "welcome", "Active work triggers restrained welcome FX on grooming shop")

	# 访客离开并释放预约后店铺淡出并归零重绘与零同级扫描
	GameManager.visit_slots.erase(groom_shop.instance_id)
	visitor.queue_free()
	await _frames(2)
	meal_fx.call("refresh_visit_state", false)
	groom_fx.call("refresh_visit_state", false)
	for _s in range(14):
		meal_fx._process(0.05)
		groom_fx._process(0.05)
	meal_fx.call("reset_redraw_counter")
	for _s in range(20):
		meal_fx._process(0.05)
	var meal_after: Dictionary = meal_fx.call("get_debug_state")
	_check(not bool(meal_after.occupied) and int(meal_after.redraw_count) == 0 and int(meal_after.sibling_scan_count) == 0, "Shop returns to zero redraw and zero scan overhead after visitor leaves")

	# 4c. 店铺热潮/缺料/移动重设/重挂/夜间与多缩放下点击与标签兼容
	meal_shop.set_fever(true)
	meal_shop.set_shortage_text("缺三文鱼!")
	meal_shop.setup(meal_shop.data, meal_shop.grid_origin, meal_shop.level)
	_check(meal_shop.find_children("BuildingVisitFX*", "", false, false).size() == 1, "Re-running TownBuilding.setup (move) does not duplicate BuildingVisitFX")
	_check(meal_shop.hit_test(meal_shop.position + Vector2(0.0, -70.0)), "Shop hit_test remains accurate with BuildingVisitFX active")

	# 重挂店铺验证材质恢复与无重复节点
	town._ysort_objects.remove_child(meal_shop)
	await _frames(1)
	_check(meal_fx.material == null, "Shop detach releases BuildingVisitFX material")
	town._ysort_objects.add_child(meal_shop)
	await _frames(2)
	_check(meal_fx.material != null and meal_shop.find_children("BuildingVisitFX*", "", false, false).size() == 1, "Shop reattach restores BuildingVisitFX cleanly")

	# 夜间与多缩放检查（0.55 / 1.0 / 1.5）
	TimeWeatherManager.current_phase_id = "night"
	TimeWeatherManager.phase_changed.emit("night", "夜市", TimeWeatherManager.get_phase_tint())
	for z in [0.55, 1.0, 1.5]:
		town._camera.set_target_zoom_immediate(z)
		await _frames(2)
	_check(meal_shop._label.material != null and meal_shop.hit_test(meal_shop.position + Vector2(0.0, -70.0)), "Night mode & zoom levels preserve building unshaded labels and hit_test")
	meal_shop.set_fever(false)
	meal_shop.set_shortage_text("")
	TimeWeatherManager.current_phase_id = "morning"
	TimeWeatherManager.phase_changed.emit("morning", "清晨", TimeWeatherManager.get_phase_tint())

	# 4d. 全 9 种活动状态文案映射检查
	var journey = town._journey
	var test_inst: ResidentInstance = ResidentManager.resident_instances[0]
	var partner_inst: ResidentInstance = ResidentManager.resident_instances[1]
	var act_expectations := {
		"walk": "散步",
		"idle": "张望",
		"sun": "晒太阳",
		"butterfly": "追蝴蝶",
		"shelter": "听雨",
		"rest": "打盹",
		"work": "值班",
		"greet": partner_inst.nickname,
		"visit": "鲜食猫饭馆",
	}
	for act_key in act_expectations.keys():
		var desc: String = journey.call("_describe_activity", {
			"activity": act_key,
			"target_id": meal_shop.instance_id,
			"partner_uid": partner_inst.uid,
		}, test_inst)
		_check(desc.begins_with("此刻 ·") and str(act_expectations[act_key]) in desc, "Activity copy readable for %s: %s" % [act_key, desc])

	# 4e. 不同好感等级回应区分检查（Lv.1 / Lv.3 / Lv.5）
	var open_1: String = journey.call("_opening_resident_line", _make_inst("u1", "猫1", 1), {"activity": "idle"})
	var open_3: String = journey.call("_opening_resident_line", _make_inst("u3", "猫3", 3), {"activity": "idle"})
	var open_5: String = journey.call("_opening_resident_line", _make_inst("u5", "猫5", 5), {"activity": "idle"})
	_check(open_1 != open_3 and open_3 != open_5 and open_1 != open_5, "Opening lines differ across bond levels 1/3/5")

	var pat_1: String = journey.call("_pat_reply", 1, true, true)
	var pat_3: String = journey.call("_pat_reply", 3, true, true)
	var pat_5: String = journey.call("_pat_reply", 5, true, true)
	_check(pat_1 != pat_3 and pat_3 != pat_5, "First-pat replies differ across bond levels 1/3/5")

	var feed_1: String = journey.call("_feed_bond_reply", 1, false)
	var feed_3: String = journey.call("_feed_bond_reply", 3, false)
	var feed_5: String = journey.call("_feed_bond_reply", 5, false)
	_check(feed_1 != feed_3 and feed_3 != feed_5, "Feed bond replies differ across bond levels 1/3/5")

	# 4f. 真实主城点击居民交互（720x1600 实测 + 真实摸头/喂食经济规则不变 + 暂停旧松手安全）
	for stray in town._stray_cats:
		if is_instance_valid(stray):
			stray.queue_free()
	town._stray_cats.clear()
	for ag in town._animal_agents:
		ag.set_process(true)
	var target_agent: Node2D = town._animal_agents[0]
	var target_inst: ResidentInstance = target_agent.resident
	target_inst.mood = 60.0
	target_inst.stamina = 70.0
	target_inst.bond_level = 2
	target_inst.bond_exp = 0
	InventoryManager.add_item("fish_common", 5)

	# 使用公共方法 visit_landmark 稳定立于喷泉前道路格并居中对焦，确保真实点击精确命中居民而不被建筑或流浪猫遮挡
	target_agent.visit_landmark(Vector2i(22, 24), "")
	var clear_pos: Vector2 = target_agent.position
	for i in range(1, town._animal_agents.size()):
		town._animal_agents[i].visit_landmark(Vector2i(14, 18), "")
	town._camera.set_target_zoom_immediate(1.0)
	town._camera.position = clear_pos
	await _frames(3)

	_check(target_agent.is_point_inside(clear_pos + Vector2(0.0, -45.0)), "AnimalAgent click hitbox intact with ResidentLifeFX attached")

	var coins_before := EconomyManager.coins
	var fish_before := InventoryManager.get_count("fish_common")
	var mood_before := target_inst.mood
	var bond_exp_before := target_inst.bond_exp

	# 真实屏幕点击打开居民详情面板
	var screen_pt: Vector2 = town.get_viewport().get_canvas_transform() * (clear_pos + Vector2(0.0, -45.0))
	_push_mouse(screen_pt, true)
	_push_mouse(screen_pt, false)
	await _frames(4)

	var layer: CanvasLayer = town._overlay_layer
	_check(layer.get_child_count() == 1, "Tapping real resident opens resident detail panel")
	if layer.get_child_count() == 1:
		var panel: Control = layer.get_child(0) as Control
		_check_resident_panel_layout(panel, "720x1600")

		# 仅打开面板绝不触发任何发钱/发食材/属性增长
		_check(EconomyManager.coins == coins_before and InventoryManager.get_count("fish_common") == fish_before, "Opening resident panel grants zero coins/fish")
		_check(is_equal_approx(target_inst.mood, mood_before) and target_inst.bond_exp == bond_exp_before, "Opening resident panel grants zero mood/bond_exp")

		var pat_btn := panel.find_child("PatButton", true, false) as Button
		var feed_btn := panel.find_child("FeedButton", true, false) as Button
		var reply_lbl := panel.find_child("ResidentReplyLabel", true, false) as Label
		var status_lbl := panel.find_child("ResidentStatusLabel", true, false) as Label

		# 首次摸头：保留原有真实奖励（心情 +8、羁绊经验 +8、小鱼 +1、金币不变）
		await _click_control(pat_btn)
		_check(EconomyManager.coins == coins_before, "Pat grants zero coins")
		_check(is_equal_approx(target_inst.mood, mood_before + 8.0), "First pat today adds exact +8 mood")
		_check(target_inst.bond_exp == bond_exp_before + 8, "First pat today adds exact +8 bond_exp")
		_check(InventoryManager.get_count("fish_common") == fish_before + 1, "First pat today adds exact +1 fish_common")
		var fx_target := target_agent.get_node_or_null("ResidentLifeFX")
		_check(fx_target != null and str(fx_target.call("get_debug_state").pulse_kind) == "pat", "Pat triggers ResidentLifeFX pat pulse")

		# 当日第二次摸头：纯文案表现，零额外奖励
		var mood_after_pat1 := target_inst.mood
		var bond_after_pat1 := target_inst.bond_exp
		var fish_after_pat1 := InventoryManager.get_count("fish_common")
		await _click_control(pat_btn)
		_check(is_equal_approx(target_inst.mood, mood_after_pat1) and target_inst.bond_exp == bond_after_pat1 and InventoryManager.get_count("fish_common") == fish_after_pat1, "Second pat same day grants zero extra reward")
		_check("耳朵" in reply_lbl.text, "Lv.2 repeat pat shows Lv.2 bond reply")

		# 喂食：保留原有 1 鲜鱼消耗与 ResidentManager.feed_resident 结算 + 好感文案
		var fish_before_feed := InventoryManager.get_count("fish_common")
		var stamina_before_feed := target_inst.stamina
		await _click_control(feed_btn)
		_check(InventoryManager.get_count("fish_common") == fish_before_feed - 1, "Feed consumes exact 1 fish")
		_check(target_inst.stamina > stamina_before_feed and EconomyManager.coins == coins_before, "Feed restores stamina via original rule with zero coins added")
		_check("香喷喷" in reply_lbl.text and "小鱼最合胃口" in reply_lbl.text, "Feed reply preserves core summary plus Lv.2 bond reaction")
		_check("小熟络" in status_lbl.text or "好伙伴" in status_lbl.text, "Status displays bond tier title")

		# 暂停/失焦期间旧按下被取消，恢复后旧松手不误触喂食
		var fish_stale := InventoryManager.get_count("fish_common")
		var feed_center := feed_btn.get_global_rect().get_center()
		_push_mouse(feed_center, true)
		await _frames(1)
		_notify_root([OUT, PAUSE])
		await _frames(2)
		_notify_root([IN_FOCUS, RESUME])
		await _frames(3)
		_push_mouse(feed_center, false)
		await _frames(2)
		_check(InventoryManager.get_count("fish_common") == fish_stale, "Stale release on FeedButton after pause/resume does not feed")

		# 关闭面板并确认居民恢复 _process
		town.request_back()
		await _frames(3)
		_check(layer.get_child_count() == 0 and target_agent.is_processing(), "Closing resident panel restores agent processing")

	# 4g. 同 UID 热读档 / 切档 / 延迟释放 agent 后旧面板防护与安全重开回归
	await _test_hot_reload_stale_panel_guards(meal_shop)

	# 4h. 1080x1920 分辨率复测居民详情面板布局
	await _set_viewport_size(Vector2i(1080, 1920))
	var fresh_agent: Node2D = town._animal_agents[0]
	fresh_agent.visit_landmark(Vector2i(22, 24), "")
	clear_pos = fresh_agent.position
	town._camera.set_target_zoom_immediate(1.0)
	town._camera.position = clear_pos
	await _frames(3)
	var screen_pt_hd: Vector2 = town.get_viewport().get_canvas_transform() * (clear_pos + Vector2(0.0, -45.0))
	_push_mouse(screen_pt_hd, true)
	_push_mouse(screen_pt_hd, false)
	await _frames(4)
	_check(layer.get_child_count() == 1, "1080x1920 tapping resident opens panel")
	if layer.get_child_count() == 1:
		var panel_hd: Control = layer.get_child(0) as Control
		_check_resident_panel_layout(panel_hd, "1080x1920")
		town.request_back()
		await _frames(3)
		_check(layer.get_child_count() == 0 and town.is_town_idle(), "1080x1920 panel closes cleanly back to idle town")


func _test_hot_reload_stale_panel_guards(meal_shop: Node2D) -> void:
	var layer: CanvasLayer = town._overlay_layer

	# 5a. 同帧热读档（同 UID 更换 ResidentInstance 实例）：旧面板立即安全退出，
	#     同帧触发原 PatButton / FeedButton / RecallButton / PhotoButton 绝不扣鱼、发奖、离岗或拍合照
	TimeWeatherManager.day_number += 1
	var agent_a: Node2D = town._animal_agents[0]
	var inst_a: ResidentInstance = agent_a.resident
	var uid_a: String = inst_a.uid
	ResidentManager.assign_instance(meal_shop.instance_id, uid_a)
	await _frames(2)
	town._journey.show_resident(agent_a)
	await _frames(3)
	_check(layer.get_child_count() == 1, "Hot-reload early test opens resident panel")
	var old_panel: Control = layer.get_child(-1) as Control
	var old_pat := old_panel.find_child("PatButton", true, false) as Button
	var old_feed := old_panel.find_child("FeedButton", true, false) as Button
	var old_recall := old_panel.find_child("RecallButton", true, false) as Button
	var old_photo := old_panel.find_child("PhotoButton", true, false) as Button
	_check(old_pat != null and old_feed != null and old_recall != null and old_photo != null, "Assigned resident panel exposes Pat/Feed/Recall/Photo")

	ResidentManager.apply_dict(ResidentManager.to_dict())
	var swapped_inst := ResidentManager.get_instance_by_uid(uid_a)
	_check(swapped_inst != null and swapped_inst != inst_a, "Hot reload swaps ResidentInstance while keeping same UID")

	var fish_snap := EconomyManager.fish
	var coins_snap := EconomyManager.coins
	var story_snap := SaveManager.story.duplicate(true)
	var roster_snap := ResidentManager.to_dict().duplicate(true)

	# 即使同帧直接触发旧按钮信号，也必须完全忽略且零报错
	old_pat.pressed.emit()
	old_feed.pressed.emit()
	old_recall.pressed.emit()
	old_photo.pressed.emit()
	await _frames(3)

	_check(EconomyManager.fish == fish_snap and EconomyManager.coins == coins_snap, "Same-frame stale Pat/Feed after hot reload mutates zero fish/coins")
	_check(SaveManager.story == story_snap and ResidentManager.to_dict() == roster_snap, "Same-frame stale Recall/Photo/Pat/Feed leaves story & roster untouched")
	_check(not is_instance_valid(old_panel) and layer.get_child_count() == 0, "Stale panel safely dismissed and freed after hot reload")

	# 5b. 延迟路径：打开面板 -> 热读档 -> _schedule_neighbors(1.0) 销毁旧 agent 等 6 帧 -> 真实点击原按钮位置零报错零变更
	town._schedule_neighbors(1.0)
	await _frames(6)
	var agent_b: Node2D = town._animal_agents[0]
	var inst_b: ResidentInstance = agent_b.resident
	ResidentManager.unassign_instance(inst_b.uid)
	await _frames(2)
	town._journey.show_resident(agent_b)
	await _frames(3)
	var late_panel: Control = layer.get_child(-1) as Control
	var late_feed := late_panel.find_child("FeedButton", true, false) as Button
	var late_assign := late_panel.find_child("AssignButton", true, false) as Button
	_check(late_feed != null and late_assign != null, "Unassigned resident panel exposes Feed/Assign")
	var late_click_pos := late_feed.get_global_rect().get_center()

	var fish_late := EconomyManager.fish
	var coins_late := EconomyManager.coins
	var roster_late := ResidentManager.to_dict().duplicate(true)
	var story_late := SaveManager.story.duplicate(true)
	ResidentManager.apply_dict(ResidentManager.to_dict())
	town._schedule_neighbors(1.0)
	await _frames(6)
	_check(not is_instance_valid(agent_b), "Old agent freed after hot reload + _schedule_neighbors")
	_check(not is_instance_valid(late_panel) and layer.get_child_count() == 0, "Late stale panel freed and overlay layer empty before new click")

	# 确定性安排重建居民到不覆盖原按钮落点的可用路格，验证空白处延迟点击零误扣与零旧会话
	var late_world_pos: Vector2 = town.get_viewport().get_canvas_transform().affine_inverse() * late_click_pos
	var safe_road_cell: Vector2i = town._road_list[0]
	var max_road_dist: float = -1.0
	var hit_road_cell := Vector2i(-1, -1)
	var best_hit_dist := INF
	for rc: Vector2i in town._road_list:
		var rpos: Vector2 = IsoGrid.grid_to_world_elev(rc, TownMapLayout.get_elevation(rc))
		var dist_to_click: float = rpos.distance_to(late_world_pos)
		if dist_to_click > max_road_dist:
			max_road_dist = dist_to_click
			safe_road_cell = rc
		if Rect2(-60, -107, 120, 139).has_point(late_world_pos - rpos):
			var center_dist: float = (rpos + Vector2(0.0, -37.5)).distance_to(late_world_pos)
			if center_dist < best_hit_dist:
				best_hit_dist = center_dist
				hit_road_cell = rc
	for ag in town._animal_agents:
		if is_instance_valid(ag):
			ag.visit_landmark(safe_road_cell, "")
	await _frames(2)
	var all_clear := true
	for ag in town._animal_agents:
		if is_instance_valid(ag) and ag.is_point_inside(late_world_pos):
			all_clear = false
	_check(all_clear, "Rebuilt residents parked on non-overlapping road cell before empty-spot click")

	_push_mouse(late_click_pos, true)
	await _frames(2)
	_push_mouse(late_click_pos, false)
	await _frames(4)
	_check(not is_instance_valid(late_panel) and layer.get_child_count() == 0, "Late stale panel safely closed without freed-capture or tree_exited errors")
	_check(EconomyManager.fish == fish_late and EconomyManager.coins == coins_late and ResidentManager.to_dict() == roster_late and SaveManager.story == story_late, "Late real push_input click after hot reload mutates zero state")

	# 单独将新居民放置到覆盖该点的路格，验证全新点击可打开新实例面板、无副作用并干净关闭
	if _check(hit_road_cell.x >= 0 and not town._animal_agents.is_empty(), "Found valid road cell covering late_click_pos for new resident hit check"):
		var fresh_hit_agent: Node2D = town._animal_agents[0]
		var fresh_hit_inst: ResidentInstance = fresh_hit_agent.resident
		_check(fresh_hit_inst != null and fresh_hit_inst != inst_b, "Rebuilt resident at late_click_pos is a new ResidentInstance")
		fresh_hit_agent.visit_landmark(hit_road_cell, "")
		await _frames(2)
		_check(fresh_hit_agent.is_point_inside(late_world_pos), "New resident positioned on road cell covers late_click_pos")
		var fish_hit := EconomyManager.fish
		var coins_hit := EconomyManager.coins
		var roster_hit := ResidentManager.to_dict().duplicate(true)
		var story_hit := SaveManager.story.duplicate(true)
		var mood_hit := fresh_hit_inst.mood
		var bond_hit := fresh_hit_inst.bond_exp
		_push_mouse(late_click_pos, true)
		await _frames(2)
		_push_mouse(late_click_pos, false)
		await _frames(4)
		_check(layer.get_child_count() == 1, "Fresh click on new resident at late_click_pos opens new resident panel")
		var ctx_after: Dictionary = town._journey._resident_ctx
		_check(ctx_after.get("inst") == fresh_hit_inst and ctx_after.get("inst") != inst_b, "Opened panel binds to new ResidentInstance rather than old session")
		_check(EconomyManager.fish == fish_hit and EconomyManager.coins == coins_hit and ResidentManager.to_dict() == roster_hit and SaveManager.story == story_hit, "Opening new resident panel via late_click_pos mutates zero economy/roster/story")
		_check(is_equal_approx(fresh_hit_inst.mood, mood_hit) and fresh_hit_inst.bond_exp == bond_hit, "Opening new resident panel via late_click_pos mutates zero mood/bond")
		town.request_back()
		await _frames(3)
		_check(layer.get_child_count() == 0 and fresh_hit_agent.is_processing(), "New resident panel opened at late_click_pos closes cleanly and restores agent")

	# 5c. 槽号变更（SaveManager.slot 变化）防护：旧面板拒绝操作并安全退出
	var agent_c: Node2D = town._animal_agents[0]
	town._journey.show_resident(agent_c)
	await _frames(3)
	var slot_panel: Control = layer.get_child(-1) as Control
	var slot_pat := slot_panel.find_child("PatButton", true, false) as Button
	var orig_slot := SaveManager.slot
	var fish_slot := EconomyManager.fish
	var story_slot := SaveManager.story.duplicate(true)
	SaveManager.slot = 2 if orig_slot != 2 else 1
	slot_pat.pressed.emit()
	await _frames(3)
	SaveManager.slot = orig_slot
	_check(EconomyManager.fish == fish_slot and SaveManager.story == story_slot, "Slot change blocks stale PatButton mutation")
	_check(not is_instance_valid(slot_panel) and layer.get_child_count() == 0, "Slot change safely dismisses stale panel")

	# 5d. 热读档后重新打开新居民面板，正常摸头与喂食奖励完整有效
	var live_agent: Node2D = town._animal_agents[0]
	var live_inst: ResidentInstance = live_agent.resident
	live_inst.mood = 50.0
	live_inst.stamina = 60.0
	TimeWeatherManager.day_number += 1
	InventoryManager.add_item("fish_common", 5)
	town._journey.show_resident(live_agent)
	await _frames(3)
	_check(layer.get_child_count() == 1, "Fresh resident panel reopens cleanly after hot reload")
	if layer.get_child_count() == 1:
		var fresh_panel: Control = layer.get_child(-1) as Control
		var fresh_pat := fresh_panel.find_child("PatButton", true, false) as Button
		var fresh_feed := fresh_panel.find_child("FeedButton", true, false) as Button
		var fish_before := EconomyManager.fish
		var bond_before := live_inst.bond_exp
		await _click_control(fresh_pat)
		_check(EconomyManager.fish == fish_before + 1 and live_inst.bond_exp == bond_before + 8, "Reopened panel pat awards normal +1 fish and +8 bond_exp")
		var fish_before_feed := EconomyManager.fish
		await _click_control(fresh_feed)
		_check(EconomyManager.fish == fish_before_feed - 1 and live_inst.stamina > 60.0, "Reopened panel feed consumes 1 fish and restores stamina")
		town.request_back()
		await _frames(3)
		_check(layer.get_child_count() == 0 and live_agent.is_processing(), "Reopened panel closes cleanly and restores live agent")

	# 5e. 与真实 AnimalAgent.life_snapshot() 联调：真实相遇 greet + 真实到访 shop_cat_meal 联动 ResidentLifeFX 与 BuildingVisitFX
	if town._animal_agents.size() >= 2 and town._animal_agents[0].has_method("life_snapshot"):
		var ra: Node2D = town._animal_agents[0]
		var rb: Node2D = town._animal_agents[1]
		ra.stop_visit()
		rb.stop_visit()
		for _i in range(6):
			ra._process(0.2)
			rb._process(0.2)
		ra._cooldown = 0.0
		rb._cooldown = 0.0
		ra.position = Vector2(-56.0, 0.0)
		rb.position = Vector2(56.0, 0.0)
		if town._animal_agents.size() >= 3:
			town._animal_agents[2].position = Vector2(700.0, 0.0)
		if ra.greet(rb):
			var fx_ra := ra.get_node_or_null("ResidentLifeFX")
			var fx_rb := rb.get_node_or_null("ResidentLifeFX")
			for _k in range(6):
				fx_ra._process(0.05)
				fx_rb._process(0.05)
			var s_ra: Dictionary = fx_ra.call("get_debug_state")
			var s_rb: Dictionary = fx_rb.call("get_debug_state")
			_check(s_ra.activity == "greet" and s_rb.activity == "greet" and s_ra.active and s_rb.active, "Live AnimalAgent greet drives both ResidentLifeFX nodes")
			_check(bool(s_ra.is_responder) != bool(s_rb.is_responder), "Live AnimalAgent greet assigns complementary echo roles")
		ra.stop_visit()
		rb.stop_visit()
		# 真实到访 shop_cat_meal 并走到 STAY 阶段，联动 BuildingVisitFX 蒸汽
		var meal_fx := meal_shop.get_node_or_null("BuildingVisitFX")
		if ra.visit_site(meal_shop.instance_id):
			for _t in range(450):
				ra._process(0.2)
				if str(ra.call("life_snapshot").activity) == "visit":
					break
			_check(str(ra.call("life_snapshot").activity) == "visit", "Live AnimalAgent arrives at shop_cat_meal into visit state")
			var fx_ra2 := ra.get_node_or_null("ResidentLifeFX")
			fx_ra2._process(0.05)
			meal_fx.call("refresh_visit_state", false)
			for _s in range(8):
				meal_fx._process(0.05)
			_check(bool(fx_ra2.call("get_debug_state").active) and bool(meal_fx.call("get_debug_state").occupied), "Live shop arrival activates both ResidentLifeFX and BuildingVisitFX")
			ra.stop_visit()
			meal_fx.call("refresh_visit_state", true)


func _check_resident_panel_layout(panel: Control, tag: String) -> void:
	var vp := get_viewport().get_visible_rect().size
	var vp_rect := Rect2(Vector2.ZERO, vp)
	var act_lbl := panel.find_child("ResidentActivityLabel", true, false) as Label
	var status_lbl := panel.find_child("ResidentStatusLabel", true, false) as Label
	var reply_lbl := panel.find_child("ResidentReplyLabel", true, false) as Label
	var pat_btn := panel.find_child("PatButton", true, false) as Button
	var feed_btn := panel.find_child("FeedButton", true, false) as Button
	var photo_btn := panel.find_child("PhotoButton", true, false) as Button

	_check(act_lbl != null and status_lbl != null and reply_lbl != null, tag + ": resident info labels exist")
	_check(pat_btn != null and feed_btn != null and photo_btn != null, tag + ": resident action buttons exist")
	if act_lbl == null or pat_btn == null or feed_btn == null or photo_btn == null:
		return

	var r_act := act_lbl.get_global_rect()
	var r_pat := pat_btn.get_global_rect()
	var r_feed := feed_btn.get_global_rect()
	var r_photo := photo_btn.get_global_rect()

	print("LAYOUT_METRICS %s vp=%dx%d act=%s pat=%s feed=%s photo=%s" % [
		tag, int(vp.x), int(vp.y), str(r_act), str(r_pat), str(r_feed), str(r_photo)
	])

	_check(act_lbl.text.begins_with("此刻 ·") and r_act.size.x > 120.0 and r_act.size.y >= 24.0, tag + ": ResidentActivityLabel visible with text")
	_check(vp_rect.encloses(r_act.grow(-1.0)), tag + ": ResidentActivityLabel inside viewport")
	_check(r_pat.size.x >= 120.0 and r_pat.size.y >= 80.0 and vp_rect.encloses(r_pat.grow(-1.0)), tag + ": PatButton usable and inside viewport")
	_check(r_feed.size.x >= 120.0 and r_feed.size.y >= 80.0 and vp_rect.encloses(r_feed.grow(-1.0)), tag + ": FeedButton usable and inside viewport")
	_check(not r_pat.intersects(r_feed), tag + ": PatButton and FeedButton do not overlap")
	_check(not r_act.intersects(r_pat) and not r_act.intersects(r_feed), tag + ": Activity label does not overlap action buttons")
	_check(r_photo.size.x >= 120.0 and r_photo.size.y >= 80.0, tag + ": PhotoButton sized cleanly")
