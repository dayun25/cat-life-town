extends Node

## 小镇新鲜事真实主城界面回归（仅在 CatLifeSaveTest_ 隔离副本运行）
## 使用真实 TownWorld、真实 Viewport.push_input 与根节点通知，覆盖：
## 1. 不新增 HUD、不自动弹窗、菜单入口 HappeningsEntry 与既有 HarborCartEntry 共存
## 2. 720x1600 与 1080x1920 双竖屏几何、可视区域、无重叠与无节点堆积
## 3. D1 漂流木箱（满仓提示 -> 腾位免重开解锁 -> 取消不扣 -> 确认 +2 鱼 +1 南瓜 + 1s 开箱动效 -> 同日重开回看零重发）
## 4. D2 居民生日（真实居民昵称/头像/性格、缺鱼禁用 -> 后台暂停取消旧按压 -> 1h 离线鱼入库免重开解锁 -> 确认 -1 鱼 +4 繁荣）
## 5. D3 远方来信（具体寄件人、叠层遮盖清旧选择、热读档清旧选择、换槽清旧选择、写保护失败重试、确认 +2 繁荣）
## 6. 跨日清旧选择、同实例移出重挂与 request_ready 不重建不重发、关闭同帧旧回调忽略、返回原菜单与节点清理

const TownHappenings := preload("res://core/town_happenings.gd")

const OUT := NOTIFICATION_APPLICATION_FOCUS_OUT
const IN_FOCUS := NOTIFICATION_APPLICATION_FOCUS_IN
const PAUSE := NOTIFICATION_APPLICATION_PAUSED
const RESUME := NOTIFICATION_APPLICATION_RESUMED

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
		print("TOWN_HAPPENINGS_UI_REGRESSION_OK %d checks" % checks)
		get_tree().quit(0)
	else:
		push_error("TOWN_HAPPENINGS_UI_REGRESSION_FAILED passed=%d failed=%d" % [checks - failures, failures])
		get_tree().quit(1)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("TOWN_HAPPENINGS_UI_CHECK_FAILED: " + label)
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


func _ensure_visible_in_scroll(ctrl: Control) -> void:
	var p: Node = ctrl.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(ctrl)
			break
		p = p.get_parent()


func _click(button: BaseButton) -> void:
	_ensure_visible_in_scroll(button)
	await _frames(2)
	var center := button.get_global_rect().get_center()
	_push_mouse(center, true)
	_push_mouse(center, false)
	await _frames(2)


func _press_hold(button: BaseButton) -> void:
	_ensure_visible_in_scroll(button)
	await _frames(2)
	_push_mouse(button.get_global_rect().get_center(), true)
	await _frames(1)


func _release_at(button: BaseButton) -> void:
	_push_mouse(button.get_global_rect().get_center(), false)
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
	if not _check(not tree.paused and town.is_town_idle(), "TownWorld active and idle without auto-popup"):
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


func _open_menu() -> Control:
	var menu_btn: Button = town._system_btn
	await _click(menu_btn)
	var layer: CanvasLayer = town._overlay_layer
	if not _check(layer.get_child_count() == 1, "Menu button opens town menu panel"):
		return null
	return layer.get_child(0) as Control


func _open_happenings_from_menu(menu_panel: Control) -> Control:
	var layer: CanvasLayer = town._overlay_layer
	var entry := menu_panel.find_child("HappeningsEntry", true, false) as Button
	if not _check(entry != null and entry.is_visible_in_tree() and not entry.disabled, "Menu exposes enabled HappeningsEntry"):
		return null
	await _click(entry)
	var panel := layer.find_child("TownHappeningsPanel", false, false) as Control
	_check(panel != null and panel.is_visible_in_tree(), "HappeningsEntry opens TownHappeningsPanel")
	_check(layer.get_child_count() == 2 and not menu_panel.visible, "TownHappeningsPanel stacks over hidden menu")
	return panel


func _count_descendants(node: Node) -> int:
	var total := 0
	for ch in node.get_children():
		total += 1 + _count_descendants(ch)
	return total


func _set_item_count(item_id: String, target: int) -> void:
	var cur := InventoryManager.get_count(item_id)
	if cur > target:
		InventoryManager.consume_item(item_id, cur - target)
	elif cur < target:
		InventoryManager.add_item(item_id, target - cur)


func _check_panel_geometry(panel: Control, tag: String) -> void:
	var vp_rect := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var opt_a := panel.find_child("OptionA", true, false) as Button
	var opt_b := panel.find_child("OptionB", true, false) as Button
	var confirm := panel.find_child("Confirm", true, false) as Button
	var cancel := panel.find_child("Cancel", true, false) as Button
	var back := panel.find_child("BackButton", true, false) as Button
	_check(opt_a != null and opt_b != null, tag + ": OptionA and OptionB exist")
	_check(confirm != null and cancel != null and back != null, tag + ": Confirm/Cancel/BackButton exist")
	if confirm == null or cancel == null or back == null:
		return
	var r_confirm := confirm.get_global_rect()
	var r_cancel := cancel.get_global_rect()
	var r_back := back.get_global_rect()
	_check(r_confirm.size.x > 60.0 and r_confirm.size.y > 40.0 and vp_rect.encloses(r_confirm.grow(-1.0)), tag + ": Confirm visible inside viewport")
	_check(r_cancel.size.x > 60.0 and r_cancel.size.y > 40.0 and vp_rect.encloses(r_cancel.grow(-1.0)), tag + ": Cancel visible inside viewport")
	_check(not r_confirm.intersects(r_cancel), tag + ": Confirm and Cancel do not overlap")
	_check(r_back.size.x > 50.0 and r_back.size.y > 40.0 and vp_rect.encloses(r_back.grow(-1.0)), tag + ": BackButton visible inside viewport")


func _run_all() -> void:
	await _set_viewport_size(Vector2i(720, 1600))
	if not await _enter_town():
		return

	# 1. 不新增常驻 HUD，不自动弹窗
	_check(town._hud.find_child("*Happenings*", true, false) == null, "HUD stays clean without permanent Happenings controls")
	_check(town._overlay_layer.get_child_count() == 0, "No auto-popup on entering town")

	# 2. 菜单入口共存：HappeningsEntry + HarborCartEntry 均可点击且互不遮挡
	var menu_panel := await _open_menu()
	if menu_panel == null:
		return
	var h_entry := menu_panel.find_child("HappeningsEntry", true, false) as Button
	var c_entry := menu_panel.find_child("HarborCartEntry", true, false) as Button
	_check(h_entry != null and c_entry != null, "Menu exposes both HappeningsEntry and HarborCartEntry")
	if h_entry != null and c_entry != null:
		_check("漂流木箱" in h_entry.text and "●" in h_entry.text, "HappeningsEntry shows restrained new-event hint for D1 crate")
		_check(not h_entry.get_global_rect().intersects(c_entry.get_global_rect()), "HappeningsEntry and HarborCartEntry do not overlap")
		# 确认既有港湾餐车按钮仍可正常打开并退回原菜单
		await _click(c_entry)
		var cart_panel := town._overlay_layer.find_child("HarborCartPanel", false, false) as Control
		_check(cart_panel != null and cart_panel.is_visible_in_tree(), "Existing HarborCartEntry still opens HarborCartPanel")
		if cart_panel != null:
			cart_panel.request_back()
			await _frames(3)
		_check(menu_panel.visible and town._overlay_layer.get_child_count() == 1, "Closing HarborCartPanel returns to menu")

	# 3. 打开 TownHappeningsPanel（720x1600）并验证 D1 漂流木箱
	var panel := await _open_happenings_from_menu(menu_panel)
	if panel == null:
		return
	_check_panel_geometry(panel, "720x1600")

	var opt_a := panel.find_child("OptionA", true, false) as Button
	var opt_b := panel.find_child("OptionB", true, false) as Button
	var confirm := panel.find_child("Confirm", true, false) as Button
	var cancel := panel.find_child("Cancel", true, false) as Button
	var back := panel.find_child("BackButton", true, false) as Button
	var summary := panel.find_child("SummaryLabel", true, false) as Label
	var status_lbl := panel.find_child("StatusLabel", true, false) as Label
	var story_lbl := panel.find_child("StoryLabel", true, false) as Label
	var meta_lbl := panel.find_child("EventMetaLabel", true, false) as Label
	var stage := panel.find_child("HappeningsStage", true, false) as Control
	var outcome_banner := panel.find_child("OutcomeBanner", true, false) as Control

	var base_nodes := _count_descendants(panel)
	var pose0: Dictionary = stage.call("get_visual_pose")
	panel._process(0.25)
	panel._process(0.25)
	var pose1: Dictionary = stage.call("get_visual_pose")
	_check(not is_equal_approx(float(pose0.crate_bob_y), float(pose1.crate_bob_y)), "Crate stage animates water bobbing")
	_check(not is_equal_approx(float(pose0.ripple_phase), float(pose1.ripple_phase)), "Crate stage animates water ripples")
	_check(_count_descendants(panel) == base_nodes, "Animation frames create zero extra nodes")

	# 3a. 满仓拦截 -> 腾位免重开自动解锁（测试鲜鱼满仓与南瓜满仓两种情况）
	_set_item_count("fish_common", InventoryManager.capacity)
	await _frames(2)
	_check(opt_a.disabled and "空位不足" in opt_a.text, "OptionA disabled with space warning when fish_common is full")
	var coins_full_check := EconomyManager.coins
	var fish_full_check := InventoryManager.get_count("fish_common")
	await _click(opt_a)
	_check(confirm.disabled and EconomyManager.coins == coins_full_check and InventoryManager.get_count("fish_common") == fish_full_check, "Clicking disabled full OptionA does not select or mutate")

	# 满仓时分支 B 仍可选并可取消（不扣不发）
	await _click(opt_b)
	_check(not confirm.disabled and not cancel.disabled and "+18" in summary.text, "OptionB selectable while full and previews +18 coins")
	_check(EconomyManager.coins == coins_full_check, "Selecting OptionB does not award coins before Confirm")
	await _click(cancel)
	_check(confirm.disabled and cancel.disabled and EconomyManager.coins == coins_full_check, "Cancel clears selection with zero change")

	# 腾出鲜鱼空位 -> OptionA 无需重开自动解锁；再填满南瓜 -> 禁用；再腾南瓜 -> 自动解锁
	InventoryManager.consume_item("fish_common", 4)
	await _frames(2)
	_check(not opt_a.disabled, "OptionA re-enables without reopening after freeing fish space")
	_set_item_count("pumpkin", InventoryManager.capacity)
	await _frames(2)
	_check(opt_a.disabled and "空位不足" in opt_a.text, "OptionA disables when pumpkin has no room")
	InventoryManager.consume_item("pumpkin", 3)
	await _frames(2)
	_check(not opt_a.disabled, "OptionA re-enables without reopening after freeing pumpkin space")

	# 3b. D1 漂流木箱选择 A -> 选中期间满仓自动禁确认 -> 腾位自动恢复确认 -> 取消 -> 再次选 A 确认 -> 1s 开启反馈
	var fish_d1 := InventoryManager.get_count("fish_common")
	var pump_d1 := InventoryManager.get_count("pumpkin")
	await _click(opt_a)
	_check(not confirm.disabled and not cancel.disabled and "+2" in summary.text and "+1" in summary.text, "Crate OptionA previews +2 fish and +1 pumpkin")
	_check(InventoryManager.get_count("fish_common") == fish_d1 and InventoryManager.get_count("pumpkin") == pump_d1, "Preview does not grant crate items before Confirm")
	_set_item_count("fish_common", InventoryManager.capacity)
	await _frames(2)
	_check(confirm.disabled and "空间不足" in status_lbl.text, "Confirm auto-disables when warehouse fills mid-selection")
	_set_item_count("fish_common", fish_d1)
	await _frames(2)
	_check(not confirm.disabled, "Confirm auto-re-enables after freeing space without reopening")
	await _click(confirm)
	var core := TownHappenings.new()
	var snap_d1: Dictionary = core.snapshot()
	_check(snap_d1.kind == "crate" and snap_d1.done and snap_d1.choice == "A", "Crate OptionA resolved and recorded")
	_check(InventoryManager.get_count("fish_common") == fish_d1 + 2 and InventoryManager.get_count("pumpkin") == pump_d1 + 1, "Crate OptionA grants +2 fish_common and +1 pumpkin")
	_check(panel._feedback_timer > 0.5 and "已完成" in summary.text, "Crate OptionA triggers ~1s feedback")
	panel._process(0.35)
	var pose_open: Dictionary = stage.call("get_visual_pose")
	_check(float(pose_open.crate_lid_open) > 0.4, "Crate stage shows opening lid feedback during celebration")
	panel._process(0.85)
	_check(is_equal_approx(panel._feedback_timer, 0.0), "Crate celebration settles cleanly after ~1s")
	_check(_count_descendants(panel) == base_nodes, "No node accumulation after D1 crate resolution")

	# 3c. 关闭回原菜单 -> 菜单提示更新 -> 同日重开回看且绝不重发
	await _click(back)
	await _frames(3)
	_check(not is_instance_valid(panel) and menu_panel.visible and town._overlay_layer.get_child_count() == 1, "BackButton closes panel and restores menu")
	_check("已记" in h_entry.text and "●" not in h_entry.text, "Menu HappeningsEntry updates to calm revisited state after completion")

	panel = await _open_happenings_from_menu(menu_panel)
	if panel == null:
		return
	opt_a = panel.find_child("OptionA", true, false) as Button
	opt_b = panel.find_child("OptionB", true, false) as Button
	confirm = panel.find_child("Confirm", true, false) as Button
	cancel = panel.find_child("Cancel", true, false) as Button
	back = panel.find_child("BackButton", true, false) as Button
	summary = panel.find_child("SummaryLabel", true, false) as Label
	status_lbl = panel.find_child("StatusLabel", true, false) as Label
	story_lbl = panel.find_child("StoryLabel", true, false) as Label
	meta_lbl = panel.find_child("EventMetaLabel", true, false) as Label
	stage = panel.find_child("HappeningsStage", true, false) as Control
	outcome_banner = panel.find_child("OutcomeBanner", true, false) as Control

	_check(outcome_banner != null and outcome_banner.visible, "Reopened panel shows today's outcome banner")
	_check(opt_a.disabled and "已选" in opt_a.text and opt_b.disabled and confirm.disabled, "Reopened panel disables options and Confirm")
	var fish_revisit := InventoryManager.get_count("fish_common")
	var coins_revisit := EconomyManager.coins
	opt_a.pressed.emit()
	opt_b.pressed.emit()
	confirm.pressed.emit()
	await _frames(2)
	_check(InventoryManager.get_count("fish_common") == fish_revisit and EconomyManager.coins == coins_revisit, "Reopening and forcing clicks never double-grants")

	# 4. 跨日至 D2 居民生日（真实居民昵称/头像/性格 + 缺鱼 + 后台暂停旧松手 + 1h 离线鱼入库免重开解锁）
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	var snap_d2: Dictionary = core.snapshot()
	var bday_inst := ResidentManager.get_instance_by_uid(str(snap_d2.uid))
	_check(snap_d2.day == 2 and snap_d2.kind == "birthday" and bday_inst != null, "Day 2 rolls cleanly into birthday event for a real resident")
	if bday_inst != null:
		_check(bday_inst.nickname in meta_lbl.text and bday_inst.nickname in story_lbl.text, "Birthday displays real resident nickname")
		var bday_pose: Dictionary = stage.call("get_visual_pose")
		_check(bool(bday_pose.portrait_visible), "Birthday stage renders real resident portrait")
		var trait_name := ResidentManager.get_trait_name(bday_inst.trait_id)
		_check(trait_name in meta_lbl.text, "Birthday meta displays resident personality trait")

	# 鲜鱼清零 -> OptionA 禁用；选 B 按住 Confirm -> 进后台 -> 1h 离线鱼入库 -> 恢复解锁 -> 旧松手不误触
	_set_item_count("fish_common", 0)
	await _frames(2)
	_check(opt_a.disabled and "不足" in opt_a.text, "Birthday OptionA disables when fish_common is 0")
	_check(not opt_b.disabled, "Birthday free blessing OptionB remains available with 0 fish")
	await _click(opt_b)
	_check(not confirm.disabled, "Selecting birthday OptionB enables Confirm")
	var fame_before_pause := EconomyManager.fame
	await _press_hold(confirm)
	_notify_root([OUT, PAUSE])
	await _frames(2)
	_check(confirm.disabled and "回到游戏" in confirm.text, "Confirm locks with pause prompt while suspended")
	var susp_t: int = town._suspended_at
	_notify_root([IN_FOCUS])
	await _frames(2)
	_check(confirm.disabled and get_tree().paused, "Panel stays locked after IN_FOCUS before RESUME")
	# 离线 1 小时鱼入库在 tree.paused==true 期间发出 inventory_changed，随后 RESUME 解除暂停
	town._handle_lifecycle(RESUME, susp_t + 3600)
	_notify_root([RESUME])
	await _frames(3)
	_check(InventoryManager.get_count("fish_common") >= 1, "1h offline resume restocked fish_common >= 1")
	_check(not get_tree().paused and not opt_a.disabled and "回到游戏" not in opt_a.text and "回到游戏" not in confirm.text, "Offline fish arrival unlocks Birthday OptionA without reopening and clears pause text")
	await _release_at(confirm)
	_check(EconomyManager.fame == fame_before_pause and not core.snapshot().done, "Stale release on Confirm after background resume does NOT settle")

	# 改选 A（送鲜鱼换 4 繁荣度）并确认
	await _click(cancel)
	var fish_d2 := InventoryManager.get_count("fish_common")
	var fame_d2 := EconomyManager.fame
	await _click(opt_a)
	_check("-1" in summary.text and "+4" in summary.text, "Birthday OptionA previews -1 fish and +4 fame")
	await _click(confirm)
	_check(InventoryManager.get_count("fish_common") == fish_d2 - 1 and EconomyManager.fame == fame_d2 + 4, "Birthday OptionA consumes 1 fish and awards 4 fame")
	_check(core.snapshot().done and core.snapshot().choice == "A", "Birthday OptionA persisted")
	panel._process(1.1)

	# 5. 跨日至 D3 远方来信（具体寄件人 + 叠层遮盖 + 热读档 + 换槽 + 写保护失败重试 + 确认 B）
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	var snap_d3: Dictionary = core.snapshot()
	_check(snap_d3.day == 3 and snap_d3.kind == "letter" and not snap_d3.done, "Day 3 rolls cleanly into letter event")
	_check("寄件人：" in meta_lbl.text, "Letter displays specific coastal sender")

	# 5a. 叠层遮盖：选 A 后压入上层弹窗，旧回调绝不成交且清选择
	var layer: CanvasLayer = town._overlay_layer
	var coins_occ := EconomyManager.coins
	await _click(opt_a)
	_check(not confirm.disabled and "+15" in summary.text, "Letter OptionA previews +15 coins")
	var cover := ColorRect.new()
	cover.name = "TestCoverOverlay"
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cover)
	await _frames(2)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.coins == coins_occ and not core.snapshot().done, "Covered panel ignores stale confirm.pressed.emit()")
	cover.queue_free()
	await _frames(3)
	_check(panel.visible and panel._selected_option == "" and confirm.disabled, "Uncovering panel leaves old selection cleared")

	# 5b. 热读档：选 A 后同槽同日热读档，旧选择清除且绝不成交
	var saved_d3 := SaveManager._snapshot()
	await _click(opt_a)
	_check(panel._selected_option == "A", "Selected A before hot-load test")
	SaveManager.apply_loaded_data(saved_d3)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.coins == coins_occ and not core.snapshot().done and panel._selected_option == "", "Hot save load clears stale selection and blocks stale confirm")

	# 5c. 换槽：选 A 后切换 slot，旧选择清除且绝不成交
	await _click(opt_a)
	var orig_slot := SaveManager.slot
	SaveManager.slot = 2
	await _frames(2)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.coins == coins_occ and panel._selected_option == "" and confirm.disabled, "Slot switch clears stale selection and blocks stale confirm")
	SaveManager.slot = orig_slot
	await _frames(3)

	# 5d. 写保护失败 -> 解除后重试确认 B（挂祝福 +2 繁荣度）
	var fame_d3 := EconomyManager.fame
	await _click(opt_b)
	_check("+2" in summary.text, "Letter OptionB previews +2 fame")
	SaveManager.write_blocked = true
	await _frames(2)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.fame == fame_d3 and not core.snapshot().done, "Write-blocked confirm causes zero mutation")
	_check("存档受保护" in status_lbl.text, "Write-blocked status shows core reason")
	SaveManager.write_blocked = false
	await _frames(2)
	_check(not confirm.disabled, "Confirm re-enables after write_blocked clears")
	await _click(confirm)
	_check(EconomyManager.fame == fame_d3 + 2 and core.snapshot().done and core.snapshot().choice == "B", "Letter OptionB retry succeeds and awards +2 fame")
	panel._process(1.1)

	# 6. D4 跨日清旧选择 + D5 同实例移出重挂、request_ready 与等待释放旧回调
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	var snap_d4: Dictionary = core.snapshot()
	_check(snap_d4.day == 4 and not snap_d4.done, "Day 4 opens fresh event")
	_set_item_count("fish_common", 10)
	_set_item_count("pumpkin", 10)
	await _frames(2)
	await _click(opt_b)
	_check(panel._selected_option == "B", "Selected B on Day 4 before rollover test")
	var coins_d4 := EconomyManager.coins
	var fame_d4 := EconomyManager.fame
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_check(TimeWeatherManager.day_number == 5 and panel._selected_option == "" and confirm.disabled, "Mid-selection day rollover clears stale selection")
	_check(EconomyManager.coins == coins_d4 and EconomyManager.fame == fame_d4, "Mid-selection day rollover causes zero change")

	# 6a. 同实例移出重挂（含按住旧松手、离树旧信号、request_ready 零重复节点）
	var base_nodes_d5 := _count_descendants(panel)
	var base_btns_d5 := panel.find_children("*", "BaseButton", true, false).size()
	var ext_ready_calls := [0]
	var ext_ready_cb := func() -> void: ext_ready_calls[0] += 1
	panel.ready.connect(ext_ready_cb)

	await _click(opt_b)
	await _press_hold(confirm)
	var coins_ra := EconomyManager.coins
	var fame_ra := EconomyManager.fame
	layer.remove_child(panel)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.coins == coins_ra and EconomyManager.fame == fame_ra and not core.snapshot().done, "Detached panel ignores stale confirm.pressed.emit() without error")
	_check(panel.ready.is_connected(ext_ready_cb), "External ready listener preserved across detach")

	panel.request_ready()
	layer.add_child(panel)
	await _frames(3)
	_check(ext_ready_calls[0] == 1, "Explicit request_ready fires external ready listener once")
	_check(_count_descendants(panel) == base_nodes_d5 and panel.find_children("*", "BaseButton", true, false).size() == base_btns_d5, "Reattaching with request_ready creates zero duplicate nodes or buttons")
	await _release_at(confirm)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.coins == coins_ra and EconomyManager.fame == fame_ra and panel._selected_option == "", "Stale release and delayed confirm after reattach do not settle")
	panel.ready.disconnect(ext_ready_cb)

	# 验证重挂后信号仍连通且可单次正常结算（选 B）
	await _click(opt_b)
	await _click(confirm)
	_check(core.snapshot().done and core.snapshot().choice == "B", "Fresh pick & confirm succeeds cleanly after reattach")
	panel._process(1.1)

	# 6b. 跨日 D6 生日，测试同帧 request_back + confirm.pressed.emit 零变动并清理节点
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	await _click(opt_b)
	var fame_closing := EconomyManager.fame
	panel.request_back()
	confirm.pressed.emit()
	await _frames(3)
	_check(EconomyManager.fame == fame_closing and not core.snapshot().done, "Closing panel ignores same-frame confirm.pressed.emit()")
	_check(not is_instance_valid(panel), "TownHappeningsPanel freed cleanly on request_back")
	_check(layer.get_child_count() == 1 and menu_panel.visible, "Menu restored cleanly after closing TownHappeningsPanel")

	# 退回主城并清理可能排队的日报/离线弹窗
	town.request_back()
	await _frames(3)
	for _k in range(8):
		if layer.get_child_count() > 0:
			town.request_back()
			await _frames(3)
	_check(town.is_town_idle(), "Town returns to idle cleanly after closing overlays")

	# 7. 1080x1920 高清竖屏完整复测 + 2 号存档栏验证其余 3 个分支（木箱 B / 生日 B / 来信 A）与 5 秒后台返回
	await _set_viewport_size(Vector2i(1080, 1920))
	SaveManager.select_slot(2)
	SaveManager.reset_all_state()
	await _frames(3)
	var menu_hd := await _open_menu()
	if menu_hd == null:
		return
	var panel_hd := await _open_happenings_from_menu(menu_hd)
	if panel_hd == null:
		return
	_check_panel_geometry(panel_hd, "1080x1920")
	var opt_a_hd := panel_hd.find_child("OptionA", true, false) as Button
	var opt_b_hd := panel_hd.find_child("OptionB", true, false) as Button
	var cancel_hd := panel_hd.find_child("Cancel", true, false) as Button
	var confirm_hd := panel_hd.find_child("Confirm", true, false) as Button
	var back_hd := panel_hd.find_child("BackButton", true, false) as Button

	# 7a. 2 号档 D1 木箱分支 B（+18 小鱼干）+ 取消测试
	var coins_s2_d1 := EconomyManager.coins
	await _click(opt_b_hd)
	_check(not confirm_hd.disabled and not cancel_hd.disabled, "1080x1920 Slot2 D1 OptionB enables Confirm and Cancel")
	await _click(cancel_hd)
	_check(confirm_hd.disabled and cancel_hd.disabled and EconomyManager.coins == coins_s2_d1, "1080x1920 Cancel clears selection with zero change")
	await _click(opt_b_hd)
	await _click(confirm_hd)
	_check(EconomyManager.coins == coins_s2_d1 + 18 and core.snapshot().done and core.snapshot().choice == "B", "Slot2 D1 Crate OptionB awards +18 coins")
	panel_hd._process(1.1)

	# 7b. 2 号档 D2 生日分支 B（免费祝福 +1 繁荣度，零鲜鱼消耗）+ 5 秒后台返回
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_notify_root([OUT, PAUSE])
	await _frames(2)
	var susp_5s: int = town._suspended_at
	_notify_root([IN_FOCUS])
	town._handle_lifecycle(RESUME, susp_5s + 5)
	_notify_root([RESUME])
	await _frames(3)
	_check(not opt_b_hd.disabled and "回到游戏" not in opt_b_hd.text, "5s background resume unlocks Slot2 D2 Birthday cleanly")
	var fish_s2_d2 := InventoryManager.get_count("fish_common")
	var fame_s2_d2 := EconomyManager.fame
	await _click(opt_b_hd)
	await _click(confirm_hd)
	_check(EconomyManager.fame == fame_s2_d2 + 1 and InventoryManager.get_count("fish_common") == fish_s2_d2, "Slot2 D2 Birthday OptionB awards +1 fame with zero fish cost")
	panel_hd._process(1.1)

	# 7c. 2 号档 D3 来信分支 A（回明信片 +15 小鱼干）
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	var coins_s2_d3 := EconomyManager.coins
	await _click(opt_a_hd)
	await _click(confirm_hd)
	_check(EconomyManager.coins == coins_s2_d3 + 15 and core.snapshot().done and core.snapshot().choice == "A", "Slot2 D3 Letter OptionA awards +15 coins")
	panel_hd._process(1.1)

	await _click(back_hd)
	await _frames(3)
	_check(not is_instance_valid(panel_hd) and layer.get_child_count() == 1, "1080x1920 BackButton returns to menu")
	town.request_back()
	await _frames(3)
	for _m in range(6):
		if layer.get_child_count() > 0:
			town.request_back()
			await _frames(3)
	_check(layer.get_child_count() == 0 and town.is_town_idle(), "1080x1920 Menu closes cleanly back to idle town")
	SaveManager.select_slot(1)
