extends Node

## 港湾餐车真实主城界面回归（仅在 CatLifeSaveTest_ 隔离副本运行）
## 使用真实主城 TownWorld、真实 Viewport.push_input 与根节点通知，覆盖：
## 1. 双竖屏分辨率（720x1600、1080x1920）布局、可视区域、滚动与无节点堆积
## 2. 主城右上菜单入口 HarborCartEntry、叠层与返回、不修改 HUD
## 3. 选单合计预览、取消不扣料、确认交付、1 秒反馈与满 6 章大礼归零
## 4. 缺料禁用与补料自动刷新、跨日刷新、中途改日/切档清除旧选择、失败后重试
## 5. 失焦/暂停旧松手忽略；5 秒、满仓 1 小时、未满仓 1 小时有鱼入库三种后台返回均可新选单交付
## 6. 面板离树/等待释放忽略过期回调且零引擎报错；同节点重挂不重复构建、重连信号并清旧选择

const HarborCart := preload("res://core/harbor_cart.gd")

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
		print("HARBOR_CART_UI_REGRESSION_OK %d checks" % checks)
		get_tree().quit(0)
	else:
		push_error("HARBOR_CART_UI_REGRESSION_FAILED passed=%d failed=%d" % [checks - failures, failures])
		get_tree().quit(1)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("HARBOR_CART_UI_CHECK_FAILED: " + label)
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


func _open_cart_from_menu() -> Control:
	var menu_btn: Button = town._system_btn
	await _click(menu_btn)
	var layer: CanvasLayer = town._overlay_layer
	if not _check(layer.get_child_count() == 1, "Menu button opens town menu panel"):
		return null
	var menu_panel: Control = layer.get_child(0)
	var entry := menu_panel.find_child("HarborCartEntry", true, false) as Button
	if not _check(entry != null and entry.is_visible_in_tree() and not entry.disabled, "Menu exposes enabled HarborCartEntry"):
		return null
	await _click(entry)
	var panel := layer.find_child("HarborCartPanel", false, false) as Control
	_check(panel != null and panel.is_visible_in_tree(), "HarborCartEntry opens HarborCartPanel")
	_check(layer.get_child_count() == 2 and not menu_panel.visible, "HarborCartPanel stacks over hidden menu")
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
	var pick_a := panel.find_child("PickA", true, false) as Button
	var pick_b := panel.find_child("PickB", true, false) as Button
	var pick_c := panel.find_child("PickC", true, false) as Button
	var confirm := panel.find_child("Confirm", true, false) as Button
	var cancel := panel.find_child("Cancel", true, false) as Button
	var back := panel.find_child("BackButton", true, false) as Button
	_check(pick_a != null and pick_b != null and pick_c != null, tag + ": PickA/PickB/PickC exist")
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

	# 验证未修改主城 HUD
	_check(town._hud.find_child("HarborCart*", true, false) == null, "HUD stays clean without HarborCart controls")

	# === 1. 720x1600 菜单入口、动效、取消、确认、缺料补料、跨日 ===
	var panel := await _open_cart_from_menu()
	if panel == null:
		return
	_check_panel_geometry(panel, "720x1600")

	var pick_a := panel.find_child("PickA", true, false) as Button
	var pick_b := panel.find_child("PickB", true, false) as Button
	var pick_c := panel.find_child("PickC", true, false) as Button
	var confirm := panel.find_child("Confirm", true, false) as Button
	var cancel := panel.find_child("Cancel", true, false) as Button
	var summary := panel.find_child("SummaryLabel", true, false) as Label
	var status_lbl := panel.find_child("StatusLabel", true, false) as Label

	# 检验三位顾客动效独立运行且不堆积节点
	var base_nodes := _count_descendants(panel)
	var av_a := panel.find_child("Avatar_A", true, false) as Control
	var av_b := panel.find_child("Avatar_B", true, false) as Control
	var av_c := panel.find_child("Avatar_C", true, false) as Control
	_check(av_a != null and av_b != null and av_c != null, "Three distinct guest avatars rendered")
	panel._process(0.18)
	panel._process(0.22)
	if av_a != null and av_b != null and av_c != null:
		_check(not is_equal_approx(av_a.position.y, av_b.position.y) or not is_equal_approx(av_a.rotation, av_c.rotation), "Three guests play distinct character motions")
	_check(_count_descendants(panel) == base_nodes, "Animation frames create zero extra nodes")

	# 1a. 选单预览 + 取消（绝不扣料）
	var coins0 := EconomyManager.coins
	var fame0 := EconomyManager.fame
	var fish0 := InventoryManager.get_count("fish_common")
	_check(confirm.disabled and cancel.disabled, "Confirm and Cancel disabled before pick")
	await _click(pick_a)
	_check(not confirm.disabled and not cancel.disabled, "Confirm and Cancel enabled after PickA")
	_check("烤鱼" in summary.text and "38" in summary.text, "Summary shows selected order and quote total")
	_check(EconomyManager.coins == coins0 and InventoryManager.get_count("fish_common") == fish0, "Picking does not deduct materials or award coins")
	await _click(cancel)
	_check(confirm.disabled and cancel.disabled, "Cancel clears selection and disables action buttons")
	_check(EconomyManager.coins == coins0 and InventoryManager.get_count("fish_common") == fish0, "Cancel keeps stock and coins untouched")

	# 1b. 确认交付 A + ~1 秒反馈
	await _click(pick_a)
	await _click(confirm)
	var cart := HarborCart.new()
	var snap := cart.snapshot()
	_check(EconomyManager.coins == coins0 + 38 and EconomyManager.fame == fame0 + 1, "Deliver A awards 38 coins and 1 fame")
	_check(InventoryManager.get_count("fish_common") == fish0 - 2, "Deliver A consumes 2 fish_common")
	_check(snap.stamps == 1 and snap.served == ["A"], "Deliver A records stamp 1 and served A")
	_check(pick_a.disabled and "已交" in pick_a.text, "PickA disabled as served after delivery")
	_check(panel._feedback_timer > 0.5 and "交付成功" in summary.text, "Success feedback active (~1s)")
	panel._process(1.1)
	_check(is_equal_approx(panel._feedback_timer, 0.0), "Feedback settles cleanly after ~1s")
	_check(_count_descendants(panel) == base_nodes, "No node accumulation after delivery and feedback")

	# 1c. 缺料状态 -> 补料后自动可用 -> 交付 B（达今日 2 单上限）
	_set_item_count("pumpkin", 1)
	await _frames(2)
	_check(pick_b.disabled and "不足" in pick_b.text, "PickB disabled when pumpkin is short")
	var coins_before_short := EconomyManager.coins
	await _click(pick_b)
	_check(confirm.disabled and EconomyManager.coins == coins_before_short, "Clicking disabled PickB does not select or deduct")
	InventoryManager.add_item("pumpkin", 3)
	await _frames(2)
	_check(not pick_b.disabled, "PickB automatically re-enabled after pumpkin restocked")
	var pump_before_b := InventoryManager.get_count("pumpkin")
	var fish_before_b := InventoryManager.get_count("fish_common")
	await _click(pick_b)
	await _click(confirm)
	snap = cart.snapshot()
	_check(EconomyManager.coins == coins_before_short + 54 and EconomyManager.fame == fame0 + 4, "Deliver B awards 54 coins and 3 fame")
	_check(InventoryManager.get_count("fish_common") == fish_before_b - 1 and InventoryManager.get_count("pumpkin") == pump_before_b - 2, "Deliver B consumes 1 fish and 2 pumpkin")
	_check(snap.stamps == 2 and snap.served.size() == 2, "Deliver B reaches daily 2-order cap with 2 stamps")
	_check(pick_c.disabled and "已满" in pick_c.text, "PickC disabled when daily limit reached")

	# 1d. 跨日刷新 + 中途改日清除旧选择 + 中途切档清除旧选择
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_check(TimeWeatherManager.day_number == 2 and not pick_a.disabled and not pick_c.disabled, "Day rollover refreshes orders and keeps panel open")
	_check(cart.snapshot().stamps == 2, "Stamps preserved across day rollover")

	await _click(pick_c)
	_check(not confirm.disabled and panel._selected_order_id == "C", "Selected C on day 2")
	var coins_day2 := EconomyManager.coins
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_check(TimeWeatherManager.day_number == 3 and panel._selected_order_id == "" and confirm.disabled, "Mid-selection day change clears stale selection")
	_check(EconomyManager.coins == coins_day2, "Mid-selection day change causes no deduction")

	await _click(pick_c)
	_check(panel._selected_order_id == "C", "Selected C before slot switch check")
	var orig_slot := SaveManager.slot
	SaveManager.slot = 2
	await _frames(3)
	_check(panel._selected_order_id == "" and confirm.disabled, "Mid-selection slot change clears stale selection")
	SaveManager.slot = orig_slot
	await _frames(3)

	# === 2. 失焦/暂停取消旧按下，旧松手不误触 ===
	await _click(pick_c)
	var coins_before_stale := EconomyManager.coins
	var fish_before_stale := InventoryManager.get_count("fish_common")
	await _press_hold(confirm)
	_notify_root([OUT, PAUSE])
	await _frames(2)
	_check(confirm.disabled and "回到游戏" in confirm.text, "Confirm locks while suspended")
	# 交错恢复：先 IN_FOCUS 仍暂停，再 RESUME 解除
	_notify_root([IN_FOCUS])
	await _frames(2)
	_check(confirm.disabled and get_tree().paused, "Still paused after IN_FOCUS before RESUME")
	_notify_root([RESUME])
	await _frames(3)
	_check(not get_tree().paused and not confirm.disabled and "回到游戏" not in confirm.text, "Confirm restored after all suspend reasons clear")
	await _release_at(confirm)
	_check(EconomyManager.coins == coins_before_stale and InventoryManager.get_count("fish_common") == fish_before_stale, "Stale release on Confirm after resume does NOT deliver")
	await _click(cancel)

	# === 3. 三种模拟后台返回（5秒、满仓1小时、未满仓1小时有鱼入库）均能新选单交付 ===
	# 3a. 5秒后台返回 -> 新选单交付 A（章 2 -> 3）
	_set_item_count("fish_common", 10)
	_set_item_count("pumpkin", 10)
	_set_item_count("egg_yolk", 10)
	await _frames(2)
	_notify_root([OUT, PAUSE])
	await _frames(2)
	var susp_t: int = town._suspended_at
	_notify_root([IN_FOCUS])
	town._handle_lifecycle(RESUME, susp_t + 5)
	_notify_root([RESUME])
	await _frames(3)
	_check(not get_tree().paused and not pick_a.disabled and "回到游戏" not in pick_a.text, "5s background resume unlocks PickA without stale pause text")
	var coins_5s := EconomyManager.coins
	await _click(pick_a)
	await _click(confirm)
	_check(EconomyManager.coins == coins_5s + 38 and cart.snapshot().stamps == 3, "5s background resume allows fresh pick & deliver A (stamp 3)")

	# 3b. 满仓 1 小时后台返回 -> 新选单交付 B（章 3 -> 4）
	_set_item_count("fish_common", InventoryManager.capacity)
	await _frames(2)
	_notify_root([OUT, PAUSE])
	await _frames(2)
	susp_t = town._suspended_at
	_notify_root([IN_FOCUS])
	town._handle_lifecycle(RESUME, susp_t + 3600)
	_notify_root([RESUME])
	await _frames(3)
	_check(not get_tree().paused and not pick_b.disabled and "回到游戏" not in pick_b.text, "Full-stock 1h resume unlocks PickB without sticking on pause text")
	var coins_full := EconomyManager.coins
	await _click(pick_b)
	await _click(confirm)
	_check(EconomyManager.coins == coins_full + 54 and cart.snapshot().stamps == 4, "Full-stock 1h resume allows fresh pick & deliver B (stamp 4)")

	# 3c. 未满仓 1 小时有鱼入库返回（主城仍处于暂停期间先触发离线鱼入库信号！）-> 新选单交付 A（章 4 -> 5）
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_set_item_count("fish_common", 0)
	await _frames(2)
	_check(pick_a.disabled, "PickA starts disabled with 0 fish before 1h offline resume")
	_notify_root([OUT, PAUSE])
	await _frames(2)
	susp_t = town._suspended_at
	_notify_root([IN_FOCUS])
	# 关键顺序：town._handle_lifecycle 先在 tree.paused==true 期间执行 _collect_offline(3600) 发出 inventory_changed，
	# 随后才解除 tree.paused 并广播 RESUME。面板恢复后绝不能卡在“请回到游戏”。
	town._handle_lifecycle(RESUME, susp_t + 3600)
	_notify_root([RESUME])
	await _frames(3)
	_check(InventoryManager.get_count("fish_common") >= 2, "Non-full 1h offline resume stocked fish_common >= 2")
	_check(not get_tree().paused and not pick_a.disabled and "回到游戏" not in pick_a.text and "回到游戏" not in confirm.text, "Non-full 1h resume with offline fish signal unlocks PickA cleanly")
	var coins_restock := EconomyManager.coins
	await _click(pick_a)
	await _click(confirm)
	_check(EconomyManager.coins == coins_restock + 38 and cart.snapshot().stamps == 5, "Non-full 1h resume allows fresh pick & deliver A (stamp 5)")

	# === 4. 第 6 枚章满章大礼庆祝与自动归零 ===
	_set_item_count("fish_common", 10)
	_set_item_count("egg_yolk", 6)
	await _frames(2)
	await _click(pick_c)
	_check("145" in summary.text and "8" in summary.text, "6th stamp quote displays bonus total (+145 coins, +8 fame)")
	var coins_before_bonus := EconomyManager.coins
	var fame_before_bonus := EconomyManager.fame
	await _click(confirm)
	snap = cart.snapshot()
	_check(EconomyManager.coins == coins_before_bonus + 145 and EconomyManager.fame == fame_before_bonus + 8, "6th stamp delivery awards +100 coins and +6 fame bonus")
	_check(snap.stamps == 0, "Stamps automatically reset to 0 after 6th stamp")
	_check(panel._feedback_is_bonus and panel._feedback_timer > 0.8 and "大礼" in summary.text, "Bonus celebration banner active")
	panel._process(1.3)
	_check(is_equal_approx(panel._feedback_timer, 0.0) and not panel._feedback_is_bonus, "Bonus celebration finishes cleanly")

	# === 5. 失败后重试（写保护触发失败 -> 解除后重试成功）===
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_set_item_count("fish_common", 10)
	await _frames(2)
	await _click(pick_a)
	SaveManager.write_blocked = true
	var coins_retry := EconomyManager.coins
	var fish_retry := InventoryManager.get_count("fish_common")
	await _click(confirm)
	_check(EconomyManager.coins == coins_retry and InventoryManager.get_count("fish_common") == fish_retry, "Blocked delivery does not deduct or award")
	_check("存档受保护" in status_lbl.text, "Failure shows core error reason")
	SaveManager.write_blocked = false
	await _frames(2)
	_check(not confirm.disabled, "Confirm becomes retryable once failure condition clears")
	await _click(confirm)
	_check(EconomyManager.coins == coins_retry + 38 and InventoryManager.get_count("fish_common") == fish_retry - 2, "Retry after failure succeeds cleanly")

	# === 6. 面板离树、等待释放旧回调与同节点重挂回归 ===
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_set_item_count("fish_common", 10)
	await _frames(2)
	var layer: CanvasLayer = town._overlay_layer

	# 6a. 选 A -> 按住 Confirm -> remove_child -> add_child 同一面板：不重复构建、旧松手不扣料、随后消耗全部鲜鱼 PickA 禁用
	var nodes_before_reattach := _count_descendants(panel)
	await _click(pick_a)
	await _press_hold(confirm)
	var coins_ra := EconomyManager.coins
	var fish_ra := InventoryManager.get_count("fish_common")
	layer.remove_child(panel)
	await _frames(2)
	layer.add_child(panel)
	await _frames(3)
	_check(_count_descendants(panel) == nodes_before_reattach, "Reattaching same panel does not rebuild/duplicate nodes")
	await _release_at(confirm)
	_check(EconomyManager.coins == coins_ra and InventoryManager.get_count("fish_common") == fish_ra, "Stale release after reattach does not deliver")
	_check(panel._selected_order_id == "" and confirm.disabled, "Reattach clears previous selection")
	_set_item_count("fish_common", 0)
	await _frames(2)
	_check(pick_a.disabled, "Reattached panel reconnects inventory_changed and disables PickA when fish is 0")

	# 6b. 补料重选 A -> remove_child 离树期间发旧 confirm.pressed.emit()：不扣料且无 data.tree is null 报错
	_set_item_count("fish_common", 10)
	await _frames(2)
	_check(not pick_a.disabled, "Reattached panel re-enables PickA after restocking")
	await _click(pick_a)
	var coins_det := EconomyManager.coins
	var fish_det := InventoryManager.get_count("fish_common")
	layer.remove_child(panel)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.coins == coins_det and InventoryManager.get_count("fish_common") == fish_det, "Detached panel ignores stale confirm.pressed.emit() without error")

	# 6c. 挂回同一节点后延迟发 confirm.pressed.emit()：仍忽略不误成交；随后重新选 A 正常交付
	layer.add_child(panel)
	await _frames(2)
	confirm.pressed.emit()
	await _frames(2)
	_check(EconomyManager.coins == coins_det and InventoryManager.get_count("fish_common") == fish_det, "Delayed confirm.pressed.emit() after reattach does not deliver")
	await _click(pick_a)
	await _click(confirm)
	_check(EconomyManager.coins == coins_det + 38 and InventoryManager.get_count("fish_common") == fish_det - 2, "Fresh pick & deliver succeeds after reattach")

	# 6d. 外部 ready 监听连续移出/重挂 3 次保持存活且不重复触发；随后 request_ready() 仅触发一次且不重复构建按钮
	TimeWeatherManager.advance_time(TimeWeatherManager.DAY_DURATION_SEC)
	await _frames(3)
	_set_item_count("fish_common", 10)
	_set_item_count("pumpkin", 10)
	await _frames(2)
	var base_btn_count: int = panel.find_children("*", "BaseButton", true, false).size()
	var base_node_count: int = _count_descendants(panel)
	var ext_ready_calls := [0]
	var ext_ready_cb := func() -> void: ext_ready_calls[0] += 1
	panel.ready.connect(ext_ready_cb)
	for i in range(3):
		layer.remove_child(panel)
		await _frames(1)
		_check(panel.ready.is_connected(ext_ready_cb), "External ready listener preserved on detach #%d" % (i + 1))
		layer.add_child(panel)
		await _frames(2)
		_check(panel.ready.is_connected(ext_ready_cb), "External ready listener preserved on reattach #%d" % (i + 1))
		_check(panel.find_children("*", "BaseButton", true, false).size() == base_btn_count, "Button count stays %d after reattach #%d" % [base_btn_count, i + 1])
	_check(ext_ready_calls[0] == 0, "External ready listener does not fire without request_ready()")

	# 第 2 次重挂前显式调用 request_ready()：外部 ready 仅触发一次，按钮与节点数绝不翻倍，且仍可正常单次扣费交付
	for i in range(3):
		layer.remove_child(panel)
		await _frames(1)
		if i == 1:
			panel.request_ready()
		layer.add_child(panel)
		await _frames(2)
		_check(panel.ready.is_connected(ext_ready_cb), "External ready listener survives request_ready cycle #%d" % (i + 1))
		_check(panel.find_children("*", "BaseButton", true, false).size() == base_btn_count, "No duplicate buttons after request_ready cycle #%d" % (i + 1))
		_check(_count_descendants(panel) == base_node_count, "No duplicate descendant nodes after request_ready cycle #%d" % (i + 1))
	_check(ext_ready_calls[0] == 1, "Explicit request_ready() fires external ready listener exactly once")
	panel.ready.disconnect(ext_ready_cb)

	# 验证连续重挂 + request_ready 后信号仍连通（无重复扣费/无断连）
	_set_item_count("fish_common", 0)
	await _frames(2)
	_check(pick_a.disabled, "Inventory signal stays connected after request_ready reattach")
	_set_item_count("fish_common", 10)
	await _frames(2)
	_check(not pick_a.disabled, "PickA re-enables cleanly after restock post request_ready")
	var coins_req := EconomyManager.coins
	var fish_req := InventoryManager.get_count("fish_common")
	var receipts_req := [0]
	var on_req_coin := func(_amt: int, src: String) -> void:
		if src == "harbor_cart":
			receipts_req[0] += 1
	EconomyManager.coins_received.connect(on_req_coin)
	await _click(pick_a)
	await _click(confirm)
	EconomyManager.coins_received.disconnect(on_req_coin)
	_check(receipts_req[0] == 1 and EconomyManager.coins == coins_req + 38 and InventoryManager.get_count("fish_common") == fish_req - 2, "Single delivery & single charge after request_ready reattach")

	# 6e. 等待释放（request_back 同帧）发 confirm.pressed.emit()：不扣料且返回菜单
	await _click(pick_b)
	var coins_closing := EconomyManager.coins
	var fish_closing := InventoryManager.get_count("fish_common")
	panel.request_back()
	confirm.pressed.emit()
	await _frames(3)
	_check(EconomyManager.coins == coins_closing and InventoryManager.get_count("fish_common") == fish_closing, "Closing panel ignores same-frame confirm.pressed.emit()")
	_check(not is_instance_valid(panel), "HarborCartPanel freed on request_back")
	_check(layer.get_child_count() == 1 and (layer.get_child(0) as Control).visible, "Town menu restored cleanly after closing HarborCartPanel")

	# 关闭菜单并清理排队的离线/日报弹窗，回到空闲主城
	town.request_back()
	await _frames(3)
	for _k in range(6):
		if layer.get_child_count() > 0:
			town.request_back()
			await _frames(3)
	_check(town.is_town_idle(), "Town returns to idle state after closing overlays")

	# === 7. 1080x1920 竖屏分辨率完整复测 ===
	await _set_viewport_size(Vector2i(1080, 1920))
	var panel_hd := await _open_cart_from_menu()
	if panel_hd == null:
		return
	_check_panel_geometry(panel_hd, "1080x1920")
	var pick_b_hd := panel_hd.find_child("PickB", true, false) as Button
	var cancel_hd := panel_hd.find_child("Cancel", true, false) as Button
	var confirm_hd := panel_hd.find_child("Confirm", true, false) as Button
	var back_hd := panel_hd.find_child("BackButton", true, false) as Button
	await _click(pick_b_hd)
	_check(not confirm_hd.disabled and not cancel_hd.disabled, "1080x1920 PickB enables Confirm/Cancel")
	await _click(cancel_hd)
	_check(confirm_hd.disabled, "1080x1920 Cancel clears selection")
	await _click(back_hd)
	await _frames(3)
	_check(not is_instance_valid(panel_hd) and layer.get_child_count() == 1, "1080x1920 BackButton returns to menu")
	town.request_back()
	await _frames(3)
	_check(layer.get_child_count() == 0, "1080x1920 Menu closes cleanly")
