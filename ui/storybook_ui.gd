class_name StorybookUI
extends RefCounted

## 暖绘本风全局 UI 样式工厂与组件助手
## 奶油底 #FFF8EC · 暖木色 #C9976B / #E7C8A0 · 深暖棕描边 #4A3525 · 橘猫橙 #F2A65A · 柔薄荷 #7CC492
## 按钮文字对比度对齐 WCAG AA（≥4.5:1），保留清晰的键盘焦点框与压缩图安全缩放回退。

const COL_CREAM := Color("#FFF8EC")
const COL_CREAM_SOFT := Color("#FFF3DE")
const COL_CREAM_DARK := Color("#EFE0C4")
const COL_WOOD_LIGHT := Color("#E7C8A0")
const COL_WOOD := Color("#C9976B")
const COL_INK := Color("#4A3525")
const COL_INK_SOFT := Color("#6E533D")
const COL_CORAL := Color("#EE8759")
const COL_CORAL_DARK := Color("#B84925")
const COL_MINT := Color("#6BB88A")
const COL_MINT_DARK := Color("#2F7D55")
const COL_GOLD := Color("#F2B252")
const COL_GOLD_DARK := Color("#A86E14")
const COL_DANGER := Color("#DF6B6B")
const COL_DANGER_DARK := Color("#A83535")

# WCAG AA 高对比度按钮专用色（搭配 #FFFDF8 浅色字对比度均 ≥4.5:1）
const COL_BTN_TEXT_LIGHT := Color("#FFFDF8")
const COL_CORAL_BTN := Color("#B84925")
const COL_CORAL_BTN_HOVER := Color("#C7552F")
const COL_CORAL_BTN_PRESSED := Color("#9A3A1B")
const COL_MINT_BTN := Color("#2F7D55")
const COL_MINT_BTN_HOVER := Color("#35865C")
const COL_MINT_BTN_PRESSED := Color("#246342")
const COL_DANGER_BTN := Color("#BA3E3E")
const COL_DANGER_BTN_HOVER := Color("#C64A4A")
const COL_DANGER_BTN_PRESSED := Color("#9A2F2F")
const COL_DISABLED_BG := Color("#E7DEC9")
const COL_DISABLED_BORDER := Color("#9B8672")
const COL_DISABLED_TEXT := Color("#66513F")
const COL_FOCUS_RING := Color("#D98218")

static var _icon_cache: Dictionary = {}


static func make_panel_box(
	bg: Color = COL_CREAM,
	border: Color = COL_INK,
	border_w: int = 3,
	radius: int = 22,
	pad_h: float = 16.0,
	pad_v: float = 12.0,
	shadow_px: int = 5
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if shadow_px > 0:
		sb.shadow_color = Color("#4A3525", 0.16)
		sb.shadow_size = shadow_px
		sb.shadow_offset = Vector2(0.0, float(shadow_px) * 0.75)
	return sb


static func make_button_box(
	bg: Color,
	border: Color = COL_INK,
	bottom_lip: int = 6,
	radius: int = 18,
	pad_h: float = 14.0,
	pad_v: float = 10.0,
	shadow_px: int = 3
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = bottom_lip
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if shadow_px > 0:
		sb.shadow_color = Color("#4A3525", 0.14)
		sb.shadow_size = shadow_px
		sb.shadow_offset = Vector2(0.0, 2.0)
	return sb


static func make_focus_box(radius: int = 18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = COL_FOCUS_RING
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(radius + 2)
	sb.set_expand_margin_all(3.0)
	return sb


static func create_global_theme() -> Theme:
	var t := Theme.new()

	# 1. Label 默认暖棕墨色（确保全项目奶油卡片上清晰可读）
	t.set_color("font_color", "Label", COL_INK)
	t.set_color("font_outline_color", "Label", COL_CREAM)

	# 2. PanelContainer & Panel：奶油手绘圆角卡片 + 暖棕描边 + 柔和投影
	var panel_box := make_panel_box(Color("#FFF8EC", 0.96), COL_INK, 3, 22, 16.0, 12.0, 5)
	t.set_stylebox("panel", "PanelContainer", panel_box)
	var stage_panel := make_panel_box(Color("#FFF6E6", 1.0), COL_INK, 3, 20, 0.0, 0.0, 4)
	t.set_stylebox("panel", "Panel", stage_panel)

	# 3. Button：奶油立体手感按键（底部加厚按压边缘 + 清晰键盘焦点环）
	var btn_normal := make_button_box(Color("#FDEFD5"), COL_INK, 6, 18, 14.0, 10.0, 3)
	var btn_hover := make_button_box(Color("#FFF5E2"), COL_INK, 6, 18, 14.0, 10.0, 4)
	var btn_pressed := make_button_box(Color("#EBCFA4"), COL_INK, 3, 18, 14.0, 12.0, 1)
	var btn_disabled := make_button_box(COL_DISABLED_BG, COL_DISABLED_BORDER, 4, 18, 14.0, 10.0, 0)
	var btn_focus := make_focus_box(18)

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", btn_focus)

	t.set_color("font_color", "Button", COL_INK)
	t.set_color("font_hover_color", "Button", COL_INK)
	t.set_color("font_pressed_color", "Button", COL_INK)
	t.set_color("font_focus_color", "Button", COL_INK)
	t.set_color("font_disabled_color", "Button", COL_DISABLED_TEXT)
	t.set_constant("h_separation", "Button", 8)

	# 4. ProgressBar：暖可可底槽 + 蜂蜜金圆角进度条
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color("#E7D6BC")
	pb_bg.border_color = COL_INK
	pb_bg.set_border_width_all(2)
	pb_bg.set_corner_radius_all(12)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = COL_GOLD
	pb_fill.border_color = COL_INK
	pb_fill.set_border_width_all(2)
	pb_fill.set_corner_radius_all(10)

	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", COL_INK)

	# 5. ScrollBar：柔和焦糖细条
	var sb_track := StyleBoxFlat.new()
	sb_track.bg_color = Color("#EFE0C4", 0.7)
	sb_track.set_corner_radius_all(6)
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color("#C9976B", 0.85)
	sb_grab.set_corner_radius_all(6)
	var sb_grab_hl := StyleBoxFlat.new()
	sb_grab_hl.bg_color = Color("#B07D52", 0.95)
	sb_grab_hl.set_corner_radius_all(6)
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, sb_track)
		t.set_stylebox("grabber", sb_type, sb_grab)
		t.set_stylebox("grabber_highlight", sb_type, sb_grab_hl)
		t.set_stylebox("grabber_pressed", sb_type, sb_grab_hl)

	return t


static func style_cta_button(btn: Button, variant: String = "coral", radius: int = 18) -> void:
	if btn == null:
		return
	var base := COL_CORAL_BTN
	var hover := COL_CORAL_BTN_HOVER
	var pressed := COL_CORAL_BTN_PRESSED
	var text_col := COL_BTN_TEXT_LIGHT

	match variant:
		"mint":
			base = COL_MINT_BTN
			hover = COL_MINT_BTN_HOVER
			pressed = COL_MINT_BTN_PRESSED
			text_col = COL_BTN_TEXT_LIGHT
		"gold":
			base = COL_GOLD
			hover = Color("#F7C26B")
			pressed = Color("#D69736")
			text_col = COL_INK
		"danger":
			base = COL_DANGER_BTN
			hover = COL_DANGER_BTN_HOVER
			pressed = COL_DANGER_BTN_PRESSED
			text_col = COL_BTN_TEXT_LIGHT
		"wood":
			base = Color("#E7C8A0")
			hover = Color("#F0D5B2")
			pressed = Color("#CFA77A")
			text_col = COL_INK
		"cream":
			base = Color("#FDEFD5")
			hover = Color("#FFF5E2")
			pressed = Color("#EBCFA4")
			text_col = COL_INK

	btn.add_theme_stylebox_override("normal", make_button_box(base, COL_INK, 6, radius, 14.0, 10.0, 3))
	btn.add_theme_stylebox_override("hover", make_button_box(hover, COL_INK, 6, radius, 14.0, 10.0, 4))
	btn.add_theme_stylebox_override("pressed", make_button_box(pressed, COL_INK, 3, radius, 14.0, 12.0, 1))
	btn.add_theme_stylebox_override("disabled", make_button_box(COL_DISABLED_BG, COL_DISABLED_BORDER, 4, radius, 14.0, 10.0, 0))
	btn.add_theme_stylebox_override("focus", make_focus_box(radius))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", COL_DISABLED_TEXT)


## 适用于展示“已开放 / 已领取 / 今日主打 / 固定功效”等语义状态徽章的禁用按钮
static func style_badge_button(btn: Button, bg: Color, border: Color, text_col: Color, radius: int = 16) -> void:
	if btn == null:
		return
	var box := make_button_box(bg, border, 3, radius, 12.0, 10.0, 0)
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("hover", box)
	btn.add_theme_stylebox_override("pressed", box)
	btn.add_theme_stylebox_override("disabled", box)
	btn.add_theme_stylebox_override("focus", make_focus_box(radius))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", text_col)


## 判断某全屏弹窗是否为同层最顶层可见弹窗（用于 Esc / Android 返回键分层关闭）
static func is_topmost_overlay(ctrl: Control) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return false
	var parent: Node = ctrl.get_parent()
	if parent == null:
		return true
	var count: int = parent.get_child_count()
	for i in range(count - 1, -1, -1):
		var ch: Node = parent.get_child(i)
		if ch is Control and (ch as Control).visible:
			return ch == ctrl
	return false


static func load_icon(path: String, px: int = 44) -> Texture2D:
	if path.is_empty():
		return null
	var target_px: int = maxi(1, px)
	var cache_key := "%s@%d" % [path, target_px]
	if _icon_cache.has(cache_key):
		return _icon_cache[cache_key] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var src := load(path) as Texture2D
	if src == null:
		return null
	var img := src.get_image()
	if img == null or img.is_empty():
		_icon_cache[cache_key] = src
		return src
	if img.get_width() == target_px and img.get_height() == target_px:
		_icon_cache[cache_key] = src
		return src
	# 移动端 ETC2/ASTC 压缩图必须先解压再 resize；若解压失败则回退原纹理交由 GPU 缩放
	if img.is_compressed():
		var decomp_err: Error = img.decompress()
		if decomp_err != OK:
			push_warning("StorybookUI.load_icon: decompress failed (%d) for %s, using source texture" % [decomp_err, path])
			_icon_cache[cache_key] = src
			return src
	img.resize(target_px, target_px, Image.INTERPOLATE_LANCZOS)
	var out := ImageTexture.create_from_image(img)
	if out == null:
		_icon_cache[cache_key] = src
		return src
	_icon_cache[cache_key] = out
	return out


static func clear_icon_cache() -> void:
	_icon_cache.clear()
