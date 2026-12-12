extends Control

## 「小镇每日经营日报」竖屏 9:16 暖绘本弹窗
## 展示第 N 天收支概览（含满仓溢出提示）、较前日涨跌徽章、明星店铺聚焦、明日天气预报与备货小贴士。
## 生产包隐藏调试切时段入口（仅 OS.is_debug_build() 可见），正文支持 ScrollContainer 防短屏裁切。

signal closed()

const COLOR_FISH_TEXT := Color("#1E6382")
const COLOR_GOLD_TEXT := Color("#8F5208")
const COLOR_UP_BG := Color("#D8F1E2")
const COLOR_UP_TEXT := Color("#1F5A37")
const COLOR_DOWN_BG := Color("#FBE0D6")
const COLOR_DOWN_TEXT := Color("#9E3416")
const COLOR_FIRST_BG := Color("#F9E4B4")

var _summary: Dictionary = {}
var _built: bool = false
var _closing: bool = false

var _card: PanelContainer
var _eyebrow_label: Label
var _title_label: Label
var _subtitle_label: Label
var _trend_badge_panel: PanelContainer
var _trend_badge_label: Label
var _coins_value_label: Label
var _fish_value_label: Label
var _overflow_note_label: Label
var _star_eyebrow_label: Label
var _star_shop_icon: TextureRect
var _star_shop_name_label: Label
var _star_shop_note_label: Label
var _forecast_card: PanelContainer
var _forecast_weather_badge: PanelContainer
var _forecast_weather_label: Label
var _forecast_tip_label: Label
var _cta_btn: Button
var _preview_btn: Button


func setup(summary: Dictionary) -> void:
	_summary = summary.duplicate(true)
	if _built:
		_apply_summary()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_apply_summary()
	_play_enter_animation()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closing and StorybookUI.is_topmost_overlay(self):
		_close_panel(false)


func _unhandled_input(event: InputEvent) -> void:
	if _closing or not StorybookUI.is_topmost_overlay(self):
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_close_panel(false)


func _build_ui() -> void:
	# 暖棕半透明背景遮罩（点击空白处可关闭，阻止穿透）
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.56)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 安全区限宽容器（适配 405×900 / 540×960 / 1080×1920 及短屏窗口，无裁切）
	var safe_margin := MarginContainer.new()
	safe_margin.name = "SafeMargin"
	safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(safe_margin)
	SafeAreaHelper.apply_to_control(safe_margin, 24.0, 64.0, -24.0, -64.0, 900.0, 1260.0)

	_card = PanelContainer.new()
	_card.name = "LedgerCard"
	_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 28, 22.0, 20.0, 8)
	)
	safe_margin.add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 14)
	_card.add_child(root_vbox)

	# 1. 顶部账本报头（带右上角关闭按钮）
	var header_box := PanelContainer.new()
	header_box.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#F6E3BE"), StorybookUI.COL_WOOD, 2, 20, 16.0, 12.0, 2)
	)
	root_vbox.add_child(header_box)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_box.add_child(header_row)

	var header_vbox := VBoxContainer.new()
	header_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_vbox.add_theme_constant_override("separation", 4)
	header_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_child(header_vbox)

	_eyebrow_label = Label.new()
	_eyebrow_label.text = "★ 小镇每日经营日报 ★"
	_eyebrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_eyebrow_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_eyebrow_label.add_theme_font_size_override("font_size", 22)
	header_vbox.add_child(_eyebrow_label)

	_title_label = Label.new()
	_title_label.text = "第 1 天 · 经营账本"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_title_label.add_theme_font_size_override("font_size", 36)
	header_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.text = "今日小镇暖意融融，小猫们都认真看店啦~"
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_subtitle_label.add_theme_font_size_override("font_size", 22)
	header_vbox.add_child(_subtitle_label)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(76.0, 76.0)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close_btn.add_theme_font_size_override("font_size", 26)
	StorybookUI.style_cta_button(close_btn, "cream", 14)
	close_btn.pressed.connect(func() -> void: _close_panel(false))
	header_row.add_child(close_btn)

	# 2. 正文滚动区（确保短屏也能滚动查看全部内容）
	var scroll := ScrollContainer.new()
	scroll.name = "LedgerScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	var body_vbox := VBoxContainer.new()
	body_vbox.name = "LedgerBodyVBox"
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 16)
	scroll.add_child(body_vbox)

	# 2a. 收支概览卡片（含较前日涨跌徽章与满仓溢出说明）
	var rev_card := PanelContainer.new()
	rev_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD_LIGHT, 2, 20, 18.0, 14.0, 2)
	)
	body_vbox.add_child(rev_card)

	var rev_vbox := VBoxContainer.new()
	rev_vbox.add_theme_constant_override("separation", 12)
	rev_card.add_child(rev_vbox)

	var rev_top := HBoxContainer.new()
	rev_top.add_theme_constant_override("separation", 10)
	rev_vbox.add_child(rev_top)

	var rev_heading := Label.new()
	rev_heading.text = "收支概览"
	rev_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rev_heading.add_theme_color_override("font_color", StorybookUI.COL_INK)
	rev_heading.add_theme_font_size_override("font_size", 24)
	rev_top.add_child(rev_heading)

	_trend_badge_panel = PanelContainer.new()
	_trend_badge_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(COLOR_FIRST_BG, StorybookUI.COL_INK, 2, 14, 12.0, 4.0, 0)
	)
	rev_top.add_child(_trend_badge_panel)

	_trend_badge_label = Label.new()
	_trend_badge_label.text = "首日开张"
	_trend_badge_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_trend_badge_label.add_theme_font_size_override("font_size", 22)
	_trend_badge_panel.add_child(_trend_badge_label)

	var metrics_row := HBoxContainer.new()
	metrics_row.add_theme_constant_override("separation", 12)
	rev_vbox.add_child(metrics_row)

	_coins_value_label = _build_metric_tile(
		metrics_row,
		"res://assets/textures/ui/icon_coin_fish.png",
		"小鱼干收入",
		Color("#FFF1CF"),
		COLOR_GOLD_TEXT
	)
	_fish_value_label = _build_metric_tile(
		metrics_row,
		"res://assets/textures/ui/icon_fresh_fish.png",
		"鲜鱼实际入库",
		Color("#E6F5FA"),
		COLOR_FISH_TEXT
	)

	_overflow_note_label = Label.new()
	_overflow_note_label.visible = false
	_overflow_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overflow_note_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)
	_overflow_note_label.add_theme_font_size_override("font_size", 22)
	rev_vbox.add_child(_overflow_note_label)

	# 2b. 明星店铺聚焦卡片
	var star_card := PanelContainer.new()
	star_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF5DF"), StorybookUI.COL_GOLD, 2, 20, 16.0, 14.0, 2)
	)
	body_vbox.add_child(star_card)

	var star_hbox := HBoxContainer.new()
	star_hbox.add_theme_constant_override("separation", 14)
	star_card.add_child(star_hbox)

	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(88.0, 88.0)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_frame.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF7"), StorybookUI.COL_WOOD, 2, 18, 6.0, 6.0, 0)
	)
	star_hbox.add_child(icon_frame)

	_star_shop_icon = TextureRect.new()
	_star_shop_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_star_shop_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_star_shop_icon.custom_minimum_size = Vector2(72.0, 72.0)
	icon_frame.add_child(_star_shop_icon)

	var star_info := VBoxContainer.new()
	star_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	star_info.alignment = BoxContainer.ALIGNMENT_CENTER
	star_info.add_theme_constant_override("separation", 4)
	star_hbox.add_child(star_info)

	_star_eyebrow_label = Label.new()
	_star_eyebrow_label.text = "★ 明星店铺聚焦"
	_star_eyebrow_label.add_theme_color_override("font_color", COLOR_GOLD_TEXT)
	_star_eyebrow_label.add_theme_font_size_override("font_size", 22)
	star_info.add_child(_star_eyebrow_label)

	_star_shop_name_label = Label.new()
	_star_shop_name_label.text = "暂无营业记录"
	_star_shop_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_star_shop_name_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_star_shop_name_label.add_theme_font_size_override("font_size", 30)
	star_info.add_child(_star_shop_name_label)

	_star_shop_note_label = Label.new()
	_star_shop_note_label.text = "派驻天赋小猫可大幅提高店铺营业额~"
	_star_shop_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_star_shop_note_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_star_shop_note_label.add_theme_font_size_override("font_size", 22)
	star_info.add_child(_star_shop_note_label)

	# 2c. 明日天气预报与备货提示
	_forecast_card = PanelContainer.new()
	_forecast_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF6DB"), StorybookUI.COL_WOOD_LIGHT, 2, 20, 18.0, 14.0, 2)
	)
	body_vbox.add_child(_forecast_card)

	var fc_vbox := VBoxContainer.new()
	fc_vbox.add_theme_constant_override("separation", 10)
	_forecast_card.add_child(fc_vbox)

	var fc_top := HBoxContainer.new()
	fc_top.add_theme_constant_override("separation", 10)
	fc_vbox.add_child(fc_top)

	var fc_heading := Label.new()
	fc_heading.text = "明日天气预告"
	fc_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fc_heading.add_theme_color_override("font_color", StorybookUI.COL_INK)
	fc_heading.add_theme_font_size_override("font_size", 23)
	fc_top.add_child(fc_heading)

	_forecast_weather_badge = PanelContainer.new()
	_forecast_weather_badge.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF8"), StorybookUI.COL_INK, 2, 14, 12.0, 4.0, 0)
	)
	fc_top.add_child(_forecast_weather_badge)

	_forecast_weather_label = Label.new()
	_forecast_weather_label.text = "☀ 晴朗暖阳"
	_forecast_weather_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_forecast_weather_label.add_theme_font_size_override("font_size", 20)
	_forecast_weather_badge.add_child(_forecast_weather_label)

	_forecast_tip_label = Label.new()
	_forecast_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_forecast_tip_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_forecast_tip_label.add_theme_font_size_override("font_size", 22)
	fc_vbox.add_child(_forecast_tip_label)

	# 3. 底部固定按钮行（P1-10：切时段调试按钮仅在 OS.is_debug_build() 时可见）
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(btn_row)

	if OS.is_debug_build():
		_preview_btn = Button.new()
		_preview_btn.name = "DebugAdvancePhaseButton"
		_preview_btn.text = "调试：下一时段"
		_preview_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_preview_btn.custom_minimum_size = Vector2(180.0, 82.0)
		_preview_btn.add_theme_font_size_override("font_size", 24)
		StorybookUI.style_cta_button(_preview_btn, "wood", 18)
		_preview_btn.pressed.connect(_on_preview_phase_pressed)
		btn_row.add_child(_preview_btn)

	_cta_btn = Button.new()
	_cta_btn.name = "ConfirmLedgerButton"
	_cta_btn.text = "迎接新的一天！"
	_cta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cta_btn.custom_minimum_size = Vector2(200.0, 84.0)
	_cta_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_cta_btn, "coral", 18)
	_cta_btn.pressed.connect(_on_cta_pressed)
	btn_row.add_child(_cta_btn)


func _build_metric_tile(
	parent_row: HBoxContainer,
	icon_path: String,
	caption: String,
	bg_color: Color,
	value_color: Color
) -> Label:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(bg_color, StorybookUI.COL_WOOD, 2, 16, 12.0, 10.0, 0)
	)
	parent_row.add_child(tile)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	tile.add_child(row)

	var icon_tex: Texture2D = StorybookUI.load_icon(icon_path, 38)
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(38.0, 38.0)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon_rect)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)

	var cap_lbl := Label.new()
	cap_lbl.text = caption
	cap_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	cap_lbl.add_theme_font_size_override("font_size", 21)
	col.add_child(cap_lbl)

	var val_lbl := Label.new()
	val_lbl.text = "+0"
	val_lbl.add_theme_color_override("font_color", value_color)
	val_lbl.add_theme_font_size_override("font_size", 32)
	col.add_child(val_lbl)

	return val_lbl


func _apply_summary() -> void:
	var data: Dictionary = _summary
	if data.is_empty() and TimeWeatherManager != null:
		data = TimeWeatherManager.last_ledger if not TimeWeatherManager.last_ledger.is_empty() else TimeWeatherManager.get_live_ledger_summary()

	var day_num: int = maxi(1, int(data.get("day", 1)))
	var coins: int = maxi(0, int(data.get("coins", 0)))
	var fish: int = maxi(0, int(data.get("fish", 0)))
	var overflow_fish: int = maxi(0, int(data.get("overflow_fish", 0)))
	var prev_coins: int = maxi(0, int(data.get("prev_coins", 0)))
	var star_shop_id: String = str(data.get("star_shop_id", ""))
	var star_shop_name: String = str(data.get("star_shop_name", ""))
	if star_shop_name == "":
		star_shop_name = "暂无营业记录"
	var tomorrow_weather: String = str(data.get("tomorrow_weather", TimeWeatherManager.tomorrow_weather if TimeWeatherManager != null else "sunny"))
	var tomorrow_tip: String = str(data.get("tomorrow_tip", ""))
	if tomorrow_tip == "" and TimeWeatherManager != null:
		tomorrow_tip = TimeWeatherManager.get_tomorrow_tip(tomorrow_weather)
	var is_live: bool = bool(data.get("is_live_preview", false))
	var mvp_name: String = str(data.get("mvp_species_name", ""))

	# 标题与副标题
	if is_live:
		_eyebrow_label.text = "★ 小镇实时经营速报 ★"
		_title_label.text = "第 %d 天 · 营业进行中" % day_num
		var buff_hint: String = TimeWeatherManager.get_active_buff_hint() if TimeWeatherManager != null else ""
		_subtitle_label.text = "当前加成：%s" % buff_hint if buff_hint != "" else "当日结束后将自动归档正式日报~"
		_cta_btn.text = "返回小镇"
	else:
		_eyebrow_label.text = "★ 小镇每日经营日报 ★"
		_title_label.text = "第 %d 天 · 经营结算" % day_num
		_subtitle_label.text = "辛苦啦镇长喵！来看看昨天小镇的收获与明日预报吧~"
		_cta_btn.text = "迎接新的一天！"

	# 收入数值与满仓溢出提示
	_coins_value_label.text = "+%d" % coins
	_fish_value_label.text = "+%d" % fish
	_overflow_note_label.visible = overflow_fish > 0
	if overflow_fish > 0:
		_overflow_note_label.text = "⚠ 鲜鱼仓库已满：实际入库 +%d，另有 %d 条满仓溢出未入库。" % [fish, overflow_fish]

	# 涨跌徽章（较前日对比或首日开张）
	_update_trend_badge(day_num, coins, prev_coins)

	# 明星店铺
	_star_eyebrow_label.text = "★ 今日领先店铺" if is_live else "★ 昨日明星店铺"
	_star_shop_name_label.text = star_shop_name
	_star_shop_icon.texture = _resolve_shop_icon(star_shop_id)
	if star_shop_id == "":
		_star_shop_note_label.text = "快点击店铺亲自营业或派驻小猫，点亮明日明星榜！"
	elif mvp_name != "":
		_star_shop_note_label.text = "人气最旺！MVP 店员「%s」助力小鱼干滚滚来~" % mvp_name
	else:
		_star_shop_note_label.text = "今日最受欢迎的小店，派驻天赋小猫收益更上一层楼！"

	# 明日天气预报
	var w_icon: String = TimeWeatherManager.get_weather_icon(tomorrow_weather) if TimeWeatherManager != null else "☀"
	var w_name: String = str(data.get("tomorrow_weather_name", ""))
	if w_name == "":
		w_name = TimeWeatherManager.get_weather_display_name(tomorrow_weather) if TimeWeatherManager != null else "晴朗暖阳"
	_forecast_weather_label.text = "%s %s" % [w_icon, w_name]
	_forecast_tip_label.text = tomorrow_tip

	var fc_bg: Color = Color("#FFF6DB")
	match tomorrow_weather:
		"rainy":
			fc_bg = Color("#E8F3FA")
		"sakura":
			fc_bg = Color("#FDEEF3")
	_forecast_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(fc_bg, StorybookUI.COL_WOOD_LIGHT, 2, 20, 18.0, 14.0, 2)
	)


func _update_trend_badge(day_num: int, coins: int, prev_coins: int) -> void:
	var badge_bg: Color = COLOR_FIRST_BG
	var badge_col: Color = StorybookUI.COL_INK
	var badge_text: String = "首日开张"

	if day_num <= 1:
		badge_text = "★ 首日开张"
		badge_bg = COLOR_FIRST_BG
		badge_col = StorybookUI.COL_INK
	elif prev_coins <= 0:
		if coins > 0:
			badge_text = "稳步起航 ▲"
			badge_bg = COLOR_UP_BG
			badge_col = COLOR_UP_TEXT
		else:
			badge_text = "休整蓄力"
			badge_bg = StorybookUI.COL_CREAM_DARK
			badge_col = StorybookUI.COL_INK_SOFT
	else:
		var pct: int = int(round((float(coins - prev_coins) / float(prev_coins)) * 100.0))
		if pct > 0:
			badge_text = "+%d%% ▲" % pct
			badge_bg = COLOR_UP_BG
			badge_col = COLOR_UP_TEXT
		elif pct < 0:
			badge_text = "%d%% ▼" % pct
			badge_bg = COLOR_DOWN_BG
			badge_col = COLOR_DOWN_TEXT
		else:
			badge_text = "持平 0%"
			badge_bg = StorybookUI.COL_CREAM_DARK
			badge_col = StorybookUI.COL_INK_SOFT

	_trend_badge_label.text = badge_text
	_trend_badge_label.add_theme_color_override("font_color", badge_col)
	_trend_badge_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(badge_bg, StorybookUI.COL_INK, 2, 14, 12.0, 4.0, 0)
	)


func _resolve_building_id_for_icon(target_id: String) -> String:
	if target_id.is_empty():
		return ""
	if GameManager != null:
		for entry in GameManager.placed_buildings:
			var e_iid: String = str(entry.get("instance_id", ""))
			if not e_iid.is_empty() and e_iid == target_id:
				return str(entry.get("building_id", target_id))
	return target_id


func _resolve_shop_icon(target_id: String) -> Texture2D:
	var building_id: String = _resolve_building_id_for_icon(target_id)
	if building_id != "":
		var core_path: String = "res://assets/textures/buildings/%s.png" % building_id
		if ResourceLoader.exists(core_path):
			return StorybookUI.load_icon(core_path, 72)
		if PackLoader != null:
			var pack_path: String = PackLoader.get_texture_path(building_id)
			if pack_path != "":
				var pack_icon: Texture2D = StorybookUI.load_icon(pack_path, 72)
				if pack_icon != null:
					return pack_icon
			var pack_tex: Texture2D = PackLoader.get_texture(building_id)
			if pack_tex != null:
				return pack_tex
	return StorybookUI.load_icon("res://assets/textures/ui/icon_fame_star.png", 64)


func _play_enter_animation() -> void:
	if _card == null or DisplayServer.get_name() == "headless":
		return
	_card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var tw: Tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(_card, "modulate:a", 1.0, 0.20)


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_close_panel(false)
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			accept_event()
			_close_panel(false)


func _on_cta_pressed() -> void:
	_close_panel(true)


func _on_preview_phase_pressed() -> void:
	if not OS.is_debug_build():
		return
	if TimeWeatherManager != null:
		TimeWeatherManager.advance_phase_for_preview()
		if GameManager != null:
			GameManager.show_toast("已切换至「%s」光影氛围~" % TimeWeatherManager.get_phase_display_name())
	_close_panel(false)


func _close_panel(celebrate: bool) -> void:
	if _closing:
		return
	_closing = true
	if AudioManager != null:
		if celebrate:
			AudioManager.play_sfx("coin_earn", -1.5, 0.04)
		else:
			AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
