extends Node

## 后台恢复、焦点切换与残留输入隔离回归（仅在 CatLifeSaveTest_ 隔离副本运行）
## 覆盖：
## 1. AudioManager：PAUSED/RESUMED 与 FOCUS_OUT/IN 重复及交错、标题页暂停树、静音偏好保持、不叠播、不重放短音效、后台不振动、退出清理
## 2. TownCamera：拖拽、双指捏合缩放、失焦清态、恢复后旧松手不误触、后续新手势正常
## 3. 六大店铺小游戏：真实 Viewport.push_input + 生命周期通知 + 模拟暂停树，验证冻结、清残留、防旧松手误触、保留局内进度及后续新操作
## 注：--headless 环境下音频后端为 Dummy 且 _crossfade 跳过 Ogg 解码，本测试使用轻量内存 AudioStreamWAV 验证播放器暂停/恢复状态机；
## 真实设备 Ogg 混音流与原生触摸取消事件仍需真机/桌面渲染环境抽检。

const HARBOR_TITLE_SCENE := preload("res://ui/harbor_title.tscn")
const CAMERA_SCRIPT := preload("res://world/town_camera.gd")
const FISHING_SCENE := preload("res://minigames/fishing_pier/fishing_pier.tscn")
const GROOMING_SCENE := preload("res://minigames/grooming_shop/grooming_shop.tscn")
const CAT_MEAL_SCENE := preload("res://minigames/cat_meal_shop/cat_meal_shop.tscn")
const GRILLED_FISH_SCENE := preload("res://minigames/grilled_fish_stall/grilled_fish_stall.tscn")
const DOG_BBQ_SCENE := preload("res://packs/pack_dogs/minigames/dog_bbq_stall/dog_bbq_stall.tscn")
const CAPYBARA_ONSEN_SCENE := preload("res://packs/pack_capybara/minigames/capybara_onsen/capybara_onsen.tscn")

var passed := 0
var failed := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var app_name := str(ProjectSettings.get_setting("application/config/name", ""))
	if not app_name.begins_with("CatLifeSaveTest_"):
		push_error("Refusing to run outside CatLifeSaveTest_ isolated copy: " + app_name)
		get_tree().quit(2)
		return
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> bool:
	if cond:
		passed += 1
		return true
	failed += 1
	push_error("RESUME_CHECK_FAILED: " + label)
	return false


func _frames(count: int = 3) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _make_dummy_wav() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 8000
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = 4000
	var buf := PackedByteArray()
	buf.resize(4000)
	buf.fill(0)
	wav.data = buf
	return wav


func _notify_tree(what: int) -> void:
	get_tree().root.propagate_notification(what)


func _push_mouse_btn(pos: Vector2, pressed: bool, btn: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = btn
	ev.pressed = pressed
	get_viewport().push_input(ev, true)


func _push_button(button: BaseButton, pressed: bool) -> void:
	_push_mouse_btn(button.get_global_rect().get_center(), pressed)


func _push_touch(idx: int, pos: Vector2, pressed: bool, canceled: bool = false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = pos
	ev.pressed = pressed
	ev.canceled = canceled
	get_viewport().push_input(ev, true)


func _push_drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = pos
	ev.relative = rel
	get_viewport().push_input(ev, true)


func _push_key(keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	get_viewport().push_input(ev, true)


func _make_ctx(building_id: String) -> MiniGameContext:
	var ctx := MiniGameContext.new()
	ctx.building_id = building_id
	ctx.instance_id = building_id
	ctx.building_level = 2
	ctx.available_fish = 20
	return ctx


func _run_all() -> void:
	# 预置基础库存供各店测试
	InventoryManager.add_item("fish_common", 20)
	InventoryManager.add_item("salmon", 10)
	InventoryManager.add_item("chicken", 10)
	InventoryManager.add_item("egg_yolk", 10)
	InventoryManager.add_item("pumpkin", 10)
	InventoryManager.add_item("bone_prime", 10)
	InventoryManager.add_item("catnip", 5)

	await _test_audio_and_title_resume()
	await _test_camera_resume()
	await _test_fishing_pier_resume()
	await _test_grooming_shop_resume()
	await _test_cat_meal_shop_resume()
	await _test_grilled_fish_resume()
	await _test_dog_bbq_resume()
	await _test_capybara_onsen_resume()
	await _test_title_enter_while_backgrounded()

	get_tree().paused = false
	await _frames(2)

	if failed == 0:
		print("RESUME_INTERACTION_REGRESSION_OK %d checks" % passed)
		get_tree().quit(0)
	else:
		push_error("RESUME_INTERACTION_REGRESSION_FAILED passed=%d failed=%d" % [passed, failed])
		get_tree().quit(1)


func _test_audio_and_title_resume() -> void:
	# 1. 挂载真实标题页（标题页会将 get_tree().paused 设为 true）
	var title := HARBOR_TITLE_SCENE.instantiate()
	add_child(title)
	await _frames(4)
	_check(get_tree().paused, "Title screen starts with paused SceneTree")

	# 注入轻量内存 WAV 验证 AudioManager 在无头环境下的播放器暂停/恢复状态机
	var bgm_wav := _make_dummy_wav()
	var amb_wav := _make_dummy_wav()
	var sfx_wav := _make_dummy_wav()
	var bgm_p: AudioStreamPlayer = AudioManager._bgm_player
	var amb_p: AudioStreamPlayer = AudioManager._ambience
	var sfx_p: AudioStreamPlayer = AudioManager._sfx_pool[0]

	# 验证静音偏好保持：先设置 bgm_enabled = false, sfx_enabled = true
	AudioManager.set_bgm_enabled(false)
	AudioManager.set_sfx_enabled(true)
	bgm_p.stream = bgm_wav
	bgm_p.stream_paused = false
	bgm_p.play()
	amb_p.stream = amb_wav
	amb_p.stream_paused = false
	amb_p.play()
	sfx_p.stream = sfx_wav
	sfx_p.play()

	var has_suspend_api: bool = AudioManager.has_method("is_suspended")
	_check(has_suspend_api, "AudioManager exposes is_suspended()")
	if has_suspend_api:
		_check(not AudioManager.call("is_suspended"), "AudioManager starts unsuspended")

	# 标题页按住「存档」按钮时切入后台 + 失焦（用 _choose 避免旧版本误触 change_scene_to_packed 卸载测试节点）
	var choose_btn: Button = title._choose
	_push_button(choose_btn, true)
	await _frames(2)

	# 重复与交错通知序列 1：FOCUS_OUT -> PAUSED -> PAUSED -> FOCUS_OUT
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(2)

	if has_suspend_api:
		_check(AudioManager.call("is_suspended"), "AudioManager suspended after FOCUS_OUT+PAUSED")
	_check(bgm_p.stream_paused, "BGM stream_paused while suspended")
	_check(amb_p.stream_paused, "Ambience stream_paused while suspended")
	_check(not sfx_p.playing, "Active short SFX stopped on suspend so it will not replay")
	if AudioManager.has_method("can_vibrate_now"):
		_check(not AudioManager.call("can_vibrate_now"), "Vibration blocked while suspended")

	# 后台期间尝试播放短音效与刷新音轨，不得打断挂起或叠播
	AudioManager.play_sfx("ui_click")
	for p in AudioManager._sfx_pool:
		_check(not p.playing, "No SFX starts playing while suspended")

	# 交错恢复 1：仅收到 FOCUS_IN 但尚未收到 RESUMED，应继续保持挂起
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(2)
	if has_suspend_api:
		_check(AudioManager.call("is_suspended"), "Still suspended after FOCUS_IN before RESUMED")
	_check(bgm_p.stream_paused and amb_p.stream_paused, "BGM/Ambience remain paused until RESUMED")

	# 收到 RESUMED（及重复 RESUMED）：恢复播放原状态且保留静音偏好，不重放短音效
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	await _frames(2)
	if has_suspend_api:
		_check(not AudioManager.call("is_suspended"), "Resumed after both FOCUS_IN and RESUMED")
	_check(not bgm_p.stream_paused, "BGM stream_paused cleared on resume")
	_check(not amb_p.stream_paused, "Ambience stream_paused cleared on resume")
	_check(not sfx_p.playing, "Stopped short SFX does not replay on resume")
	_check(not AudioManager.bgm_enabled and AudioServer.is_bus_mute(AudioServer.get_bus_index("BGM")), "BGM mute preference preserved across suspend/resume")
	_check(AudioManager.sfx_enabled and not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "SFX unmuted preference preserved across suspend/resume")

	# 标题页恢复后旧松手不得误触打开弹窗；随后新点击应正常打开弹窗
	_push_button(choose_btn, false)
	await _frames(2)
	_check(not is_instance_valid(title._modal), "Title stale button release after resume does not open modal")
	_push_button(choose_btn, true)
	_push_button(choose_btn, false)
	await _frames(2)
	_check(is_instance_valid(title._modal), "Title fresh button tap works after resume")
	if is_instance_valid(title._modal):
		title._modal.queue_free()
		await _frames(2)

	# 反向交错序列 2：PAUSED -> FOCUS_OUT -> RESUMED -> FOCUS_IN
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	if has_suspend_api:
		_check(AudioManager.call("is_suspended"), "Still suspended after RESUMED before FOCUS_IN")
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	if has_suspend_api:
		_check(not AudioManager.call("is_suspended"), "Resumed once FOCUS_IN completes reverse sequence")
	_check(not bgm_p.stream_paused and not amb_p.stream_paused, "BGM/Ambience restored after reverse interleaved sequence")

	# 标题页设置弹窗内 toggle_mode 音乐开关：按下后依次 FOCUS_OUT/PAUSED/RESUMED/FOCUS_IN，旧松手不得翻转开关；后续新点正常切换
	title._settings()
	await _frames(3)
	var music_toggle: BaseButton = null
	var modal_scroll: ScrollContainer = null
	if is_instance_valid(title._modal):
		var mstack: Array[Node] = [title._modal]
		while not mstack.is_empty():
			var mn: Node = mstack.pop_back()
			if modal_scroll == null and mn is ScrollContainer:
				modal_scroll = mn as ScrollContainer
			for ch in mn.get_children():
				mstack.append(ch)
		# 按先序查找首个 toggle_mode 按钮（即背景音乐开关）
		var q: Array[Node] = [title._modal]
		while not q.is_empty():
			var cur: Node = q.pop_front()
			if cur is BaseButton and (cur as BaseButton).toggle_mode:
				music_toggle = cur as BaseButton
				break
			for ch in cur.get_children():
				q.append(ch)
	_check(music_toggle != null, "Title settings modal exposes music toggle_mode button")
	if music_toggle != null:
		if modal_scroll != null:
			modal_scroll.ensure_control_visible(music_toggle)
			await _frames(2)
		_check(not music_toggle.button_pressed and not AudioManager.bgm_enabled, "Music toggle starts OFF matching bgm_enabled=false")
		_push_button(music_toggle, true)
		_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
		_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
		_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
		_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
		_push_button(music_toggle, false)
		await _frames(2)
		_check(not music_toggle.button_pressed and not AudioManager.bgm_enabled, "Title settings music toggle ignores stale release after resume")
		_push_button(music_toggle, true)
		_push_button(music_toggle, false)
		await _frames(2)
		_check(music_toggle.button_pressed and AudioManager.bgm_enabled, "Title settings music toggle fresh tap turns ON")
		_push_button(music_toggle, true)
		_push_button(music_toggle, false)
		await _frames(2)
		_check(not music_toggle.button_pressed and not AudioManager.bgm_enabled, "Title settings music toggle second fresh tap turns OFF")
	if is_instance_valid(title._modal):
		title._modal.queue_free()
		await _frames(2)

	# 仅清理测试注入的流（不调用 quit），恢复默认音乐偏好
	AudioManager.set_bgm_enabled(true)
	bgm_p.stop()
	bgm_p.stream = null
	amb_p.stop()
	amb_p.stream = null
	sfx_p.stop()
	sfx_p.stream = null

	title.queue_free()
	get_tree().paused = false
	await _frames(3)


func _test_camera_resume() -> void:
	var cam := Camera2D.new()
	cam.set_script(CAMERA_SCRIPT)
	cam.position = Vector2(200.0, 200.0)
	add_child(cam)
	cam.make_current()
	await _frames(3)

	var tap_box := [0]
	cam.world_tapped.connect(func(_p: Vector2) -> void: tap_box[0] = int(tap_box[0]) + 1)

	# 1. 单指拖拽中途触发 PAUSED + FOCUS_OUT -> 清空手势与惯性，恢复后旧松手不触发点击
	_push_touch(0, Vector2(300.0, 400.0), true)
	_push_drag(0, Vector2(240.0, 360.0), Vector2(-60.0, -40.0))
	await _frames(2)
	_check(cam.has_active_gesture(), "Camera tracks active drag before pause")
	var pos_before_pause: Vector2 = cam.position

	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(2)
	_check(not cam.has_active_gesture(), "Camera clears active touch gesture on pause/focus_out")
	_check(cam._pan_velocity == Vector2.ZERO, "Camera clears pan inertia on pause/focus_out")

	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(2)
	# 旧触点松手不应触发 world_tapped 或位移
	_push_touch(0, Vector2(240.0, 360.0), false)
	await _frames(2)
	_check(int(tap_box[0]) == 0, "Camera stale release after resume does not emit world_tapped")
	_check(cam.position.is_equal_approx(pos_before_pause), "Camera position stays stable after stale release")

	# 2. 双指捏合缩放中途失焦 -> _target_zoom 对齐当前 zoom，恢复后不再漂移缩放
	_push_touch(0, Vector2(200.0, 400.0), true)
	_push_touch(1, Vector2(400.0, 400.0), true)
	_push_drag(1, Vector2(560.0, 400.0), Vector2(160.0, 0.0))
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	var zoom_at_pause: float = cam.zoom.x
	_check(is_equal_approx(cam._target_zoom, zoom_at_pause), "Camera snaps _target_zoom to current zoom on pause")
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	cam._process(0.25)
	_check(is_equal_approx(cam.zoom.x, zoom_at_pause), "Camera does not continue stale pinch zoom after resume")
	# 清理旧双指松手
	_push_touch(0, Vector2(200.0, 400.0), false)
	_push_touch(1, Vector2(560.0, 400.0), false)
	await _frames(2)

	# 3. 恢复后的全新轻点与拖拽正常生效
	_push_touch(2, Vector2(320.0, 420.0), true)
	_push_touch(2, Vector2(320.0, 420.0), false)
	await _frames(2)
	_check(int(tap_box[0]) == 1, "Camera accepts fresh tap after resume")

	var pos_before_fresh_drag: Vector2 = cam.position
	_push_touch(3, Vector2(320.0, 420.0), true)
	_push_drag(3, Vector2(260.0, 420.0), Vector2(-60.0, 0.0))
	_push_touch(3, Vector2(260.0, 420.0), false)
	await _frames(2)
	_check(not cam.position.is_equal_approx(pos_before_fresh_drag), "Camera accepts fresh drag after resume")

	cam.queue_free()
	await _frames(2)


func _test_fishing_pier_resume() -> void:
	var game := FISHING_SCENE.instantiate()
	add_child(game)
	game.start_with_context(_make_ctx("producer_pier"))
	await _frames(3)

	var btn: Button = game._action_btn
	game._forced_catch_id = "sardine"
	# 抛竿并推进到 BITE
	_push_button(btn, true)
	_push_button(btn, false)
	game._process(1.0)
	game._process(3.2)
	_check(game._phase == game.Phase.BITE, "Fishing reaches BITE before suspend test")

	# 按住按钮咬钩进入 REEL，并同步按住空格
	_push_button(btn, true)
	_push_key(KEY_SPACE, true)
	await _frames(2)
	game._reel_progress = 0.55
	_check(game._phase == game.Phase.REEL and game._btn_holding and game._key_holding, "Fishing enters REEL with button+key hold")

	# 模拟失焦/后台 + 暂停树
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	get_tree().paused = true
	await _frames(3)
	_check(not game._btn_holding and not game._stage_holding and not game._key_holding, "Fishing clears all hold flags on pause/focus_out")
	# 即使在未暂停树但仍失焦态，_process 也应冻结
	get_tree().paused = false
	var prog_frozen: float = game._reel_progress
	game._process(0.5)
	_check(is_equal_approx(game._reel_progress, prog_frozen), "Fishing freezes reel progress while unfocused/paused")

	# 恢复并派发旧松手：进度保留，不异常跳阶段
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(btn, false)
	_push_key(KEY_SPACE, false)
	await _frames(2)
	_check(game._phase == game.Phase.REEL and absf(game._reel_progress - prog_frozen) < 0.05, "Fishing preserves REEL progress across resume + stale release")

	# 再测 CATCH 阶段：按住按钮期间触发 FOCUS_OUT -> 恢复后旧松手不得误推进卡片，下一次新点击才推进
	game._complete_catch()
	game._catch_lock_timer = 0.0
	_push_button(btn, true)
	await _frames(1)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(btn, false)
	await _frames(2)
	_check(game._phase == game.Phase.CATCH, "Fishing stale release after focus loss keeps CATCH card")

	# 全新点击推进到下一竿 CAST，保留已完成钓获计数
	_push_button(btn, true)
	_push_button(btn, false)
	await _frames(2)
	_check(game._phase == game.Phase.CAST and game._catches_done == 1, "Fishing fresh tap after resume advances to CAST keeping catches_done")

	game.queue_free()
	await _frames(2)



func _test_grooming_shop_resume() -> void:
	var game := GROOMING_SCENE.instantiate()
	add_child(game)
	game.start_with_context(_make_ctx("shop_grooming"))
	await _frames(3)

	var stage: Control = game._stage
	var spot0_global: Vector2 = stage.get_global_rect().position + stage._get_spot_world_pos(stage._spots[0])
	var spot1_global: Vector2 = stage.get_global_rect().position + stage._get_spot_world_pos(stage._spots[1])
	var spot_far_global: Vector2 = stage.get_global_rect().position + stage._get_spot_world_pos(stage._spots[14])

	# 触控按住拖动 + 键盘空格轻扫
	_push_touch(0, spot0_global, true)
	_push_drag(0, spot1_global, spot1_global - spot0_global)
	_push_key(KEY_SPACE, true)
	# push_input 同步派发。立即模拟中断，避免自动轻扫先完成打湿并正常清除拖拽。
	_check(stage._is_dragging and stage._key_sweeping and stage._clean_pct > 0.0, "Grooming starts touch drag + key sweep with progress")

	# 后台失焦 + 模拟暂停树
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	get_tree().paused = true
	await _frames(2)
	_check(not stage._is_dragging and not stage._key_sweeping and stage._active_touch_idx == -1, "Grooming clears drag and key sweep on pause/focus_out")

	get_tree().paused = false
	var clean_saved: float = stage._clean_pct
	stage._process(0.5)
	_check(is_equal_approx(stage._clean_pct, clean_saved), "Grooming freezes progress while suspended")

	# 恢复后派发旧拖动（无新 touch down）与旧松手：不得重新激活拖拽或推进进度
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_drag(0, spot_far_global, spot_far_global - spot1_global)
	_push_touch(0, spot_far_global, false)
	_push_key(KEY_SPACE, false)
	await _frames(2)
	_check(not stage._is_dragging and is_equal_approx(stage._clean_pct, clean_saved), "Grooming ignores stale drag/release after resume and keeps progress")

	# 全新触控拖拽正常工作
	_push_touch(1, spot_far_global, true)
	_push_drag(1, spot_far_global + Vector2(20.0, 0.0), Vector2(20.0, 0.0))
	_push_touch(1, spot_far_global + Vector2(20.0, 0.0), false)
	await _frames(2)
	_check(stage._clean_pct > clean_saved, "Grooming fresh touch drag advances progress after resume")

	game.queue_free()
	await _frames(2)



func _test_cat_meal_shop_resume() -> void:
	var game := CAT_MEAL_SCENE.instantiate()
	add_child(game)
	game.start_with_context(_make_ctx("shop_cat_meal"))
	await _frames(3)

	# 放三文鱼到砧板并开始长按挤猫条 + 砧板滑动
	game._select_meat("salmon")
	var stage: Control = game._stage
	var board_c: Vector2 = stage.get_global_rect().position + stage._get_board_rect().get_center()
	_push_button(game._squeeze_btn, true)
	_push_touch(0, board_c - Vector2(20.0, 0.0), true)
	await _frames(2)
	game._process(0.20)
	_check(game._is_squeezing and stage._is_swiping and stage.board_meat == "salmon", "CatMeal active squeeze + board swipe before pause")

	# 失焦 + 后台 + 暂停树
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	get_tree().paused = true
	await _frames(2)
	_check(not game._is_squeezing and not stage._is_swiping and is_equal_approx(game._squeeze_t, 0.0), "CatMeal clears squeeze and board swipe on pause/focus_out")
	_check(stage.board_meat == "salmon", "CatMeal preserves meat on board across pause")

	# 恢复 + 旧松手/旧拖动不得误切或误加猫条
	get_tree().paused = false
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(game._squeeze_btn, false)
	_push_drag(0, board_c + Vector2(30.0, 0.0), Vector2(50.0, 0.0))
	_push_touch(0, board_c + Vector2(30.0, 0.0), false)
	await _frames(2)
	_check(stage.chop_count == 0 and not game._bowl_items.has("cat_strip"), "CatMeal ignores stale board drag and squeeze release after resume")

	# 全新触控滑动切肉正常切入碗中
	stage._anim_t += 1.0
	_push_touch(1, board_c - Vector2(30.0, 0.0), true)
	_push_drag(1, board_c + Vector2(30.0, 0.0), Vector2(60.0, 0.0))
	_push_touch(1, board_c + Vector2(30.0, 0.0), false)
	stage._anim_t += 1.0
	_push_touch(2, board_c - Vector2(30.0, 0.0), true)
	_push_drag(2, board_c + Vector2(30.0, 0.0), Vector2(60.0, 0.0))
	_push_touch(2, board_c + Vector2(30.0, 0.0), false)
	await _frames(2)
	_check(game._bowl_items.has("salmon"), "CatMeal fresh touch swipe chop works after resume")

	# 测试按住上菜按钮时失焦 -> 恢复后旧松手不误上菜，随后新点击正常上菜
	game._add_bowl_item("egg_yolk")
	_push_button(game._serve_btn, true)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(game._serve_btn, false)
	await _frames(2)
	_check(not game._is_busy and game._orders_served == 0, "CatMeal stale serve button release after focus loss does not trigger serve")
	_push_button(game._serve_btn, true)
	_push_button(game._serve_btn, false)
	await _frames(2)
	_check(game._is_busy, "CatMeal fresh serve button tap works after resume")

	game.queue_free()
	await _frames(2)



func _test_grilled_fish_resume() -> void:
	var game := GRILLED_FISH_SCENE.instantiate()
	add_child(game)
	game.start_with_context(_make_ctx("shop_grilled_fish"))
	await _frames(3)

	# 放第 1 条鱼并烤一半，然后按住放鱼按钮期间切后台
	_push_button(game._put_fish_btn, true)
	_push_button(game._put_fish_btn, false)
	game._process(1.0)
	_check(int(game._slots[0]["state"]) == game.SlotState.COOK_A, "GrilledFish slot 0 cooking before pause")

	_push_button(game._put_fish_btn, true)
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var t_frozen: float = game._time_left
	var cook_frozen: float = float(game._slots[0]["cook_timer"])
	# 模拟未暂停树但处于失焦/后台态时，定时器必须冻结不烤焦
	game._process(5.0)
	_check(is_equal_approx(game._time_left, t_frozen), "GrilledFish freezes shift timer while suspended")
	_check(is_equal_approx(float(game._slots[0]["cook_timer"]), cook_frozen), "GrilledFish freezes grill cook timer while suspended")

	# 恢复 + 旧松手不得多放第 2 条鱼
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(game._put_fish_btn, false)
	await _frames(2)
	_check(int(game._slots[1]["state"]) == game.SlotState.EMPTY, "GrilledFish stale release on put_fish_btn does not place second fish")

	# 全新点击正常放第 2 条鱼
	_push_button(game._put_fish_btn, true)
	_push_button(game._put_fish_btn, false)
	await _frames(2)
	_check(int(game._slots[1]["state"]) == game.SlotState.COOK_A, "GrilledFish fresh tap after resume places second fish")

	game.queue_free()
	await _frames(2)



func _test_dog_bbq_resume() -> void:
	var game := DOG_BBQ_SCENE.instantiate()
	add_child(game)
	game.start_with_context(_make_ctx("shop_dog_bbq"))
	await _frames(3)

	# 按住鼓风按钮升温烤到 >25%，同时按住空格
	_push_button(game._fan_btn, true)
	_push_key(KEY_SPACE, true)
	game._process(2.0)
	_check(game._holding_fan and game._key_fanning and game._bone_progress[0] > 20.0, "DogBBQ fanning heats and cooks bone before pause")

	# 失焦 + 后台 -> 清空鼓风按住并冻结计时/火候/熟度
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var t_frozen: float = game._time_left
	var heat_frozen: float = game._heat
	var prog_frozen: float = game._bone_progress[0]
	_check(not game._holding_fan and not game._key_fanning, "DogBBQ clears fan hold flags on pause/focus_out")
	game._process(3.0)
	_check(is_equal_approx(game._time_left, t_frozen) and is_equal_approx(game._heat, heat_frozen) and is_equal_approx(game._bone_progress[0], prog_frozen), "DogBBQ freezes timer/heat/progress while suspended")

	# 恢复 + 旧松手
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(game._fan_btn, false)
	_push_key(KEY_SPACE, false)
	await _frames(2)

	# 按住起锅上菜按钮期间失焦 -> 恢复后旧松手不得提前起锅
	_push_button(game._serve_btn, true)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(game._serve_btn, false)
	await _frames(2)
	_check(game._bones_completed == 0, "DogBBQ stale release on serve_btn after focus loss does not serve bone")

	# 恢复后全新按住鼓风正常工作
	var heat_before_fresh: float = game._heat
	_push_button(game._fan_btn, true)
	_check(game._holding_fan and game._heat > heat_before_fresh, "DogBBQ fresh fan hold works after resume")
	_push_button(game._fan_btn, false)

	game.queue_free()
	await _frames(2)



func _test_capybara_onsen_resume() -> void:
	var game := CAPYBARA_ONSEN_SCENE.instantiate()
	add_child(game)
	game.start_with_context(_make_ctx("shop_capybara_onsen"))
	await _frames(3)

	# 按住暖汤按钮期间切后台 + 失焦
	_push_button(game._warm_btn, true)
	_notify_tree(NOTIFICATION_APPLICATION_PAUSED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var t_frozen: float = game._time_left
	var need_frozen: float = float(game._capybaras[0]["need_timer"])
	game._process(4.0)
	_check(is_equal_approx(game._time_left, t_frozen) and is_equal_approx(float(game._capybaras[0]["need_timer"]), need_frozen), "CapybaraOnsen freezes timers while suspended")

	# 恢复后旧松手不得误触发照料
	_notify_tree(NOTIFICATION_APPLICATION_RESUMED)
	_notify_tree(NOTIFICATION_APPLICATION_FOCUS_IN)
	_push_button(game._warm_btn, false)
	await _frames(2)
	_check(game._care_done == 0, "CapybaraOnsen stale button release after resume does not trigger care")

	# 全新点击暖汤按钮正常照料第 0 只水豚
	_push_button(game._warm_btn, true)
	_push_button(game._warm_btn, false)
	await _frames(2)
	_check(game._care_done == 1, "CapybaraOnsen fresh tap works after resume")

	game.queue_free()
	await _frames(2)


func _test_title_enter_while_backgrounded() -> void:
	# 将标题页设为 current_scene（本测试节点保留为 root 兄弟节点），通过根节点广播通知验证 _enter() 异步切场景。
	var tree := get_tree()
	var title := HARBOR_TITLE_SCENE.instantiate()
	tree.root.add_child(title)
	tree.current_scene = title
	await _frames(3)
	_check(tree.paused and tree.current_scene == title, "Title ready as current_scene with tree.paused=true")

	# 点击进入小镇的同帧触发 FOCUS_OUT + PAUSED
	title._start.pressed.emit()
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await _frames(10)
	_check(tree.current_scene == title, "Title delays TownWorld scene switch while backgrounded (10 frames)")
	_check(tree.paused, "SceneTree stays paused while title enter is deferred in background")
	_check(title._pending_enter and title._loading, "Title marks _pending_enter and prevents duplicate enter")

	# 重复通知与重复点击不得卡死或重复进镇
	title._start.pressed.emit()
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(2)

	# 仅发 RESUMED（尚未 FOCUS_IN）：仍应保持暂停且未切入主城
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	await _frames(4)
	_check(tree.current_scene == title and tree.paused, "Title waits for FOCUS_IN after RESUMED before entering TownWorld")

	# 发 FOCUS_IN（加重复恢复通知）：单次切入主城、解除暂停且可正常交互
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	tree.root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	await _frames(8)

	var town := tree.current_scene
	var town_count := 0
	for ch in tree.root.get_children():
		if ch.name == "TownWorld":
			town_count += 1
	_check(town != null and town != title and town.name == "TownWorld", "Title completes TownWorld switch once all suspend reasons clear")
	_check(town_count == 1, "Exactly one TownWorld entered (no duplicate enter)")
	_check(not tree.paused, "SceneTree unpaused after TownWorld enters")
	if town != null and town.name == "TownWorld":
		_check(bool(town.get("_town_ready")), "Entered TownWorld is ready")
		_check(bool(town.call("is_town_interactive")), "Entered TownWorld is interactive and playable")
		town.queue_free()
		tree.current_scene = self
		await _frames(3)
