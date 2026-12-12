extends Node

# 教学不接管主城输入。即使按其他顺序经营，也从实际达成的目标继续。
const Sheet := preload("res://ui/pocket_panel.gd")
const Keepsake := preload("res://world/agents/keepsake.gd")
const GUIDE := {
	"rescue": ["喷泉边的小客人", "它淋湿了，带去洗个热水澡吧。", "去洗护屋"],
	"meal": ["给新朋友做顿饭", "点猫饭馆做一餐，或去码头钓鱼。", "去做饭"],
	"claim": ["第一笔收入", "小镇送来谢礼，打开委托板领取。", "领奖"],
	"staff": ["有人来帮忙了", "在图鉴里为一只猫选择工作地点。", "去派驻"],
	"build": ["给这条街添点什么", "摆一张长椅，或升级烤鱼摊扩炉。", "去布置"],
}
var town
var _guide: PanelContainer
var _heading: Label
var _detail: Label
var _action: Button
var _pending: MiniGameResult
var _stored := true
var _skip: Button
var _reminder := ""
var _focus_tween: Tween
var _first_stray: Node2D
var _idle_elapsed := 0.0
var _day_today := ""
var _checkin := false
var _suspended := 0


func setup(world: Node) -> void:
	town = world
	town.system_menu_requested.connect(_menu)
	TimeWeatherManager.phase_changed.connect(_phase_changed)
	town.placement_confirmed.connect(_placed)
	MiniGameBridge.minigame_completed.connect(_record_shift)
	MiniGameBridge.shift_settled.connect(_settled)
	GameManager.shop_level_changed.connect(_upgraded)
	QuestManager.quests_updated.connect(_advance)
	ResidentManager.manual_assignment_changed.connect(_assigned)
	if SaveManager.write_blocked:
		return
	if town.is_new_town and not SaveManager.story.has("intro"):
		SaveManager.story["intro"] = "rescue"
		SaveManager.story["started"] = Time.get_date_string_from_system()
	# 老玩家无需从头做教学。
	_day_today = Time.get_date_string_from_system()
	var previous := str(SaveManager.story.get("last_visit", ""))
	_checkin = not previous.is_empty() and _day_today > previous
	if not _checkin:
		SaveManager.story["last_visit"] = _day_today
	_build_guide()
	_advance()
	_show_step(true)
	if town.is_new_town:
		_save()


func _phase_changed(_phase: String, _name: String, _tint: Color) -> void:
	SynergyManager.recalculate(GameManager.placed_buildings)


func _save() -> bool:
	if SaveManager.save_game():
		return true
	town._show_save_failure()
	return false


func _step() -> String:
	return str(SaveManager.story.get("intro", "done"))


func _build_guide() -> void:
	_guide = PanelContainer.new()
	_guide.name = "FirstDay"
	_guide.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFFCF0"), Color("#75513B"), 3, 32, 22, 20, 8))
	town._hud.add_child(_guide)
	_guide.hide()
	_guide.minimum_size_changed.connect(_layout.call_deferred)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_guide.add_child(row)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 38)
	_heading.add_theme_color_override("font_color", Color("#215F50"))
	box.add_child(_heading)
	_detail = Label.new()
	_detail.add_theme_font_size_override("font_size", 29)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_theme_color_override("font_color", Color("#573821"))
	box.add_child(_detail)
	_action = Button.new()
	_action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action.custom_minimum_size = Vector2(218, 130)
	_action.add_theme_font_size_override("font_size", 33)
	StorybookUI.style_cta_button(_action, "mint", 24)
	_action.pressed.connect(_guide_action)
	row.add_child(_action)
	_skip = Button.new()
	_skip.text = "跳过"
	_skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip.custom_minimum_size = Vector2(124, 126)
	_skip.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_skip, "cream", 24)
	_skip.pressed.connect(_skip_tutorial)
	row.add_child(_skip)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var bottom := float(SafeAreaHelper.get_viewport_insets(get_viewport()).bottom)
	var w := minf(1030, vp.x - 52)
	_detail.custom_minimum_size.x = maxf(200.0, w - 460.0)
	_guide.size = Vector2(w, 190)
	_guide.position = Vector2((vp.x - w) * 0.5, vp.y - bottom - 204 - _guide.size.y)


func _advance() -> void:
	if not _guide:
		return
	var step := _step()
	var old_step := step
	if step == "claim" and QuestManager.current_milestone_index > 0:
		step = "staff"
	if step == "staff" and not ResidentManager.shop_assignments.is_empty():
		step = "build"
	if step == "build" and SaveManager.story.get("improved", false):
		step = "done"
	if step != old_step:
		SaveManager.story["intro"] = step
		if step == "done":
			_reminder = "第一天的纪念照已放进相册。以后可以从菜单翻看。"
			_remember("第一条街", str(SaveManager.story.get("friend", "")))
		_show_step()


func _show_step(focus := false) -> void:
	var step := _step()
	if not GUIDE.has(step):
		_guide.hide()
		return
	var labels: Array = GUIDE[step]
	_heading.text = labels[0]
	_detail.text = labels[1]
	_action.text = labels[2]
	_layout()
	if not focus:
		return
	if step == "rescue":
		if town._stray_cats.is_empty():
			town._spawn_stray_cat()
		if not town._stray_cats.is_empty():
			_first_stray = town._stray_cats.front()
			var at := Vector2i(21, 23)
			if not town._road_list.has(at):
				at = town._road_list.front()
			_first_stray.current_cell = at
			_first_stray.position = IsoGrid.grid_to_world(at)
			_first_stray._wait_timer = 3600.0
			_first_stray.scale = Vector2.ONE * 1.4
			_focus(_first_stray.position, 1.52)
		town._goal_tracker_strip.hide()
		town._toast_label.hide()
	elif step == "meal":
		_follow_friend()


func _focus(at: Vector2, zoom := 1.18) -> void:
	if _focus_tween:
		_focus_tween.kill()
	var cam: Camera2D = town._camera
	cam.set_target_zoom_immediate(zoom)
	_focus_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(cam, "position", at - Vector2(0, 42), 0.48)


func _skip_tutorial() -> void:
	SaveManager.story["intro"] = "done"
	town._goal_tracker_strip.show()
	_guide.hide()
	if is_instance_valid(_first_stray):
		_first_stray._wait_timer = 1.5
		_first_stray.scale = Vector2.ONE
	town._apply_responsive_camera_framing()
	_save()


func _guide_action() -> void:
	if not town.is_town_idle():
		return
	match _step():
		"rescue":
			if is_instance_valid(_first_stray):
				town._interact_with_stray_cat(_first_stray)
			else:
				_launch("shop_grooming")
		"meal":
			_launch("shop_cat_meal")
		"claim":
			town._on_open_quest_board()
		"staff":
			town._on_roster_button_pressed()
		"build":
			town._on_build_drawer_toggle()


func _launch(bid: String) -> void:
	var nodes: Array = town._building_nodes.get(bid, [])
	if nodes.is_empty():
		return
	var store: Node2D = nodes.front()
	_focus(store.position)
	town._launch_building_minigame(store)


func _assigned() -> void:
	_advance()
	for agent in town._animal_agents:
		if agent.resident and agent.resident.assigned_building_id != "":
			agent.visit_site(agent.resident.assigned_building_id, "来上班啦")


func _placed(key: String, _cell: Vector2i) -> void:
	if _step() == "build":
		SaveManager.story["improved"] = true
		_advance()
		_save()
	if key.begins_with("decor_"):
		for agent in town._animal_agents:
			if agent.visit_site(key):
				break


func _upgraded(_id: String, _level: int) -> void:
	if _step() == "build":
		SaveManager.story["improved"] = true
		_advance()


func _record_shift(res: MiniGameResult) -> void:
	if not res.completed:
		return
	if res.resident_uid != "":
		_remember("搬进小镇", res.resident_uid)
		if res.building_id == "shop_grooming" and _step() == "rescue":
			SaveManager.story["friend"] = res.resident_uid
			SaveManager.story["intro"] = "meal"
			town._goal_tracker_strip.show()
	if res.full_clear and res.building_id == "shop_cat_meal" and _step() == "meal":
		var friend := ResidentManager.get_instance_by_uid(str(SaveManager.story.get("friend", "")))
		if friend:
			ResidentManager._apply_bond_exp_to_instance(friend, 20)
			friend.mood = minf(100.0, friend.mood + 10)
			_remember("第一顿猫饭", friend.uid)
		SaveManager.story["intro"] = "claim"
	if res.full_clear and res.building_id == "shop_capybara_onsen":
		_remember("柚子暖汤", res.resident_uid)
	_advance()
	_show_step()


func _remember(label: String, uid: String) -> void:
	var book: Array = SaveManager.story.get("album", [])
	var moment := {"date": TimeWeatherManager.day_number, "uid": uid, "label": label}
	if not book.has(moment):
		book.push_front(moment)
		if book.size() > 40:
			book.resize(40)
	SaveManager.story["album"] = book


func _settled(result: MiniGameResult, saved: bool) -> void:
	_pending = result
	_stored = saved


func _process(delta: float) -> void:
	if not _guide:
		return
	var free: bool = town.is_town_idle()
	_guide.visible = free and GUIDE.has(_step())
	if not free:
		return
	if _pending:
		_show_receipt(_pending, _stored)
		_pending = null
	elif _checkin:
		_checkin = false
		_welcome_back()
	elif _reminder != "":
		GameManager.show_toast(_reminder)
		_reminder = ""
	_idle_elapsed += delta
	if _idle_elapsed >= 90:
		_idle_elapsed = 0
		_save()


func _follow_friend() -> void:
	for cat in town._animal_agents:
		if cat.resident and cat.resident.uid == SaveManager.story.get("friend", ""):
			var shops: Array = town._building_nodes.get("shop_cat_meal", [])
			if not shops.is_empty():
				cat.visit_site(shops[0].instance_id, "来吃第一顿饭")
			cat.say("肚子咕咕叫了…")
			_focus(cat.position, 1.24)
			break


func _open(title: String):
	var panel := Sheet.new(title)
	if not town.open_town_panel(panel):
		panel.free()
		return null
	return panel


func _portrait(species_id: String) -> Texture2D:
	var file := "res://assets/textures/species/%s.png" % species_id
	if ResourceLoader.exists(file):
		return load(file)
	return PackLoader.get_texture(species_id)


func _items(goods: Dictionary) -> String:
	var labels: PackedStringArray = []
	for item in goods:
		if int(goods[item]) > 0:
			labels.append("%s × %d" % [InventoryManager.get_item_display_name(item), goods[item]])
	return "、".join(labels)


func _show_receipt(result: MiniGameResult, saved: bool) -> void:
	var panel = _open("今日收获" if result.full_clear else "提前收工")
	if panel == null:
		return
	var data := GameManager.building_catalog[result.building_id] as BuildingData
	var friend := ResidentManager.get_instance_by_uid(result.resident_uid)
	var input: LineEdit
	if friend:
		panel.picture(_portrait(friend.species_id), 274)
		var accessory := str(Keepsake.NAMES.get(friend.accessory_id, ""))
		panel.copy("戴上%s，成为小镇的一员" % accessory if accessory else "欢迎新邻居", 38, Sheet.LEAF)
		input = panel.field(friend.nickname, "给新朋友起个名字")
		if result.resident_uid == SaveManager.story.get("friend", ""):
			panel.tree_exited.connect(_follow_friend, CONNECT_ONE_SHOT)
	else:
		var path := "res://assets/textures/buildings/%s.png" % result.building_id
		var tex: Texture2D = load(path) if ResourceLoader.exists(path) else PackLoader.get_texture(result.building_id)
		if tex:
			panel.picture(tex)
	panel.copy(data.display_name, 40)
	if result.full_clear:
		var stars: Label = panel.copy("★ ".repeat(result.stars).strip_edges(), 64, Color("#AD541C"))
		stars.modulate.a = 0
		stars.create_tween().tween_property(stars, "modulate:a", 1.0, 0.36)
	var extra_coins := int(result.vip_bonus.get("bonus_coins", 0))
	var fame := result.stars * 5 + int(result.vip_bonus.get("bonus_fame", 0))
	panel.copy("小鱼干 +%d    繁荣度 +%d" % [result.coins_earned + extra_coins, fame], 40, Sheet.LEAF)
	var detail: PackedStringArray = []
	if result.staff_tip:
		detail.append("店员小费 +%d" % result.staff_tip)
	if result.festival_tip:
		detail.append("节庆 +%d" % result.festival_tip)
	if extra_coins:
		detail.append("探店奖励 +%d" % extra_coins)
	if not detail.is_empty():
		panel.copy("其中  " + " · ".join(detail), 29)
	if result.items_used:
		panel.copy("用掉了  " + _items(result.items_used))
	if result.items_earned:
		panel.copy("已入库  " + _items(result.items_earned), 34, Sheet.LEAF)
	if result.overflow:
		panel.copy("仓库已满，未放下  " + _items(result.overflow), 32, Color("#A33B22"))
	if result.fever_duration_sec > 0.0:
		panel.copy("营业热潮  ·  %d 秒双倍自动收益" % int(result.fever_duration_sec), 31)
	if not result.full_clear:
		panel.copy("已结算完成的部分。本次不计通关和挑战奖励。", 30)
	if result.building_id == "shop_cat_meal" and _step() == "claim" and result.full_clear:
		panel.copy("新朋友吃得很满足，羁绊经验 +20", 31)
	var status: Label = panel.copy("已保存到 %d 号小镇" % SaveManager.slot if saved else "还没保存，请检查空间后重试。", 28)
	var done: Button = panel.button("一起回家" if friend else "回到小镇", func() -> void:
		if friend and input and input.text.strip_edges() != friend.nickname:
			if not ResidentManager.rename_resident(friend.uid, input.text):
				status.text = "取个好听的名字吧"
				return
		if not SaveManager.last_error.is_empty() and not _save():
			status.text = SaveManager.last_error
			return
		panel.queue_free()
	)
	if not saved:
		done.text = "重试保存"


func show_resident(agent: Node2D) -> void:
	var inst: ResidentInstance = agent.resident
	if not inst or not town.is_town_idle():
		return
	var panel = _open(inst.nickname)
	if not panel:
		return
	agent.set_process(false)
	panel.tree_exited.connect(_release_agent.bind(agent))
	panel.picture(_portrait(inst.species_id), 290)
	var sp: SpeciesData = ResidentManager.species_catalog[inst.species_id]
	var keepsake := str(Keepsake.NAMES.get(inst.accessory_id, ""))
	panel.copy("  ·  ".join(PackedStringArray([sp.display_name, ResidentManager.get_trait_name(inst.trait_id)])) + ("  ·  " + keepsake if keepsake else ""), 32, Sheet.LEAF)
	var status: Label = panel.copy(_describe(inst), 33)
	var text: Label = panel.copy(ResidentManager.get_trait_chat_line(inst.trait_id), 34)
	var actions: HBoxContainer = panel.row()
	panel.button("摸摸头", func() -> void:
		AudioManager.play_sfx("cat_happy", -2, 0.08)
		AudioManager.vibrate()
		var key := "patted_" + inst.uid
		var today := TimeWeatherManager.day_number
		if int(SaveManager.story.get(key, 0)) != today:
			SaveManager.story[key] = today
			inst.mood = minf(100.0, inst.mood + 8.0)
			ResidentManager._apply_bond_exp_to_instance(inst, 8)
			var gift := InventoryManager.add_item("fish_common", 1)
			text.text = "呼噜噜，送你一条小鱼！" if gift else "呼噜噜，今天也喜欢你！"
			_save()
		else:
			text.text = "再挠挠耳朵后面…"
		status.text = _describe(inst)
		agent.say("最喜欢你了！")
	, "cream", actions)
	panel.button("喂食  ·  1 鲜鱼", func() -> void:
		var reward := ResidentManager.feed_resident(inst.uid)
		text.text = reward.message
		status.text = _describe(inst)
		if reward.ok:
			AudioManager.play_sfx("bowl_plop")
	, "gold", actions)
	if inst.assigned_building_id != "":
		panel.button("召回休息", func() -> void:
			ResidentManager.unassign_instance(inst.uid)
			agent.stop_visit()
			panel.queue_free()
			agent.say("下班咯！")
		, "cream")
	else:
		panel.button("安排工作", func() -> void:
			panel.queue_free()
			town._open_roster_panel(true)
		)
	panel.button("拍张合照", func() -> void:
		panel.queue_free()
		_take_photo(agent, "港湾一日")
	, "cream")


func _describe(inst: ResidentInstance) -> String:
	var favorite: String = ResidentManager.species_catalog[inst.species_id].favorite_tags[0] if not ResidentManager.species_catalog[inst.species_id].favorite_tags.is_empty() else "fish"
	var dish: String = {"fish":"鲜鱼", "yuzu":"柚子浴", "warm_tea":"热茶", "freeze_dried":"冻干", "bone":"烤骨头"}.get(favorite, InventoryManager.get_item_display_name(favorite))
	return "体力 %d  ·  心情 %d  ·  羁绊 Lv.%d\n最喜欢%s" % [inst.stamina, inst.mood, inst.bond_level, dish]


func _release_agent(agent: Node2D) -> void:
	if is_instance_valid(agent):
		agent.set_process(true)


func _take_photo(agent: Node2D, label: String) -> void:
	if not is_instance_valid(agent):
		return
	var uid: String = agent.resident.uid
	_focus(agent.position, 1.56)
	_remember(label, uid)
	if DisplayServer.get_name() != "headless":
		var moment: Dictionary = SaveManager.story.album.front()
		await get_tree().create_timer(0.54).timeout
		if town.is_town_idle() and is_instance_valid(agent):
			town._hud.hide()
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			town._hud.show()
			var side := mini(image.get_width(), image.get_height())
			var offset := (image.get_size() - Vector2i.ONE * side) / 2
			var photo := image.get_region(Rect2i(offset, Vector2i.ONE * side))
			photo.resize(600, 600, Image.INTERPOLATE_LANCZOS)
			var number := (int(SaveManager.story.get("shutter", 0)) + 1) % 40
			if photo.save_webp(_photo_path(number), true, 0.86) == OK:
				SaveManager.story["shutter"] = number
				for other in SaveManager.story.album:
					if other.get("photo", -1) == number:
						other.erase("photo")
				moment["photo"] = number
	_save()
	GameManager.show_toast("回忆已放进小镇相册。")


func _photo_path(id: int) -> String:
	return SaveManager.slot_file("user://snapshot_%02d.webp" % clampi(id, 0, 39))


func _menu() -> void:
	var panel = _open("我的小镇  ·  %d" % SaveManager.slot)
	if not panel:
		return
	var row: HBoxContainer = panel.row()
	panel.button("相册与成就", func(): _album(panel), "mint", row)
	panel.button("小镇出游", func(): _outings(panel), "gold", row)
	var cost := 300 + maxi(0, InventoryManager.capacity - 60) * 8
	var cap := InventoryManager.capacity
	if cap < 200:
		var upgrade: Button = panel.button("扩仓  %d → %d  ·  %d 小鱼干" % [cap, mini(200, cap + 20), cost], func() -> void:
			if cap == InventoryManager.capacity and EconomyManager.spend_coins(cost):
				InventoryManager.set_capacity(mini(200, cap + 20))
				_save()
				panel.queue_free()
				GameManager.show_toast("每种食材都能多放 20 份了！")
		, "cream")
		upgrade.disabled = EconomyManager.coins < cost
	panel.add_settings()
	panel.button("保存并返回标题页", func() -> void:
		if not SaveManager.write_blocked and not _save():
			panel.copy(SaveManager.last_error, 28)
			return
		get_tree().change_scene_to_file("res://ui/harbor_title.tscn")
	, "cream")
	panel.button("回到街上", panel.queue_free)


func _album(_parent: Control) -> void:
	var panel := Sheet.new("相册与成就")
	town._overlay_layer.add_child(panel)
	var cats := QuestManager._get_collected_cat_species_count()
	panel.copy("猫咪 %d / 6    ·    足迹 %d / 6    ·    里程碑 %d / %d" % [cats, GameManager.unlocked_districts.size(), QuestManager.claimed_milestone_ids.size(), QuestManager.MAIN_MILESTONES.size()], 31, Sheet.LEAF)
	var moments: Array = SaveManager.story.get("album", [])
	if moments.is_empty():
		panel.copy("点街上的居民拍张合照，或为第一只流浪猫洗个澡。")
	var unlocked := RecipeManager.get_unlocked_count()
	panel.copy("已学会 %d 道配方    ·    收录 %d 段回忆" % [unlocked, moments.size()], 30)
	for event in moments:
		var inst := ResidentManager.get_instance_by_uid(str(event.get("uid", "")))
		var label := "第 %d 天   %s" % [int(event.date), str(event.label)]
		var image: Texture2D
		if event.has("photo"):
			var photo := Image.load_from_file(_photo_path(int(event.photo)))
			if photo and not photo.is_empty():
				image = ImageTexture.create_from_image(photo)
		if not image and inst:
			image = _portrait(inst.species_id)
		var line := panel.row()
		if image:
			panel.picture(image, 196, line)
		panel.copy(label + ("\n" + inst.nickname if inst else ""), 32, Sheet.INK, line)


func _outings(menu: Control) -> void:
	var panel := Sheet.new("沿着海风去散步")
	town._overlay_layer.add_child(panel)
	var friend := _friend_agent()
	for item in [["north_terrace", "北坡野餐", "带 1 份南瓜，和小猫一起到风车下。"], ["south_lighthouse","灯塔夜市","夜间营业额增加 20%，完成一局营业收录足迹。"], ["sakura_shrine","樱花合影","带小猫去拍张照，留下属于你们的春天。"]]:
		var id: String = item[0]
		var rule := TownMapLayout.get_stage_def(id)
		var opened := GameManager.unlocked_districts.has(id)
		panel.copy(item[2] if opened else "镇长 Lv.%d 可开放" % int(rule.req_level), 32)
		var action := panel.button(item[1] if opened else item[1] + "  ·  未开放", func() -> void:
			if id == "north_terrace" and not InventoryManager.consume_item("pumpkin", 1):
				panel.copy("需要 1 份南瓜。可以建一座暖阳小菜园。")
				return
			menu.queue_free()
			panel.queue_free()
			var at: Vector2i = rule.signpost_cell
			if id == "sakura_shrine":
				at = Vector2i(22,4)
			elif id == "north_terrace":
				at = Vector2i(22,11)
				QuestManager.complete_outing("north_picnic")
			elif id == "south_lighthouse":
				at = Vector2i(22,39)
			if friend:
				friend.visit_landmark(at, item[1])
				if id == "sakura_shrine":
					QuestManager.complete_outing("shrine_photo")
				_take_photo(friend, item[1])
			_save()
		)
		action.disabled = not opened or not friend


func _friend_agent() -> Node2D:
	for agent in town._animal_agents:
		if agent.resident and agent.resident.uid == SaveManager.story.get("friend", ""):
			return agent
	return town._animal_agents.front() if not town._animal_agents.is_empty() else null


func _welcome_back() -> void:
	var agent := _friend_agent()
	if not agent:
		return
	var panel = _open("早安，又见面了")
	panel.picture(_portrait(agent.resident.species_id))
	panel.copy("%s 在喷泉边给你留了个位置。" % agent.resident.nickname, 40, Sheet.LEAF)
	var goal := QuestManager.get_current_milestone()
	panel.copy("今天一起去做件事吧。\n" + str(goal.get("title", "给小镇拍张新的照片")))
	panel.button("去看看它", func() -> void:
		panel.queue_free()
		_focus(agent.position, 1.4)
	)
	SaveManager.story["last_visit"] = _day_today
	_save()


func _notification(what: int) -> void:
	if not is_instance_valid(town) or not is_inside_tree():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_suspended = int(Time.get_unix_time_from_system())
	elif what == NOTIFICATION_APPLICATION_RESUMED and _suspended > 0:
		var started := _suspended
		_suspended = 0
		var elapsed := maxi(0, int(Time.get_unix_time_from_system()) - started)
		if elapsed > 0 and not SaveManager.write_blocked:
			GameManager.apply_runtime_dict(GameManager.runtime_to_dict(), elapsed)
			town._sync_all_shortage_badges()
			if elapsed >= 60:
				town._check_and_show_offline_earnings(started)
				_save()
