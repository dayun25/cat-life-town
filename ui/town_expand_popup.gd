class_name TownExpandPopup
extends Control

## 小镇六阶版图规划总览弹窗（竖屏 9:16 1080×1920 暖绘本风格）
## 展示 48×48 宽敞大世界六大渐进解锁区域（平地 / +1层石砌梯田 / 跨溪双邻区 / 跨海半岛 / +2层樱花山巅）、
## 固定地形锚点增益、镇长等级与小鱼干解锁条件，并支持一键解锁与实时资金刷新。

signal expand_confirmed(next_size: int, cost: int)
signal district_unlock_requested(district_id: String, cost: int, req_level: int)
signal closed()

const ICON_COIN_FISH: String = "res://assets/textures/ui/icon_coin_fish.png"

const STAGE_DEFS: Array[Dictionary] = [
	{
		"stage": 1,
		"district_id": "cat_main_street",
		"title": "一阶 · 渔港初心商街",
		"req_level": 1,
		"cost": 0,
		"biome_badge": "平地 · 海湾主街",
		"anchor_perk": "锚点：钓鱼码头(鲜味+15%) + 鱼形喷泉广场(人气+12%)",
		"sandbox_desc": "6×6 喷泉广场、外环林荫步道与月牙渔港湾，190+ 格宽敞核心商区",
		"badge_bg": Color("#E2F3E8"),
		"badge_border": Color("#4A8F67"),
		"badge_text": Color("#2E6B47"),
	},
	{
		"stage": 2,
		"district_id": "north_terrace",
		"title": "二阶 · 北坡暖阳梯田",
		"req_level": 2,
		"cost": 250,
		"biome_badge": "+1层石砌高台",
		"anchor_perk": "锚点：山坡风车水塔 +20%（周边田园菜园与民宅效率提升）",
		"sandbox_desc": "石砌挡土墙、4 处石阶与环山风车观景道，150+ 格暖阳田园高台",
		"badge_bg": Color("#FFF0CE"),
		"badge_border": Color("#C9892C"),
		"badge_text": Color("#8A5810"),
	},
	{
		"stage": 3,
		"district_id": "dog_park",
		"title": "三阶 · 汪汪公园与东港",
		"req_level": 3,
		"cost": 350,
		"biome_badge": "跨东溪原木桥",
		"anchor_perk": "锚点：海港补给船埠 + 汪汪飞盘广场 +20%（周边店铺人气）",
		"sandbox_desc": "双木桥迎柯基/柴犬、解锁大骨头烧烤摊与 230+ 格环园阳光草坡",
		"badge_bg": Color("#FDE7D2"),
		"badge_border": Color("#C9653B"),
		"badge_text": Color("#8E3F1D"),
	},
	{
		"stage": 4,
		"district_id": "capybara_onsen",
		"title": "四阶 · 卡皮巴拉竹林温泉谷",
		"req_level": 5,
		"cost": 500,
		"biome_badge": "跨西溪朱红竹桥",
		"anchor_perk": "锚点：天然露天热泉眼 +25%（周边温泉/洗护/按摩馆加成）",
		"sandbox_desc": "朱红双竹桥迎柚子水豚、解锁柚子温泉屋与 190+ 格幽静竹林谷",
		"badge_bg": Color("#DFEFE5"),
		"badge_border": Color("#3F7F5E"),
		"badge_text": Color("#275940"),
	},
	{
		"stage": 5,
		"district_id": "south_lighthouse",
		"title": "五阶 · 南岬灯塔与海鲜半岛",
		"req_level": 7,
		"cost": 850,
		"biome_badge": "跨海石拱桥半岛",
		"anchor_perk": "锚点：暖光海滨灯塔 夜市+20% + 鱼干节舞台（全城节庆/VIP加成）",
		"sandbox_desc": "210+ 格三面环海观景半岛与滨海长廊，打造海景美食露台街区",
		"badge_bg": Color("#E2EEF8"),
		"badge_border": Color("#46759E"),
		"badge_text": Color("#295073"),
	},
	{
		"stage": 6,
		"district_id": "sakura_shrine",
		"title": "六阶 · 云端樱花神社山巅",
		"req_level": 9,
		"cost": 1400,
		"biome_badge": "+2层鸟居山巅",
		"anchor_perk": "锚点：招财猫樱花神社 全城+15%（山巅常年微风落樱祈福）",
		"sandbox_desc": "双层石墙、朱红鸟居长阶与云端长廊，120+ 格落樱旗舰名店圣境",
		"badge_bg": Color("#FDE6EE"),
		"badge_border": Color("#BD5C7D"),
		"badge_text": Color("#8A3453"),
	},
]

var _unlocked_districts: Array[String] = ["cat_main_street"]
var _mayor_level: int = 1
var _built: bool = false
var _closing: bool = false

# Header & summary widgets
var _progress_label: Label
var _coin_balance_label: Label
var _progress_bar: ProgressBar
var _close_btn: Button
var _footer_hint_label: Label
var _cards_vbox: VBoxContainer

# Per-district widget references: district_id -> Dictionary
var _stage_widgets: Dictionary = {}


func setup_districts(unlocked_districts: Array, mayor_level: int) -> void:
	var normalized: Array[String] = []
	for item: Variant in unlocked_districts:
		var id_str: String = str(item)
		if not id_str.is_empty() and not normalized.has(id_str):
			normalized.append(id_str)
	_unlocked_districts = normalized
	_mayor_level = maxi(1, mayor_level)
	if _built:
		_refresh_view()


func setup(current_size_or_districts: Variant, mayor_level: int) -> void:
	if current_size_or_districts is Array:
		setup_districts(current_size_or_districts as Array, mayor_level)
		return
	var derived: Array[String] = _derive_unlocked_from_game_manager()
	setup_districts(derived, mayor_level)


func get_stage_button(district_id: String) -> Button:
	if not _stage_widgets.has(district_id):
		return null
	var entry: Dictionary = _stage_widgets[district_id] as Dictionary
	return entry.get("action_btn", null) as Button


func is_district_unlocked(district_id: String) -> bool:
	return _unlocked_districts.has(district_id)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_connect_live_signals()
	_refresh_view()
	modulate.a = 0.0
	var tw: Tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "modulate:a", 1.0, 0.14)


func _exit_tree() -> void:
	var eco: Node = _get_economy_manager()
	if eco != null and eco.is_connected("resources_changed", _on_resources_changed):
		eco.disconnect("resources_changed", _on_resources_changed)


func _get_autoload(autoload_name: String) -> Node:
	if is_inside_tree():
		return get_tree().root.get_node_or_null(autoload_name)
	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		return (main_loop as SceneTree).root.get_node_or_null(autoload_name)
	return null


func _get_economy_manager() -> Node:
	return _get_autoload("EconomyManager")


func _get_current_coins() -> int:
	var eco: Node = _get_economy_manager()
	if eco != null:
		return int(eco.get("coins"))
	return 0


func _derive_unlocked_from_game_manager() -> Array[String]:
	var result: Array[String] = []
	var gm: Node = _get_autoload("GameManager")
	if gm != null:
		var raw_list: Variant = gm.get("unlocked_districts")
		if raw_list is Array:
			for item: Variant in (raw_list as Array):
				var id_str: String = str(item)
				if not id_str.is_empty() and not result.has(id_str):
					result.append(id_str)
	if result.is_empty():
		result.append("cat_main_street")
	return result


func _connect_live_signals() -> void:
	var eco: Node = _get_economy_manager()
	if eco != null and not eco.is_connected("resources_changed", _on_resources_changed):
		eco.connect("resources_changed", _on_resources_changed)


func _on_resources_changed(_coins: int, _fish: int, _fame: int) -> void:
	if _built and not _closing:
		_refresh_view()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.name = "SafeMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)
	SafeAreaHelper.apply_to_control(margin, 24.0, 80.0, -24.0, -80.0, 960.0)

	var card := PanelContainer.new()
	card.name = "ExpandOverviewCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 28, 24.0, 22.0, 8)
	)
	margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 14)
	card.add_child(root_vbox)

	# 1. Header bar
	var header := HBoxContainer.new()
	header.name = "HeaderRow"
	header.add_theme_constant_override("separation", 12)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(header)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 4)
	header.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.text = "小镇六阶版图规划"
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title_lbl.add_theme_font_size_override("font_size", 36)
	title_vbox.add_child(title_lbl)

	_progress_label = Label.new()
	_progress_label.name = "ProgressCounterLabel"
	_progress_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_progress_label.add_theme_font_size_override("font_size", 22)
	title_vbox.add_child(_progress_label)

	# Live coin balance pill
	var coin_pill := PanelContainer.new()
	coin_pill.name = "CoinBalancePill"
	coin_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF1D0"), StorybookUI.COL_GOLD_DARK, 2, 16, 12.0, 8.0, 0)
	)
	header.add_child(coin_pill)

	var coin_hbox := HBoxContainer.new()
	coin_hbox.add_theme_constant_override("separation", 6)
	coin_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	coin_pill.add_child(coin_hbox)

	var coin_icon := TextureRect.new()
	coin_icon.custom_minimum_size = Vector2(28.0, 28.0)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var coin_tex: Texture2D = StorybookUI.load_icon(ICON_COIN_FISH, 32)
	if coin_tex != null:
		coin_icon.texture = coin_tex
	coin_hbox.add_child(coin_icon)

	_coin_balance_label = Label.new()
	_coin_balance_label.name = "CoinBalanceLabel"
	_coin_balance_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_coin_balance_label.add_theme_font_size_override("font_size", 22)
	coin_hbox.add_child(_coin_balance_label)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(60.0, 60.0)
	_close_btn.add_theme_font_size_override("font_size", 26)
	StorybookUI.style_cta_button(_close_btn, "cream", 18)
	_close_btn.pressed.connect(_close_popup)
	header.add_child(_close_btn)

	# 2. Overall 6-stage progress bar
	_progress_bar = ProgressBar.new()
	_progress_bar.name = "RegionProgressBar"
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = float(STAGE_DEFS.size())
	_progress_bar.value = 1.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0.0, 18.0)
	_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color("#E7D6BC")
	pb_bg.border_color = StorybookUI.COL_INK
	pb_bg.set_border_width_all(2)
	pb_bg.set_corner_radius_all(9)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = StorybookUI.COL_GOLD
	pb_fill.border_color = StorybookUI.COL_INK
	pb_fill.set_border_width_all(2)
	pb_fill.set_corner_radius_all(8)
	_progress_bar.add_theme_stylebox_override("background", pb_bg)
	_progress_bar.add_theme_stylebox_override("fill", pb_fill)
	root_vbox.add_child(_progress_bar)

	# 3. Scrollable list of all 6 stage cards
	var scroll := ScrollContainer.new()
	scroll.name = "StageListScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_cards_vbox = VBoxContainer.new()
	_cards_vbox.name = "StageCardsVBox"
	_cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_vbox.add_theme_constant_override("separation", 14)
	scroll.add_child(_cards_vbox)

	_stage_widgets.clear()
	for stage_def: Dictionary in STAGE_DEFS:
		_build_stage_card(_cards_vbox, stage_def)

	# 4. Footer bar
	var footer := HBoxContainer.new()
	footer.name = "FooterRow"
	footer.add_theme_constant_override("separation", 14)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(footer)

	_footer_hint_label = Label.new()
	_footer_hint_label.name = "FooterHintLabel"
	_footer_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer_hint_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_footer_hint_label.add_theme_font_size_override("font_size", 19)
	footer.add_child(_footer_hint_label)

	var close_footer_btn := Button.new()
	close_footer_btn.name = "ReturnTownButton"
	close_footer_btn.text = "返回小镇"
	close_footer_btn.custom_minimum_size = Vector2(180.0, 62.0)
	close_footer_btn.add_theme_font_size_override("font_size", 24)
	StorybookUI.style_cta_button(close_footer_btn, "wood", 18)
	close_footer_btn.pressed.connect(_close_popup)
	footer.add_child(close_footer_btn)


func _build_stage_card(parent: Control, stage_def: Dictionary) -> void:
	var district_id: String = str(stage_def["district_id"])
	var stage_title: String = str(stage_def["title"])
	var biome_badge: String = str(stage_def["biome_badge"])
	var anchor_perk: String = str(stage_def["anchor_perk"])
	var sandbox_desc: String = str(stage_def["sandbox_desc"])
	var req_level: int = int(stage_def["req_level"])
	var cost: int = int(stage_def["cost"])
	var badge_bg: Color = stage_def["badge_bg"] as Color
	var badge_border: Color = stage_def["badge_border"] as Color
	var badge_text: Color = stage_def["badge_text"] as Color

	var card := PanelContainer.new()
	card.name = "StageCard_%s" % district_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	# Row 1: Stage Title + Elevation/Biome Badge
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(top_row)

	var title_lbl := Label.new()
	title_lbl.name = "StageTitleLabel"
	title_lbl.text = stage_title
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title_lbl.add_theme_font_size_override("font_size", 25)
	top_row.add_child(title_lbl)

	var biome_pill := PanelContainer.new()
	biome_pill.name = "BiomeBadge"
	biome_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(badge_bg, badge_border, 2, 12, 10.0, 4.0, 0)
	)
	top_row.add_child(biome_pill)

	var biome_lbl := Label.new()
	biome_lbl.text = biome_badge
	biome_lbl.add_theme_color_override("font_color", badge_text)
	biome_lbl.add_theme_font_size_override("font_size", 17)
	biome_pill.add_child(biome_lbl)

	# Row 2: Fixed Anchor Perk Summary
	var perk_lbl := Label.new()
	perk_lbl.name = "AnchorPerkLabel"
	perk_lbl.text = anchor_perk
	perk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perk_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	perk_lbl.add_theme_font_size_override("font_size", 20)
	vbox.add_child(perk_lbl)

	# Row 3: Sandbox summary
	var desc_lbl := Label.new()
	desc_lbl.name = "SandboxDescLabel"
	desc_lbl.text = sandbox_desc
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	desc_lbl.add_theme_font_size_override("font_size", 18)
	vbox.add_child(desc_lbl)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.color = Color("#E4D0B0")
	vbox.add_child(divider)

	# Row 4: Live Requirements Status + Action CTA Button
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 12)
	bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(bottom_row)

	var req_vbox := VBoxContainer.new()
	req_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	req_vbox.add_theme_constant_override("separation", 3)
	bottom_row.add_child(req_vbox)

	var level_status_lbl := Label.new()
	level_status_lbl.name = "LevelStatusLabel"
	level_status_lbl.add_theme_font_size_override("font_size", 19)
	req_vbox.add_child(level_status_lbl)

	var cost_status_lbl := Label.new()
	cost_status_lbl.name = "CostStatusLabel"
	cost_status_lbl.add_theme_font_size_override("font_size", 19)
	req_vbox.add_child(cost_status_lbl)

	var action_btn := Button.new()
	action_btn.name = "UnlockButton_%s" % district_id
	action_btn.custom_minimum_size = Vector2(236.0, 62.0)
	action_btn.add_theme_font_size_override("font_size", 21)
	action_btn.pressed.connect(_on_district_action_pressed.bind(district_id, cost, req_level))
	bottom_row.add_child(action_btn)

	_stage_widgets[district_id] = {
		"card": card,
		"level_status": level_status_lbl,
		"cost_status": cost_status_lbl,
		"action_btn": action_btn,
		"req_level": req_level,
		"cost": cost,
	}


func _refresh_view() -> void:
	if not _built:
		return

	var current_coins: int = _get_current_coins()
	var unlocked_count: int = 0
	for stage_def: Dictionary in STAGE_DEFS:
		var did: String = str(stage_def["district_id"])
		if _unlocked_districts.has(did):
			unlocked_count += 1

	_progress_label.text = "已开放 %d / %d 大区域 · 当前镇长 Lv.%d" % [
		unlocked_count,
		STAGE_DEFS.size(),
		_mayor_level,
	]
	_coin_balance_label.text = "%d" % current_coins
	_progress_bar.value = float(unlocked_count)

	if unlocked_count >= STAGE_DEFS.size():
		_footer_hint_label.text = "✨ 恭喜镇长！48×48 六大区域版图已全面开放，尽情装点海滨萌宠大世界吧！"
	else:
		_footer_hint_label.text = "提示：也可直接点击地图桥头/石阶入口处的木质路标解锁对应区域~"

	for stage_def: Dictionary in STAGE_DEFS:
		var did: String = str(stage_def["district_id"])
		var req_level: int = int(stage_def["req_level"])
		var cost: int = int(stage_def["cost"])
		var entry: Dictionary = _stage_widgets.get(did, {}) as Dictionary
		if entry.is_empty():
			continue

		var card: PanelContainer = entry["card"] as PanelContainer
		var level_lbl: Label = entry["level_status"] as Label
		var cost_lbl: Label = entry["cost_status"] as Label
		var action_btn: Button = entry["action_btn"] as Button

		var unlocked: bool = _unlocked_districts.has(did)
		var level_ok: bool = _mayor_level >= req_level
		var coins_ok: bool = current_coins >= cost
		var can_unlock: bool = (not unlocked) and level_ok and coins_ok

		if unlocked:
			card.add_theme_stylebox_override(
				"panel",
				StorybookUI.make_panel_box(Color("#F0FAF3"), StorybookUI.COL_MINT_DARK, 2, 20, 18.0, 14.0, 2)
			)
			level_lbl.text = "镇长条件：Lv.%d（✓ 已达成）" % req_level
			level_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
			cost_lbl.text = "开放费用：免费" if cost <= 0 else "开放费用：%d 小鱼干（✓ 已开放）" % cost
			cost_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)

			action_btn.disabled = true
			action_btn.text = "✓ 已开放"
			_style_unlocked_badge_button(action_btn)
		elif can_unlock:
			card.add_theme_stylebox_override(
				"panel",
				StorybookUI.make_panel_box(Color("#FFF5DD"), StorybookUI.COL_GOLD_DARK, 3, 20, 18.0, 14.0, 4)
			)
			level_lbl.text = "镇长条件：Lv.%d（✓ 已达标）" % req_level
			level_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
			cost_lbl.text = "开放费用：免费" if cost <= 0 else "开放费用：%d 小鱼干（✓ 资金充足）" % cost
			cost_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)

			action_btn.disabled = false
			action_btn.text = "免费解锁" if cost <= 0 else "解锁区域 (%d)" % cost
			var cta_variant: String = "gold" if req_level >= 9 else "coral"
			StorybookUI.style_cta_button(action_btn, cta_variant, 16)
			action_btn.remove_theme_stylebox_override("disabled")
			action_btn.remove_theme_color_override("font_disabled_color")
		else:
			card.add_theme_stylebox_override(
				"panel",
				StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD_LIGHT, 2, 20, 18.0, 14.0, 1)
			)
			if level_ok:
				level_lbl.text = "镇长条件：Lv.%d（✓ 已达标）" % req_level
				level_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
			else:
				level_lbl.text = "镇长条件：需 Lv.%d（当前 Lv.%d）" % [req_level, _mayor_level]
				level_lbl.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)

			if cost <= 0:
				cost_lbl.text = "开放费用：免费"
				cost_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
			elif coins_ok:
				cost_lbl.text = "开放费用：%d 小鱼干（✓ 资金充足）" % cost
				cost_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
			else:
				cost_lbl.text = "开放费用：%d 小鱼干（还差 %d）" % [cost, cost - current_coins]
				cost_lbl.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)

			action_btn.disabled = true
			if not level_ok:
				action_btn.text = "需镇长 Lv.%d" % req_level
			else:
				action_btn.text = "需 %d 小鱼干" % cost
			_style_locked_cream_button(action_btn)


func _style_unlocked_badge_button(btn: Button) -> void:
	var box: StyleBoxFlat = StorybookUI.make_button_box(
		Color("#DCF2E4"),
		StorybookUI.COL_MINT_DARK,
		3,
		16,
		12.0,
		10.0,
		0
	)
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("hover", box)
	btn.add_theme_stylebox_override("pressed", box)
	btn.add_theme_stylebox_override("disabled", box)
	btn.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	btn.add_theme_color_override("font_disabled_color", StorybookUI.COL_MINT_DARK)


func _style_locked_cream_button(btn: Button) -> void:
	var box: StyleBoxFlat = StorybookUI.make_button_box(
		Color("#EFE3CE"),
		StorybookUI.COL_WOOD,
		4,
		16,
		12.0,
		10.0,
		0
	)
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("hover", box)
	btn.add_theme_stylebox_override("pressed", box)
	btn.add_theme_stylebox_override("disabled", box)
	btn.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	btn.add_theme_color_override("font_disabled_color", StorybookUI.COL_INK_SOFT)


func _on_district_action_pressed(district_id: String, cost: int, req_level: int) -> void:
	if _closing:
		return
	if _unlocked_districts.has(district_id):
		return
	if _mayor_level < req_level:
		return
	if _get_current_coins() < cost:
		return
	var audio: Node = _get_autoload("AudioManager")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", "coin_earn", -1.0, 0.04)
	district_unlock_requested.emit(district_id, cost, req_level)
	_close_popup()


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_close_popup()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_close_popup()


func _close_popup() -> void:
	if _closing:
		return
	_closing = true
	closed.emit()
	queue_free()
