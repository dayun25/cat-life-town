extends Control

## 离线挂机收益结算弹窗（竖屏 1080×1920 暖绘本风格）

signal closed()

const COLOR_CREAM := Color("#FFF8EC")
const COLOR_INK := Color("#4A3525")
const COLOR_MUTED := Color("#7A624E")
const COLOR_BORDER := Color("#E7C8A0")
const COLOR_ACCENT := Color("#D96B43")
const COLOR_GOLD := Color("#C97A16")
const COLOR_FISH := Color("#2F7FA3")

var _elapsed_sec: int = 0
var _coins_earned: int = 0
var _fish_earned: int = 0
var _was_capped: bool = false

var _subtitle_label: Label
var _coins_label: Label
var _fish_label: Label
var _bonus_note_label: Label
var _portrait_rect: TextureRect
var _built: bool = false


func setup(elapsed_sec: int, coins_earned: int, fish_earned: int, was_capped: bool = false) -> void:
	_elapsed_sec = elapsed_sec
	_coins_earned = coins_earned
	_fish_earned = fish_earned
	_was_capped = was_capped
	if _built:
		_apply_values()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_apply_values()


func _make_box(bg: Color, border: Color, border_w: int = 2, radius: int = 18, pad_h: float = 20.0, pad_v: float = 16.0) -> StyleBoxFlat:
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
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)
	SafeAreaHelper.apply_to_control(center, 24.0, 24.0, -24.0, -24.0, 920.0)

	var vp_w: float = get_viewport_rect().size.x
	var card_w: float = minf(840.0, maxf(620.0, vp_w - 64.0))
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(card_w, 0.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", _make_box(COLOR_CREAM, COLOR_BORDER, 4, 28, 32.0, 28.0))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	# 顶部小猫迎接头像
	var avatar_holder := CenterContainer.new()
	vbox.add_child(avatar_holder)

	var avatar_bg := PanelContainer.new()
	avatar_bg.custom_minimum_size = Vector2(156.0, 156.0)
	avatar_bg.add_theme_stylebox_override("panel", _make_box(Color("#F8ECDA"), COLOR_BORDER, 3, 78, 12.0, 12.0))
	avatar_holder.add_child(avatar_bg)

	_portrait_rect = TextureRect.new()
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.custom_minimum_size = Vector2(128.0, 128.0)
	avatar_bg.add_child(_portrait_rect)

	var title_lbl := Label.new()
	title_lbl.text = "欢迎回来，镇长喵！"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_color_override("font_color", COLOR_INK)
	title_lbl.add_theme_font_size_override("font_size", 40)
	vbox.add_child(title_lbl)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_color_override("font_color", COLOR_MUTED)
	_subtitle_label.add_theme_font_size_override("font_size", 24)
	vbox.add_child(_subtitle_label)

	# 收益汇总暖色面板
	var reward_box := PanelContainer.new()
	reward_box.add_theme_stylebox_override("panel", _make_box(Color("#F6E9D3"), COLOR_BORDER, 2, 20, 24.0, 22.0))
	vbox.add_child(reward_box)

	var reward_vbox := VBoxContainer.new()
	reward_vbox.add_theme_constant_override("separation", 12)
	reward_box.add_child(reward_vbox)

	_coins_label = Label.new()
	_coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_label.add_theme_color_override("font_color", COLOR_GOLD)
	_coins_label.add_theme_font_size_override("font_size", 36)
	reward_vbox.add_child(_coins_label)

	_fish_label = Label.new()
	_fish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fish_label.add_theme_color_override("font_color", COLOR_FISH)
	_fish_label.add_theme_font_size_override("font_size", 32)
	reward_vbox.add_child(_fish_label)

	_bonus_note_label = Label.new()
	_bonus_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bonus_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bonus_note_label.add_theme_color_override("font_color", COLOR_MUTED)
	_bonus_note_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_bonus_note_label)

	# 收下按钮
	var btn_holder := CenterContainer.new()
	vbox.add_child(btn_holder)

	var claim_btn := Button.new()
	claim_btn.text = "开心收下！"
	claim_btn.custom_minimum_size = Vector2(420.0, 82.0)
	claim_btn.add_theme_font_size_override("font_size", 30)
	claim_btn.add_theme_color_override("font_color", Color("#FFF8EC"))
	claim_btn.add_theme_stylebox_override("normal", _make_box(COLOR_ACCENT, COLOR_INK, 3, 20, 20.0, 12.0))
	claim_btn.add_theme_stylebox_override("hover", _make_box(Color("#CC5F38"), COLOR_INK, 3, 20, 20.0, 12.0))
	claim_btn.add_theme_stylebox_override("pressed", _make_box(Color("#B8522E"), COLOR_INK, 3, 20, 20.0, 12.0))
	claim_btn.pressed.connect(_on_claim_pressed)
	btn_holder.add_child(claim_btn)


func _apply_values() -> void:
	var welcome_id: String = "cat_orange"
	if not ResidentManager.residents.is_empty():
		welcome_id = ResidentManager.residents[0].species_id
	var tex_path: String = "res://assets/textures/species/%s.png" % welcome_id
	if ResourceLoader.exists(tex_path):
		_portrait_rect.texture = load(tex_path) as Texture2D

	var duration_text: String = _format_duration(_elapsed_sec)
	if _was_capped:
		_subtitle_label.text = "你离开的 %s 里（已按上限 8 小时计算），小猫们努力看店帮你赚了：" % duration_text
	else:
		_subtitle_label.text = "你离开的 %s 里，小猫们努力看店帮你赚了：" % duration_text

	_coins_label.text = "+%d 小鱼干" % _coins_earned
	_coins_label.visible = _coins_earned > 0

	_fish_label.text = "+%d 鲜鱼" % _fish_earned
	_fish_label.visible = _fish_earned > 0

	var staff_count: int = ResidentManager.shop_assignments.size()
	if staff_count > 0:
		_bonus_note_label.text = "离线收益按 60%% 挂机效率结算 · 当前 %d 只驻守猫咪的天赋加成已生效！" % staff_count
	else:
		_bonus_note_label.text = "离线收益按 60%% 挂机效率结算 · 去「猫咪图鉴」派驻小猫可提高收益哦~"


func _format_duration(sec: int) -> String:
	var total_min: int = maxi(1, int(sec / 60))
	if total_min < 60:
		return "%d 分钟" % total_min
	var hours: int = int(total_min / 60)
	var mins: int = total_min % 60
	if mins == 0:
		return "%d 小时" % hours
	return "%d 小时 %d 分钟" % [hours, mins]


func _on_claim_pressed() -> void:
	AudioManager.play_sfx("coin_earn", -1.0, 0.04)
	closed.emit()
	queue_free()
