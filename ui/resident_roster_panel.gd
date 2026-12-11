extends Control

## 居民个体档案 & 排班养成面板（竖屏 1080×1920 暖绘本弹窗，v2.2）
## 展示每位动物居民的独立昵称（可改名）、等级、性格特质、体力/心情状态、一键投喂与换班轮换。

signal closed()

const TEXTURE_DIR := "res://assets/textures/species/"
const COLOR_CREAM := StorybookUI.COL_CREAM
const COLOR_INK := StorybookUI.COL_INK
const COLOR_MUTED := StorybookUI.COL_INK_SOFT
const COLOR_BORDER := StorybookUI.COL_WOOD_LIGHT
const COLOR_ACCENT := Color("#D96B43")
const COLOR_ACTIVE_BG := Color("#4D9A6B")
const COLOR_TALENT_BG := Color("#F4D7B0")

const SPECIES_ORDER: Array[String] = [
	"cat_orange",
	"cat_ragdoll",
	"cat_calico",
	"cat_tuxedo",
	"cat_bsh",
	"cat_ash",
]

const WORK_SITES: Array[Dictionary] = [
	{"id": "shop_cat_meal", "name": "鲜食猫饭馆", "short": "猫饭馆"},
	{"id": "shop_grooming", "name": "蓬松洗护屋", "short": "洗护屋"},
	{"id": "shop_grilled_fish", "name": "炙烤小鱼干摊", "short": "小鱼干摊"},
	{"id": "producer_pier", "name": "钓鱼码头", "short": "钓鱼码头"},
]

var _progress_label: Label
var _summary_grid: GridContainer
var _scroll: ScrollContainer
var _cards_vbox: VBoxContainer
var _tex_cache: Dictionary = {}
var _editing_uid: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_content()
	if ResidentManager != null:
		ResidentManager.staff_assignments_changed.connect(_on_roster_data_changed)
		ResidentManager.resident_added.connect(_on_resident_added)
		ResidentManager.resident_instances_changed.connect(_on_roster_data_changed)


func _on_resident_added(_species: SpeciesData) -> void:
	if _editing_uid.is_empty():
		_refresh_content()


func _on_roster_data_changed() -> void:
	# 正在改名输入时不重建卡片，避免打断玩家输入焦点
	if not _editing_uid.is_empty():
		_refresh_header_only()
		return
	_refresh_content()


func _get_species_tex(species_id: String) -> Texture2D:
	if _tex_cache.has(species_id):
		return _tex_cache[species_id] as Texture2D
	var path: String = "%s%s.png" % [TEXTURE_DIR, species_id]
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_tex_cache[species_id] = tex
		return tex
	if PackLoader != null:
		var pack_tex := PackLoader.get_texture(species_id)
		if pack_tex != null:
			_tex_cache[species_id] = pack_tex
			return pack_tex
	_tex_cache[species_id] = null
	return null


func _get_active_work_sites() -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	for s in WORK_SITES:
		sites.append(s)
	if PackLoader != null:
		for b_data in PackLoader.get_unlocked_pack_buildings():
			if b_data.category == "shop" or b_data.category == "producer":
				var short_n: String = b_data.display_name
				if short_n.length() > 5:
					short_n = short_n.substr(0, 5)
				sites.append({"id": b_data.building_id, "name": b_data.display_name, "short": short_n})
	return sites


func _make_box(bg: Color, border: Color, border_w: int = 2, radius: int = 16, pad_h: float = 14.0, pad_v: float = 12.0) -> StyleBoxFlat:
	return StorybookUI.make_panel_box(bg, border, border_w, radius, pad_h, pad_v, 0)


func _make_pill_label(text_str: String, bg: Color, text_col: Color, border_col: Color = Color.TRANSPARENT, font_sz: int = 17) -> Label:
	var lbl := Label.new()
	lbl.text = text_str
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", text_col)
	var bw: int = 0 if border_col.a <= 0.01 else 2
	lbl.add_theme_stylebox_override("normal", _make_box(bg, border_col, bw, 10, 9.0, 3.0))
	return lbl


func _make_meter(label_text: String, val: float, fill_col: Color) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)

	var top_row := HBoxContainer.new()
	box.add_child(top_row)

	var title := Label.new()
	title.text = label_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", COLOR_MUTED)
	top_row.add_child(title)

	var num := Label.new()
	num.text = "%d%%" % int(round(clampf(val, 0.0, 100.0)))
	num.add_theme_font_size_override("font_size", 17)
	num.add_theme_color_override("font_color", COLOR_INK)
	top_row.add_child(num)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = clampf(val, 0.0, 100.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 14.0)

	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color("#E7D6BC")
	bg_sb.border_color = COLOR_BORDER
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(7)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = fill_col
	fill_sb.set_corner_radius_all(6)

	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	box.add_child(bar)
	return box


func _build_ui() -> void:
	# 半透明暖棕遮罩背景（点击空白处关闭）
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 居中竖屏主体弹窗卡片（自动适配刘海安全区与宽屏居中限宽）
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)
	SafeAreaHelper.apply_to_control(margin, 24.0, 86.0, -24.0, -86.0, 960.0)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(COLOR_CREAM, COLOR_INK, 3, 26, 20.0, 18.0, 6))
	margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	card.add_child(root_vbox)

	# 顶部标题行
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 3)
	header.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "居民档案 & 排班养成"
	title_lbl.add_theme_color_override("font_color", COLOR_INK)
	title_lbl.add_theme_font_size_override("font_size", 32)
	title_vbox.add_child(title_lbl)

	_progress_label = Label.new()
	_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress_label.add_theme_color_override("font_color", COLOR_MUTED)
	_progress_label.add_theme_font_size_override("font_size", 20)
	title_vbox.add_child(_progress_label)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(124, 58)
	close_btn.add_theme_font_size_override("font_size", 24)
	StorybookUI.style_cta_button(close_btn, "wood", 14)
	close_btn.pressed.connect(_close_panel)
	header.add_child(close_btn)

	# 当前岗位驻守总览
	var summary_panel := PanelContainer.new()
	summary_panel.add_theme_stylebox_override("panel", _make_box(Color("#F7EBD6"), COLOR_BORDER, 2, 16, 14.0, 10.0))
	root_vbox.add_child(summary_panel)

	var summary_vbox := VBoxContainer.new()
	summary_vbox.add_theme_constant_override("separation", 6)
	summary_panel.add_child(summary_vbox)

	var summary_title := Label.new()
	summary_title.text = "当前店铺驻守加成（等级、特质与体力均实时生效）"
	summary_title.add_theme_color_override("font_color", COLOR_INK)
	summary_title.add_theme_font_size_override("font_size", 19)
	summary_vbox.add_child(summary_title)

	_summary_grid = GridContainer.new()
	_summary_grid.columns = 2
	_summary_grid.add_theme_constant_override("h_separation", 12)
	_summary_grid.add_theme_constant_override("v_separation", 6)
	summary_vbox.add_child(_summary_grid)

	# 可滚动居民列表
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(_scroll)

	_cards_vbox = VBoxContainer.new()
	_cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_vbox.add_theme_constant_override("separation", 14)
	_scroll.add_child(_cards_vbox)


func _refresh_header_only() -> void:
	if _progress_label == null or ResidentManager == null:
		return
	var resident_count: int = ResidentManager.get_resident_count()
	var placed: Array = GameManager.placed_buildings if GameManager != null else []
	var bed_capacity: int = ResidentManager.get_housing_capacity(placed)
	var collected_species: int = ResidentManager.get_collected_species_count()
	var total_species: int = ResidentManager.species_catalog.size()
	var rest_hint: String = " · 民宅回体×2" if ResidentManager.has_housing_rest_bonus(placed) else ""
	_progress_label.text = "已收编 %d 只 · 居民床位 %d / %d · 图鉴 %d/%d%s" % [
		resident_count, resident_count, bed_capacity, collected_species, total_species, rest_hint
	]


func _refresh_content() -> void:
	if _progress_label == null or _summary_grid == null or _cards_vbox == null or ResidentManager == null:
		return

	ResidentManager.ensure_instances_synced()
	var prev_scroll_y: int = _scroll.scroll_vertical if _scroll != null else 0

	_refresh_header_only()

	for child in _summary_grid.get_children():
		child.queue_free()

	var active_sites: Array[Dictionary] = _get_active_work_sites()
	for site in active_sites:
		var bid: String = str(site["id"])
		var bname: String = str(site["short"])
		var assigned_sp: SpeciesData = ResidentManager.get_assigned_species(bid)
		var assigned_inst: ResidentInstance = ResidentManager.get_assigned_instance(bid)
		var mult: float = ResidentManager.get_shop_talent_multiplier(bid)
		var pct: int = int(round((mult - 1.0) * 100.0))

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 19)
		if assigned_sp != null:
			var star: String = "★" if assigned_sp.talent_shop_id == bid else "•"
			var who: String = assigned_inst.nickname if assigned_inst != null else assigned_sp.display_name
			var tired_mark: String = " 💤" if (assigned_inst != null and assigned_inst.is_tired()) else ""
			lbl.text = "%s %s：%s (+%d%%)%s" % [star, bname, who, pct, tired_mark]
			if assigned_inst != null and assigned_inst.is_tired():
				lbl.add_theme_color_override("font_color", COLOR_ACCENT)
			else:
				lbl.add_theme_color_override("font_color", COLOR_ACTIVE_BG if assigned_sp.talent_shop_id == bid else COLOR_INK)
		else:
			lbl.text = "○ %s：空闲 (+0%%)" % bname
			lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_summary_grid.add_child(lbl)

	for child in _cards_vbox.get_children():
		child.queue_free()

	# 1. 已入住居民个体档案卡
	if not ResidentManager.resident_instances.is_empty():
		var sec_lbl := Label.new()
		sec_lbl.text = "已入住居民（共 %d 位 · 可改名、投喂、排班轮换）" % ResidentManager.resident_instances.size()
		sec_lbl.add_theme_font_size_override("font_size", 21)
		sec_lbl.add_theme_color_override("font_color", COLOR_INK)
		_cards_vbox.add_child(sec_lbl)

		for inst in ResidentManager.resident_instances:
			var sp: SpeciesData = ResidentManager.species_catalog.get(inst.species_id) as SpeciesData
			if sp != null:
				_cards_vbox.add_child(_build_resident_instance_card(inst, sp, active_sites))

	# 2. 尚未收编的品种图鉴（保留收集引导）
	var uncollected: Array[SpeciesData] = _get_uncollected_species()
	if not uncollected.is_empty():
		var lock_sec := Label.new()
		lock_sec.text = "尚未收编品种图鉴（街角或洗护屋救助解锁）"
		lock_sec.add_theme_font_size_override("font_size", 21)
		lock_sec.add_theme_color_override("font_color", COLOR_MUTED)
		_cards_vbox.add_child(lock_sec)

		for sp in uncollected:
			_cards_vbox.add_child(_build_uncollected_species_card(sp))

	if _scroll != null and prev_scroll_y > 0:
		_scroll.set_deferred("scroll_vertical", prev_scroll_y)


func _get_uncollected_species() -> Array[SpeciesData]:
	var ordered_ids: Array[String] = []
	for sid in SPECIES_ORDER:
		if ResidentManager.species_catalog.has(sid):
			ordered_ids.append(sid)
	for raw_key in ResidentManager.species_catalog.keys():
		var sid: String = str(raw_key)
		if not (sid in ordered_ids):
			ordered_ids.append(sid)

	var result: Array[SpeciesData] = []
	for sid in ordered_ids:
		if not ResidentManager.has_collected_species(sid):
			var sp: SpeciesData = ResidentManager.species_catalog[sid] as SpeciesData
			if sp != null:
				result.append(sp)
	return result


func _compute_preview_bonus_pct(inst: ResidentInstance, sp: SpeciesData, bid: String) -> int:
	var base_bonus: float = sp.talent_bonus if sp.talent_shop_id == bid else ResidentManager.UNIVERSAL_STAFF_BONUS
	var total_bonus: float = base_bonus + inst.get_level_bonus()
	if inst.trait_id == "trait_social":
		total_bonus += 0.10
	if inst.trait_id == "trait_neat" and bid == "shop_grooming":
		total_bonus += 0.10
	if inst.is_tired():
		total_bonus *= 0.5
	return int(round(total_bonus * 100.0))


func _build_resident_instance_card(inst: ResidentInstance, sp: SpeciesData, active_sites: Array[Dictionary]) -> Control:
	var is_tired: bool = inst.is_tired()
	var is_working: bool = not inst.assigned_building_id.is_empty()

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg_col: Color = Color("#FFF9EE") if is_tired else Color("#FFFDF8")
	var bd_col: Color = COLOR_ACCENT if is_tired else COLOR_BORDER
	card.add_theme_stylebox_override("panel", _make_box(bg_col, bd_col, 2, 18, 14.0, 12.0))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	card.add_child(root)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	root.add_child(top_hbox)

	# 左侧：头像 + 等级/好感徽章
	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 6)
	left_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_hbox.add_child(left_col)

	var avatar_box := PanelContainer.new()
	avatar_box.custom_minimum_size = Vector2(114, 114)
	avatar_box.add_theme_stylebox_override("panel", _make_box(Color("#F9EFE0"), bd_col, 2, 16, 6.0, 6.0))
	left_col.add_child(avatar_box)

	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(98, 98)
	var tex: Texture2D = _get_species_tex(sp.species_id)
	if tex != null:
		portrait.texture = tex
	avatar_box.add_child(portrait)

	var lv_pill := _make_pill_label(
		"Lv.%d · ♥%d" % [inst.level, inst.bond_level],
		Color("#F7DFB2"),
		COLOR_INK,
		StorybookUI.COL_GOLD_DARK,
		16
	)
	lv_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_col.add_child(lv_pill)

	# 右侧：昵称、特质、状态条与喂食/休息操作
	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 7)
	top_hbox.add_child(info_vbox)

	# 第一行：可编辑昵称 + 品种名 + 改名按钮
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	info_vbox.add_child(name_row)

	if _editing_uid == inst.uid:
		var edit := LineEdit.new()
		edit.text = inst.nickname
		edit.max_length = 12
		edit.placeholder_text = "输入新昵称..."
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.custom_minimum_size = Vector2(180, 42)
		edit.add_theme_font_size_override("font_size", 22)
		edit.add_theme_color_override("font_color", COLOR_INK)
		edit.add_theme_stylebox_override("normal", _make_box(Color("#FFFFFF"), COLOR_INK, 2, 10, 10.0, 4.0))
		edit.add_theme_stylebox_override("focus", _make_box(Color("#FFFFFF"), COLOR_ACCENT, 2, 10, 10.0, 4.0))
		edit.text_submitted.connect(_on_rename_submitted.bind(inst.uid))
		name_row.add_child(edit)
		edit.call_deferred("grab_focus")

		var ok_btn := Button.new()
		ok_btn.text = "保存"
		ok_btn.custom_minimum_size = Vector2(74, 42)
		ok_btn.add_theme_font_size_override("font_size", 18)
		StorybookUI.style_cta_button(ok_btn, "mint", 10)
		ok_btn.pressed.connect(_on_rename_confirm_pressed.bind(inst.uid, edit))
		name_row.add_child(ok_btn)

		var cancel_btn := Button.new()
		cancel_btn.text = "取消"
		cancel_btn.custom_minimum_size = Vector2(68, 42)
		cancel_btn.add_theme_font_size_override("font_size", 18)
		StorybookUI.style_cta_button(cancel_btn, "wood", 10)
		cancel_btn.pressed.connect(_on_rename_cancel_pressed)
		name_row.add_child(cancel_btn)
	else:
		var name_lbl := Label.new()
		name_lbl.text = inst.nickname
		name_lbl.add_theme_color_override("font_color", COLOR_INK)
		name_lbl.add_theme_font_size_override("font_size", 26)
		name_row.add_child(name_lbl)

		var species_lbl := Label.new()
		species_lbl.text = "（%s）" % sp.display_name
		species_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		species_lbl.add_theme_font_size_override("font_size", 19)
		species_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(species_lbl)

		var rename_btn := Button.new()
		rename_btn.text = "改名"
		rename_btn.custom_minimum_size = Vector2(74, 38)
		rename_btn.add_theme_font_size_override("font_size", 18)
		StorybookUI.style_cta_button(rename_btn, "cream", 10)
		rename_btn.pressed.connect(_on_start_rename_pressed.bind(inst.uid))
		name_row.add_child(rename_btn)

	# 第二行：性格特质徽章 + 困啦标签 + 当前工作/休息状态
	var badge_row := HFlowContainer.new()
	badge_row.add_theme_constant_override("h_separation", 8)
	badge_row.add_theme_constant_override("v_separation", 4)
	info_vbox.add_child(badge_row)

	var trait_def: Dictionary = ResidentManager.get_trait_def(inst.trait_id)
	var trait_name: String = str(trait_def.get("name", "普通小猫"))
	var trait_col: Color = trait_def.get("color", COLOR_ACCENT) as Color
	badge_row.add_child(_make_pill_label(trait_name, trait_col, Color("#FFF8EC"), Color.TRANSPARENT, 17))

	if is_working:
		var site_name: String = _get_work_site_name(inst.assigned_building_id)
		badge_row.add_child(_make_pill_label("驻守：%s" % site_name, Color("#E3F3E8"), COLOR_ACTIVE_BG, COLOR_ACTIVE_BG, 16))
	else:
		badge_row.add_child(_make_pill_label("街上休息回体中", Color("#F3EBDC"), COLOR_MUTED, COLOR_BORDER, 16))

	if is_tired:
		badge_row.add_child(_make_pill_label("💤 困啦", Color("#FDE2D8"), Color("#B84323"), Color("#D96B43"), 16))

	# 第三行：体力条 & 心情条
	var meters_hbox := HBoxContainer.new()
	meters_hbox.add_theme_constant_override("separation", 14)
	info_vbox.add_child(meters_hbox)

	var stamina_col: Color = StorybookUI.COL_MINT
	if inst.stamina <= ResidentManager.TIRED_STAMINA_THRESHOLD:
		stamina_col = StorybookUI.COL_DANGER
	elif inst.stamina <= 60.0:
		stamina_col = StorybookUI.COL_GOLD
	meters_hbox.add_child(_make_meter("体力", inst.stamina, stamina_col))

	var mood_col: Color = StorybookUI.COL_CORAL if inst.mood < 50.0 else StorybookUI.COL_GOLD
	meters_hbox.add_child(_make_meter("心情", inst.mood, mood_col))

	# 第四行：专长与特质说明 + 经验提示
	var talent_shop_name: String = _get_work_site_name(sp.talent_shop_id)
	var talent_pct: int = int(round(sp.talent_bonus * 100.0))
	var trait_desc: String = str(trait_def.get("desc", ""))
	var exp_txt: String = "已满级" if inst.level >= ResidentInstance.MAX_LEVEL else "升级经验 %d/%d" % [inst.exp, inst.get_exp_to_next_level()]
	var desc_lbl := Label.new()
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.text = "专长：%s +%d%% · %s · %s" % [talent_shop_name, talent_pct, trait_desc, exp_txt]
	desc_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	desc_lbl.add_theme_font_size_override("font_size", 17)
	info_vbox.add_child(desc_lbl)

	# 第五行：快捷养成与换班休息按钮
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	root.add_child(action_row)

	var feed_btn := Button.new()
	feed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_btn.custom_minimum_size = Vector2(0, 48)
	feed_btn.text = "🐟 投喂鲜鱼 (-1鱼)"
	feed_btn.add_theme_font_size_override("font_size", 19)
	StorybookUI.style_cta_button(feed_btn, "gold", 12)
	feed_btn.pressed.connect(_on_feed_button_pressed.bind(inst.uid))
	action_row.add_child(feed_btn)

	if is_working:
		var rest_btn := Button.new()
		rest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rest_btn.custom_minimum_size = Vector2(0, 48)
		rest_btn.text = "💤 换班休息" if is_tired else "换班休息"
		rest_btn.add_theme_font_size_override("font_size", 19)
		StorybookUI.style_cta_button(rest_btn, "coral" if is_tired else "wood", 12)
		rest_btn.pressed.connect(_on_rest_button_pressed.bind(inst.uid, inst.nickname))
		action_row.add_child(rest_btn)

	# 第六行：4 大工作点派驻网格
	var btn_grid := GridContainer.new()
	btn_grid.columns = 2
	btn_grid.add_theme_constant_override("h_separation", 10)
	btn_grid.add_theme_constant_override("v_separation", 8)
	root.add_child(btn_grid)

	for site in active_sites:
		var bid: String = str(site["id"])
		var short_name: String = str(site["short"])
		var is_match: bool = sp.talent_shop_id == bid
		var is_assigned_here: bool = inst.assigned_building_id == bid
		var bonus_pct: int = _compute_preview_bonus_pct(inst, sp, bid)

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 48)
		btn.add_theme_font_size_override("font_size", 19)

		if is_assigned_here:
			btn.text = "✓ %s +%d%%" % [short_name, bonus_pct]
			btn.add_theme_color_override("font_color", Color("#FFF8EC"))
			btn.add_theme_stylebox_override("normal", _make_box(COLOR_ACTIVE_BG, Color("#33724C"), 2, 12, 8.0, 6.0))
			btn.add_theme_stylebox_override("hover", _make_box(Color("#438C60"), Color("#33724C"), 2, 12, 8.0, 6.0))
			btn.add_theme_stylebox_override("pressed", _make_box(Color("#387851"), Color("#33724C"), 2, 12, 8.0, 6.0))
		elif is_match:
			btn.text = "★ %s +%d%%" % [short_name, bonus_pct]
			btn.add_theme_color_override("font_color", COLOR_INK)
			btn.add_theme_stylebox_override("normal", _make_box(COLOR_TALENT_BG, COLOR_ACCENT, 2, 12, 8.0, 6.0))
			btn.add_theme_stylebox_override("hover", _make_box(Color("#EFC896"), COLOR_ACCENT, 2, 12, 8.0, 6.0))
			btn.add_theme_stylebox_override("pressed", _make_box(Color("#E6B87E"), COLOR_ACCENT, 2, 12, 8.0, 6.0))
		else:
			btn.text = "%s +%d%%" % [short_name, bonus_pct]
			btn.add_theme_color_override("font_color", COLOR_INK)
			btn.add_theme_stylebox_override("normal", _make_box(Color("#F6ECDC"), COLOR_BORDER, 2, 12, 8.0, 6.0))
			btn.add_theme_stylebox_override("hover", _make_box(Color("#EFE0C8"), COLOR_BORDER, 2, 12, 8.0, 6.0))
			btn.add_theme_stylebox_override("pressed", _make_box(Color("#E5D0B1"), COLOR_BORDER, 2, 12, 8.0, 6.0))

		btn.pressed.connect(_on_assign_instance_pressed.bind(bid, inst.uid, short_name, inst.nickname, bonus_pct, is_assigned_here))
		btn_grid.add_child(btn)

	return card


func _build_uncollected_species_card(sp: SpeciesData) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bd_col: Color = Color("#D5C4AC")
	card.add_theme_stylebox_override("panel", _make_box(Color("#EFE5D4"), bd_col, 2, 16, 14.0, 10.0))

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	card.add_child(hbox)

	var avatar_box := PanelContainer.new()
	avatar_box.custom_minimum_size = Vector2(92, 92)
	avatar_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_box.add_theme_stylebox_override("panel", _make_box(Color("#DFD3C1"), bd_col, 2, 14, 6.0, 6.0))
	hbox.add_child(avatar_box)

	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(78, 78)
	var tex: Texture2D = _get_species_tex(sp.species_id)
	if tex != null:
		portrait.texture = tex
	portrait.modulate = Color(0.18, 0.14, 0.11, 0.72)
	avatar_box.add_child(portrait)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	info_vbox.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = sp.display_name
	name_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	name_lbl.add_theme_font_size_override("font_size", 24)
	name_row.add_child(name_lbl)

	var status_lbl := Label.new()
	status_lbl.text = "未救助"
	status_lbl.add_theme_font_size_override("font_size", 18)
	status_lbl.add_theme_color_override("font_color", COLOR_ACCENT)
	name_row.add_child(status_lbl)

	var talent_shop_name: String = _get_work_site_name(sp.talent_shop_id)
	var talent_pct: int = int(round(sp.talent_bonus * 100.0))
	var talent_lbl := Label.new()
	talent_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	talent_lbl.text = "天赋专长：%s +%d%% · 在街角点击流浪小动物或前往洗护屋救助~" % [talent_shop_name, talent_pct]
	talent_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	talent_lbl.add_theme_font_size_override("font_size", 18)
	info_vbox.add_child(talent_lbl)

	return card


func _on_start_rename_pressed(uid: String) -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	_editing_uid = uid
	_refresh_content()


func _on_rename_cancel_pressed() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	_editing_uid = ""
	_refresh_content()


func _on_rename_confirm_pressed(uid: String, edit: LineEdit) -> void:
	_apply_rename(uid, edit.text if edit != null else "")


func _on_rename_submitted(new_text: String, uid: String) -> void:
	_apply_rename(uid, new_text)


func _apply_rename(uid: String, new_text: String) -> void:
	var ok: bool = ResidentManager.rename_resident(uid, new_text)
	_editing_uid = ""
	if ok:
		if AudioManager != null:
			AudioManager.play_sfx("cat_happy", -2.0, 0.05)
		if GameManager != null:
			GameManager.show_toast("已改名为「%s」~" % new_text.strip_edges())
	else:
		if AudioManager != null:
			AudioManager.play_sfx("ui_click")
		if GameManager != null:
			GameManager.show_toast("昵称不能为空哦~")
	_refresh_content()


func _on_feed_button_pressed(uid: String) -> void:
	var res: Dictionary = ResidentManager.feed_resident(uid, 1)
	if bool(res.get("ok", false)):
		if AudioManager != null:
			AudioManager.play_sfx("cat_happy", -1.0, 0.08)
	else:
		if AudioManager != null:
			AudioManager.play_sfx("ui_click")
	if GameManager != null:
		GameManager.show_toast(str(res.get("message", "")))


func _on_rest_button_pressed(uid: String, cat_name: String) -> void:
	if ResidentManager.unassign_instance(uid):
		if AudioManager != null:
			AudioManager.play_sfx("ui_click")
		if GameManager != null:
			GameManager.show_toast("「%s」已换班下岗，正在街上晒太阳恢复体力~" % cat_name)


func _on_assign_instance_pressed(bid: String, uid: String, site_name: String, cat_name: String, bonus_pct: int, is_currently_here: bool) -> void:
	if is_currently_here:
		if AudioManager != null:
			AudioManager.play_sfx("ui_click")
		ResidentManager.unassign_instance(uid)
		if GameManager != null:
			GameManager.show_toast("「%s」已从%s换班休息~" % [cat_name, site_name])
	else:
		if ResidentManager.assign_instance(bid, uid):
			if AudioManager != null:
				AudioManager.play_sfx("cat_happy", -1.5, 0.06)
			if GameManager != null:
				GameManager.show_toast("已派驻「%s」到%s打工（收益 +%d%%）！" % [cat_name, site_name, bonus_pct])


func _get_work_site_name(building_id: String) -> String:
	var active_sites: Array[Dictionary] = _get_active_work_sites()
	for site in active_sites:
		if str(site["id"]) == building_id:
			return str(site["name"])
	if GameManager != null and GameManager.building_catalog.has(building_id):
		var b_data: BuildingData = GameManager.building_catalog[building_id] as BuildingData
		if b_data != null:
			return b_data.display_name
	return building_id


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_close_panel()


func _close_panel() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
