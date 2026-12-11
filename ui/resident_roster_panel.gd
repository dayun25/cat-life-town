extends Control

## 猫咪图鉴 & 派驻打工面板（竖屏 1080×1920 暖绘本弹窗）
## 展示全部 6 种猫咪收集状态、天赋加成，并支持一键派驻至 4 大工作点。

signal closed()

const TEXTURE_DIR := "res://assets/textures/species/"
const COLOR_CREAM := Color("#FFF8EC")
const COLOR_INK := Color("#4A3525")
const COLOR_MUTED := Color("#7A624E")
const COLOR_BORDER := Color("#E7C8A0")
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
var _cards_vbox: VBoxContainer
var _tex_cache: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_content()
	ResidentManager.staff_assignments_changed.connect(_refresh_content)
	ResidentManager.resident_added.connect(_on_resident_added)


func _on_resident_added(_species: SpeciesData) -> void:
	_refresh_content()


func _get_species_tex(species_id: String) -> Texture2D:
	if _tex_cache.has(species_id):
		return _tex_cache[species_id] as Texture2D
	var path: String = "%s%s.png" % [TEXTURE_DIR, species_id]
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_tex_cache[species_id] = tex
		return tex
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
	for b_data in PackLoader.get_unlocked_pack_buildings():
		if b_data.category == "shop" or b_data.category == "producer":
			var short_n: String = b_data.display_name
			if short_n.length() > 5:
				short_n = short_n.substr(0, 5)
			sites.append({"id": b_data.building_id, "name": b_data.display_name, "short": short_n})
	return sites


func _make_box(bg: Color, border: Color, border_w: int = 2, radius: int = 16, pad_h: float = 14.0, pad_v: float = 12.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _build_ui() -> void:
	# 半透明暖棕遮罩背景（点击空白处关闭）
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 居中竖屏主体弹窗卡片
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 120)
	margin.add_theme_constant_override("margin_bottom", 120)
	add_child(margin)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", _make_box(COLOR_CREAM, COLOR_BORDER, 4, 26, 22.0, 20.0))
	margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14)
	card.add_child(root_vbox)

	# 顶部标题行
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 2)
	header.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "猫咪图鉴 & 派驻打工"
	title_lbl.add_theme_color_override("font_color", COLOR_INK)
	title_lbl.add_theme_font_size_override("font_size", 34)
	title_vbox.add_child(title_lbl)

	_progress_label = Label.new()
	_progress_label.add_theme_color_override("font_color", COLOR_MUTED)
	_progress_label.add_theme_font_size_override("font_size", 21)
	title_vbox.add_child(_progress_label)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(130, 62)
	close_btn.add_theme_font_size_override("font_size", 25)
	close_btn.add_theme_color_override("font_color", COLOR_INK)
	close_btn.add_theme_stylebox_override("normal", _make_box(Color("#F3DFC1"), COLOR_INK, 2, 14, 12.0, 8.0))
	close_btn.add_theme_stylebox_override("hover", _make_box(Color("#EDD1A8"), COLOR_INK, 2, 14, 12.0, 8.0))
	close_btn.add_theme_stylebox_override("pressed", _make_box(Color("#E2BC8A"), COLOR_INK, 2, 14, 12.0, 8.0))
	close_btn.pressed.connect(_close_panel)
	header.add_child(close_btn)

	# 当前 4 大岗位驻守总览
	var summary_panel := PanelContainer.new()
	summary_panel.add_theme_stylebox_override("panel", _make_box(Color("#F7EBD6"), COLOR_BORDER, 2, 16, 14.0, 10.0))
	root_vbox.add_child(summary_panel)

	var summary_vbox := VBoxContainer.new()
	summary_vbox.add_theme_constant_override("separation", 8)
	summary_panel.add_child(summary_vbox)

	var summary_title := Label.new()
	summary_title.text = "当前店铺驻守加成（挂机与离线均生效）"
	summary_title.add_theme_color_override("font_color", COLOR_INK)
	summary_title.add_theme_font_size_override("font_size", 21)
	summary_vbox.add_child(summary_title)

	_summary_grid = GridContainer.new()
	_summary_grid.columns = 2
	_summary_grid.add_theme_constant_override("h_separation", 12)
	_summary_grid.add_theme_constant_override("v_separation", 6)
	summary_vbox.add_child(_summary_grid)

	# 可滚动猫咪图鉴列表
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_cards_vbox = VBoxContainer.new()
	_cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_vbox.add_theme_constant_override("separation", 14)
	scroll.add_child(_cards_vbox)


func _refresh_content() -> void:
	if _progress_label == null or _summary_grid == null or _cards_vbox == null:
		return

	var total_species: int = ResidentManager.species_catalog.size()
	var collected_species: int = ResidentManager.get_collected_species_count()
	_progress_label.text = "已收集品种：%d / %d  |  小镇猫咪总数：%d 只" % [
		collected_species, total_species, ResidentManager.residents.size()
	]

	for child in _summary_grid.get_children():
		child.queue_free()

	var active_sites: Array[Dictionary] = _get_active_work_sites()
	for site in active_sites:
		var bid: String = str(site["id"])
		var bname: String = str(site["short"])
		var assigned: SpeciesData = ResidentManager.get_assigned_species(bid)
		var mult: float = ResidentManager.get_shop_talent_multiplier(bid)
		var pct: int = int(round((mult - 1.0) * 100.0))

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 20)
		if assigned != null:
			var star: String = "★" if assigned.talent_shop_id == bid else "•"
			lbl.text = "%s %s：%s (+%d%%)" % [star, bname, assigned.display_name, pct]
			lbl.add_theme_color_override("font_color", COLOR_ACTIVE_BG if assigned.talent_shop_id == bid else COLOR_INK)
		else:
			lbl.text = "○ %s：空闲 (+0%%)" % bname
			lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_summary_grid.add_child(lbl)

	for child in _cards_vbox.get_children():
		child.queue_free()

	var ordered_ids: Array[String] = []
	for sid in SPECIES_ORDER:
		if ResidentManager.species_catalog.has(sid):
			ordered_ids.append(sid)
	for raw_key in ResidentManager.species_catalog.keys():
		var sid: String = str(raw_key)
		if not (sid in ordered_ids):
			ordered_ids.append(sid)

	for sid in ordered_ids:
		var sp: SpeciesData = ResidentManager.species_catalog[sid] as SpeciesData
		if sp != null:
			_cards_vbox.add_child(_build_species_card(sp))


func _build_species_card(sp: SpeciesData) -> Control:
	var unlocked: bool = ResidentManager.has_collected_species(sp.species_id)
	var count: int = ResidentManager.get_species_count(sp.species_id)
	var assigned_bid: String = ResidentManager.get_assigned_building_for_species(sp.species_id)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg_col: Color = Color("#FFFDF8") if unlocked else Color("#EFE5D4")
	var bd_col: Color = COLOR_BORDER if unlocked else Color("#D5C4AC")
	card.add_theme_stylebox_override("panel", _make_box(bg_col, bd_col, 2, 18, 16.0, 14.0))

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	card.add_child(hbox)

	# 左侧猫咪头像框（未收集显示深棕剪影）
	var avatar_box := PanelContainer.new()
	avatar_box.custom_minimum_size = Vector2(126, 126)
	avatar_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var av_bg: Color = Color("#F9EFE0") if unlocked else Color("#DFD3C1")
	avatar_box.add_theme_stylebox_override("panel", _make_box(av_bg, bd_col, 2, 16, 8.0, 8.0))
	hbox.add_child(avatar_box)

	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(106, 106)
	var tex: Texture2D = _get_species_tex(sp.species_id)
	if tex != null:
		portrait.texture = tex
	portrait.modulate = Color.WHITE if unlocked else Color(0.18, 0.14, 0.11, 0.72)
	avatar_box.add_child(portrait)

	# 右侧信息与派驻按钮
	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 8)
	hbox.add_child(info_vbox)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	info_vbox.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = sp.display_name
	name_lbl.add_theme_color_override("font_color", COLOR_INK if unlocked else COLOR_MUTED)
	name_lbl.add_theme_font_size_override("font_size", 28)
	name_row.add_child(name_lbl)

	var status_lbl := Label.new()
	status_lbl.add_theme_font_size_override("font_size", 20)
	if unlocked:
		status_lbl.text = "已入住 ×%d" % count
		status_lbl.add_theme_color_override("font_color", COLOR_ACTIVE_BG)
	else:
		status_lbl.text = "未救助"
		status_lbl.add_theme_color_override("font_color", COLOR_ACCENT)
	name_row.add_child(status_lbl)

	# 天赋说明
	var talent_shop_name: String = _get_work_site_name(sp.talent_shop_id)
	var talent_pct: int = int(round(sp.talent_bonus * 100.0))
	var talent_lbl := Label.new()
	talent_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	talent_lbl.text = "天赋专长：%s 收益 +%d%%（派驻其他店 +5%%）" % [talent_shop_name, talent_pct]
	talent_lbl.add_theme_color_override("font_color", COLOR_ACCENT if unlocked else COLOR_MUTED)
	talent_lbl.add_theme_font_size_override("font_size", 20)
	info_vbox.add_child(talent_lbl)

	if unlocked:
		var btn_grid := GridContainer.new()
		btn_grid.columns = 2
		btn_grid.add_theme_constant_override("h_separation", 10)
		btn_grid.add_theme_constant_override("v_separation", 8)
		info_vbox.add_child(btn_grid)

		var active_sites: Array[Dictionary] = _get_active_work_sites()
		for site in active_sites:
			var bid: String = str(site["id"])
			var short_name: String = str(site["short"])
			var is_match: bool = sp.talent_shop_id == bid
			var is_assigned_here: bool = assigned_bid == bid
			var bonus_pct: int = talent_pct if is_match else 5

			var btn := Button.new()
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 52)
			btn.add_theme_font_size_override("font_size", 20)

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

			btn.pressed.connect(_on_assign_button_pressed.bind(bid, sp.species_id, short_name, sp.display_name, bonus_pct, is_assigned_here))
			btn_grid.add_child(btn)
	else:
		var lock_lbl := Label.new()
		lock_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lock_lbl.text = "在街角点击脏兮兮的流浪猫，或前往蓬松洗护屋救助解锁~"
		lock_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		lock_lbl.add_theme_font_size_override("font_size", 19)
		info_vbox.add_child(lock_lbl)

	return card


func _on_assign_button_pressed(bid: String, sid: String, site_name: String, cat_name: String, bonus_pct: int, is_currently_here: bool) -> void:
	if is_currently_here:
		AudioManager.play_sfx("ui_click")
		ResidentManager.unassign_staff(bid)
		GameManager.show_toast("「%s」已从%s下班休息~" % [cat_name, site_name])
	else:
		if ResidentManager.assign_staff(bid, sid):
			AudioManager.play_sfx("cat_happy", -1.5, 0.06)
			GameManager.show_toast("已派驻「%s」到%s打工（收益 +%d%%）！" % [cat_name, site_name, bonus_pct])


func _get_work_site_name(building_id: String) -> String:
	var active_sites: Array[Dictionary] = _get_active_work_sites()
	for site in active_sites:
		if str(site["id"]) == building_id:
			return str(site["name"])
	if GameManager.building_catalog.has(building_id):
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
	AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
