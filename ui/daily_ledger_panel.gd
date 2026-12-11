extends Control

## 「小镇每日经营日报」竖屏 9:16 暖绘本弹窗
## 展示第 N 天收支概览、较前日涨跌徽章、明星店铺聚焦、明日天气预报与备货小贴士。

signal closed()

const COLOR_FISH_TEXT := Color("#2B7B9E")
const COLOR_GOLD_TEXT := Color("#B86E10")
const COLOR_UP_BG := Color("#D8F1E2")
const COLOR_UP_TEXT := Color("#2F784E")
const COLOR_DOWN_BG := Color("#FBE0D6")
const COLOR_DOWN_TEXT := Color("#B84C2C")
const COLOR_FIRST_BG := Color("#F9E4B4")

var _summary: Dictionary = {}
var _built: bool = false

var _card: PanelContainer
var _eyebrow_label: Label
var _title_label: Label
var _subtitle_label: Label
var _trend_badge_panel: PanelContainer
var _trend_badge_label: Label
var _coins_value_label: Label
var _fish_value_label: Label
var _star_eyebrow_label: Label
var _star_shop_icon: TextureRect
var _star_shop_name_label: Label
var _star_shop_note_label: Label
var _forecast_card: PanelContainer
var _forecast_weather_badge: PanelContainer
var _forecast_weather_label: Label
var _forecast_tip_label: Label
var _cta_btn: Button


func setup(summary: Dictionary) -> void:
	_summary = summary.duplicate(true)
	if _built:
		_apply_summary()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_apply_summary()
	_play_enter_animation()


func _build_ui() -> void:
	# 暖棕半透明背景遮罩（点击空白处可关闭）
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.56)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 居中安全区容器（兼容刘海屏与宽屏限宽 940px）
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)
	SafeAreaHelper.apply_to_control(center, 24.0, 28.0, -24.0, -28.0, 940.0)

	var vp_w: float = get_viewport_rect().size.x
	var card_w: float = minf(860.0, maxf(620.0, vp_w - 64.0)) if vp_w > 10.0 else 820.0

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(card_w, 0.0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 28, 28.0, 24.0, 8)
	)
	center.add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	_card.add_child(root_vbox)

	# 1. 顶部账本报头
	var header_box := PanelContainer.new()
	header_box.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#F6E3BE"), StorybookUI.COL_WOOD, 2, 20, 20.0, 14.0, 2)
	)
	root_vbox.add_child(header_box)

	var header_vbox := VBoxContainer.new()
	header_vbox.add_theme_constant_override("separation", 4)
	header_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	header_box.add_child(header_vbox)

	_eyebrow_label = Label.new()
	_eyebrow_label.text = "★ 小镇每日经营日报 ★"
	_eyebrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_eyebrow_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_eyebrow_label.add_theme_font_size_override("font_size", 21)
	header_vbox.add_child(_eyebrow_label)

	_title_label = Label.new()
	_title_label.text = "第 1 天 · 经营账本"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_title_label.add_theme_font_size_override("font_size", 38)
	header_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.text = "今日小镇暖意融融，小猫们都认真看店啦~"
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_subtitle_label.add_theme_font_size_override("font_size", 20)
	header_vbox.add_child(_subtitle_label)

	# 2. 收支概览卡片（含较前日涨跌徽章）
	var rev_card := PanelContainer.new()
	rev_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD_LIGHT, 2, 20, 20.0, 16.0, 2)
	)
	root_vbox.add_child(rev_card)

	var rev_vbox := VBoxContainer.new()
	rev_vbox.add_theme_constant_override("separation", 14)
	rev_card.add_child(rev_vbox)

	var rev_top := HBoxContainer.new()
	rev_top.add_theme_constant_override("separation", 10)
	rev_vbox.add_child(rev_top)

	var rev_heading := Label.new()
	rev_heading.text = "收支概览"
	rev_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rev_heading.add_theme_color_override("font_color", StorybookUI.COL_INK)
	rev_heading.add_theme_font_size_override("font_size", 25)
	rev_top.add_child(rev_heading)

	_trend_badge_panel = PanelContainer.new()
	_trend_badge_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(COLOR_FIRST_BG, StorybookUI.COL_INK, 2, 14, 14.0, 5.0, 0)
	)
	rev_top.add_child(_trend_badge_panel)

	_trend_badge_label = Label.new()
	_trend_badge_label.text = "首日开张"
	_trend_badge_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_trend_badge_label.add_theme_font_size_override("font_size", 20)
	_trend_badge_panel.add_child(_trend_badge_label)

	var metrics_row := HBoxContainer.new()
	metrics_row.add_theme_constant_override("separation", 14)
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
		"鲜鱼产出",
		Color("#E6F5FA"),
		COLOR_FISH_TEXT
	)

	# 3. 明星店铺聚焦卡片
	var star_card := PanelContainer.new()
	star_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF5DF"), StorybookUI.COL_GOLD, 2, 20, 18.0, 14.0, 2)
	)
	root_vbox.add_child(star_card)

	var star_hbox := HBoxContainer.new()
	star_hbox.add_theme_constant_override("separation", 16)
	star_card.add_child(star_hbox)

	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(96.0, 96.0)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_frame.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF7"), StorybookUI.COL_WOOD, 2, 18, 8.0, 8.0, 0)
	)
	star_hbox.add_child(icon_frame)

	_star_shop_icon = TextureRect.new()
	_star_shop_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_star_shop_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_star_shop_icon.custom_minimum_size = Vector2(76.0, 76.0)
	icon_frame.add_child(_star_shop_icon)

	var star_info := VBoxContainer.new()
	star_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	star_info.alignment = BoxContainer.ALIGNMENT_CENTER
	star_info.add_theme_constant_override("separation", 4)
	star_hbox.add_child(star_info)

	_star_eyebrow_label = Label.new()
	_star_eyebrow_label.text = "★ 明星店铺聚焦"
	_star_eyebrow_label.add_theme_color_override("font_color", COLOR_GOLD_TEXT)
	_star_eyebrow_label.add_theme_font_size_override("font_size", 20)
	star_info.add_child(_star_eyebrow_label)

	_star_shop_name_label = Label.new()
	_star_shop_name_label.text = "暂无营业记录"
	_star_shop_name_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_star_shop_name_label.add_theme_font_size_override("font_size", 30)
	star_info.add_child(_star_shop_name_label)

	_star_shop_note_label = Label.new()
	_star_shop_note_label.text = "派驻天赋小猫可大幅提高店铺营业额~"
	_star_shop_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_star_shop_note_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_star_shop_note_label.add_theme_font_size_override("font_size", 19)
	star_info.add_child(_star_shop_note_label)

	# 4. 明日天气预报与备货提示
	_forecast_card = PanelContainer.new()
	_forecast_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF6DB"), StorybookUI.COL_WOOD_LIGHT, 2, 20, 20.0, 16.0, 2)
	)
	root_vbox.add_child(_forecast_card)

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
	fc_heading.add_theme_font_size_override("font_size", 24)
	fc_top.add_child(fc_heading)

	_forecast_weather_badge = PanelContainer.new()
	_forecast_weather_badge.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF8"), StorybookUI.COL_INK, 2, 14, 14.0, 5.0, 0)
	)
	fc_top.add_child(_forecast_weather_badge)

	_forecast_weather_label = Label.new()
	_forecast_weather_label.text = "☀ 晴朗暖阳"
	_forecast_weather_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_forecast_weather_label.add_theme_font_size_override("font_size", 21)
	_forecast_weather_badge.add_child(_forecast_weather_label)

	_forecast_tip_label = Label.new()
	_forecast_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_forecast_tip_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_forecast_tip_label.add_theme_font_size_override("font_size", 21)
	fc_vbox.add_child(_forecast_tip_label)

	# 5. 底部按钮行（主 CTA + 便捷切换时段预览）
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	root_vbox.add_child(btn_row)

	var preview_btn := Button.new()
	preview_btn.text = "切换下一时段"
	preview_btn.custom_minimum_size = Vector2(220.0, 78.0)
	preview_btn.add_theme_font_size_override("font_size", 24)
	StorybookUI.style_cta_button(preview_btn, "wood", 18)
	preview_btn.pressed.connect(_on_preview_phase_pressed)
	btn_row.add_child(preview_btn)

	_cta_btn = Button.new()
	_cta_btn.text = "迎接新的一天！"
	_cta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cta_btn.custom_minimum_size = Vector2(320.0, 78.0)
	_cta_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_cta_btn, "coral", 20)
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
		StorybookUI.make_panel_box(bg_color, StorybookUI.COL_WOOD, 2, 16, 14.0, 12.0, 0)
	)
	parent_row.add_child(tile)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	tile.add_child(row)

	var icon_tex: Texture2D = StorybookUI.load_icon(icon_path, 42)
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(42.0, 42.0)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon_rect)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)

	var cap_lbl := Label.new()
	cap_lbl.text = caption
	cap_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	cap_lbl.add_theme_font_size_override("font_size", 18)
	col.add_child(cap_lbl)

	var val_lbl := Label.new()
	val_lbl.text = "+0"
	val_lbl.add_theme_color_override("font_color", value_color)
	val_lbl.add_theme_font_size_override("font_size", 34)
	col.add_child(val_lbl)

	return val_lbl


func _apply_summary() -> void:
	var data: Dictionary = _summary
	if data.is_empty() and TimeWeatherManager != null:
		data = TimeWeatherManager.last_ledger if not TimeWeatherManager.last_ledger.is_empty() else TimeWeatherManager.get_live_ledger_summary()

	var day_num: int = maxi(1, int(data.get("day", 1)))
	var coins: int = maxi(0, int(data.get("coins", 0)))
	var fish: int = maxi(0, int(data.get("fish", 0)))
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
	else:
		_eyebrow_label.text = "★ 小镇每日经营日报 ★"
		_title_label.text = "第 %d 天 · 经营结算" % day_num
		_subtitle_label.text = "辛苦啦镇长喵！来看看昨天小镇的收获与明日预报吧~"

	# 收入数值
	_coins_value_label.text = "+%d" % coins
	_fish_value_label.text = "+%d" % fish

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
		StorybookUI.make_panel_box(fc_bg, StorybookUI.COL_WOOD_LIGHT, 2, 20, 20.0, 16.0, 2)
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
		StorybookUI.make_panel_box(badge_bg, StorybookUI.COL_INK, 2, 14, 14.0, 5.0, 0)
	)


func _resolve_shop_icon(building_id: String) -> Texture2D:
	if building_id != "":
		var core_path: String = "res://assets/textures/buildings/%s.png" % building_id
		if ResourceLoader.exists(core_path):
			return load(core_path) as Texture2D
		if PackLoader != null:
			var pack_tex: Texture2D = PackLoader.get_texture(building_id)
			if pack_tex != null:
				return pack_tex
	var fallback: Texture2D = StorybookUI.load_icon("res://assets/textures/ui/icon_fame_star.png", 64)
	return fallback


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
			_close_panel(false)


func _on_cta_pressed() -> void:
	_close_panel(true)


func _on_preview_phase_pressed() -> void:
	if TimeWeatherManager != null:
		TimeWeatherManager.advance_phase_for_preview()
		if GameManager != null:
			GameManager.show_toast("已切换至「%s」光影氛围~" % TimeWeatherManager.get_phase_display_name())
	_close_panel(false)


func _close_panel(celebrate: bool) -> void:
	if AudioManager != null:
		if celebrate:
			AudioManager.play_sfx("coin_earn", -1.5, 0.04)
		else:
			AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
