class_name VipVisitorAgent
extends Node2D

## VIP 稀客探店评审 Agent（驻足于目标店铺门前，脚底柔和脉动金色光环 + 轻快小跳 + 金色「⭐ VIP 探店!」漂浮徽章）
## 点击后通过 is_point_inside() 命中并触发 play_tap_bounce()，方便 TownWorld 直接拉起对应店铺挑战。

const TEXTURE_DIR: String = "res://assets/textures/species/"
const TARGET_SPRITE_HEIGHT: float = 88.0
const HIT_RADIUS_PX: float = 62.0

var species_id: String = ""
var shop_id: String = ""
var vip_name: String = ""

var _anim_time: float = 0.0
var _body_pivot: Node2D
var _sprite: Sprite2D
var _has_texture: bool = false

var _badge_panel: PanelContainer
var _badge_title: Label
var _badge_sub: Label
var _bounce_tween: Tween


func setup(p_species_id: String, p_shop_id: String, world_pos: Vector2, p_vip_name: String) -> void:
	species_id = p_species_id
	shop_id = p_shop_id
	vip_name = p_vip_name
	position = world_pos
	_anim_time = randf() * TAU
	_setup_sprite()
	_create_badge()
	queue_redraw()


func is_point_inside(world_pos: Vector2) -> bool:
	var body_center: Vector2 = global_position + Vector2(0.0, -36.0)
	return world_pos.distance_to(body_center) <= HIT_RADIUS_PX


func play_tap_bounce() -> void:
	if _bounce_tween != null and _bounce_tween.is_running():
		_bounce_tween.kill()
	scale = Vector2(1.18, 0.84)
	_bounce_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bounce_tween.tween_property(self, "scale", Vector2.ONE, 0.24)


func _process(delta: float) -> void:
	_anim_time += delta

	# 轻快期待的小跳待机动画（带柔和挤压拉伸）
	var hop_phase: float = fmod(_anim_time * 2.4, TAU)
	var hop_height: float = maxf(0.0, sin(hop_phase)) * 6.5
	var squash: float = 1.0 + sin(_anim_time * 4.8) * 0.035
	var tilt: float = sin(_anim_time * 2.4) * 0.03

	if _has_texture and _body_pivot != null:
		_body_pivot.position = Vector2(0.0, -hop_height)
		_body_pivot.scale = Vector2(1.0 / squash, squash)
		_body_pivot.rotation = tilt

	if _badge_panel != null:
		var bob_y: float = sin(_anim_time * 3.2) * 4.5
		var base_y: float = -132.0 if not vip_name.is_empty() else -116.0
		_badge_panel.position = Vector2(-74.0, base_y + bob_y)

	queue_redraw()


func _draw() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 4.2)

	# 1. 柔和脉动金色脚底光环 + 暖棕投影
	draw_set_transform(Vector2(0.0, -1.0), 0.0, Vector2(1.42, 0.54))
	draw_circle(Vector2.ZERO, 27.0 + pulse * 4.0, Color("#F5C84B", 0.16 + pulse * 0.14))
	draw_arc(Vector2.ZERO, 28.0 + pulse * 5.0, 0.0, TAU, 32, Color("#F2B252", 0.55 + pulse * 0.35), 3.2, true)
	draw_arc(Vector2.ZERO, 21.0 + pulse * 2.0, 0.0, TAU, 28, Color("#FFE68F", 0.65 + pulse * 0.25), 2.0, true)
	draw_circle(Vector2.ZERO, 20.0, Color("#4A3525", 0.20))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 环绕漂浮的金色小星点
	for i in range(4):
		var angle: float = _anim_time * 1.6 + float(i) * (TAU * 0.25)
		var star_pos := Vector2(
			cos(angle) * 32.0,
			-36.0 - float(i % 2) * 14.0 + sin(angle * 2.0) * 5.0
		)
		var star_alpha: float = 0.55 + 0.45 * sin(_anim_time * 5.0 + float(i) * 1.4)
		var star_r: float = 3.2 + 1.1 * sin(_anim_time * 4.0 + float(i))
		draw_circle(star_pos, star_r, Color("#FFE27A", star_alpha))
		draw_circle(star_pos, star_r * 0.5, Color("#FFFDF2", star_alpha))

	if _has_texture:
		return

	# 3. 兜底暖绘本风金色 VIP 小猫绘制（确保无贴图时依旧清晰可爱）
	var outline: Color = StorybookUI.COL_INK
	var body_col: Color = Color("#F5EFE6") if species_id == "cat_ragdoll" else (
		Color("#E7A455") if species_id == "dog_shiba" else Color("#F2A65A")
	)
	var hop_y: float = -maxf(0.0, sin(fmod(_anim_time * 2.4, TAU))) * 6.5

	draw_set_transform(Vector2(0.0, hop_y), 0.0, Vector2.ONE)
	draw_circle(Vector2(0.0, -17.0), 16.0, body_col)
	draw_arc(Vector2(0.0, -17.0), 16.0, 0.0, TAU, 24, outline, 2.2, true)
	draw_circle(Vector2(1.0, -37.0), 14.0, body_col)
	draw_arc(Vector2(1.0, -37.0), 14.0, 0.0, TAU, 24, outline, 2.2, true)
	# 金色小皇冠
	var crown := PackedVector2Array([
		Vector2(-8.0, -49.0),
		Vector2(-6.0, -58.0),
		Vector2(-1.0, -52.0),
		Vector2(2.0, -60.0),
		Vector2(6.0, -52.0),
		Vector2(10.0, -57.0),
		Vector2(10.0, -49.0),
	])
	draw_colored_polygon(crown, StorybookUI.COL_GOLD)
	draw_polyline(crown + PackedVector2Array([crown[0]]), outline, 1.8, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _resolve_species_texture() -> Texture2D:
	if species_id.is_empty():
		return null
	var core_path: String = "%s%s.png" % [TEXTURE_DIR, species_id]
	if ResourceLoader.exists(core_path):
		var core_tex: Texture2D = load(core_path) as Texture2D
		if core_tex != null:
			return core_tex
	if PackLoader != null and PackLoader.has_method("get_texture"):
		var pack_tex: Texture2D = PackLoader.get_texture(species_id)
		if pack_tex != null:
			return pack_tex
	var dog_fallback_path: String = "res://packs/pack_dogs/assets/%s.png" % species_id
	if ResourceLoader.exists(dog_fallback_path):
		return load(dog_fallback_path) as Texture2D
	return null


func _setup_sprite() -> void:
	_has_texture = false
	var tex: Texture2D = _resolve_species_texture()
	if tex == null:
		return

	if _body_pivot == null:
		_body_pivot = Node2D.new()
		add_child(_body_pivot)
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_body_pivot.add_child(_sprite)

	_sprite.texture = tex
	var tex_size: Vector2 = tex.get_size()
	var s: float = TARGET_SPRITE_HEIGHT / maxf(1.0, tex_size.y)
	_sprite.offset = Vector2(-tex_size.x * 0.5, -(tex_size.y - tex_size.y * 0.045))
	_sprite.scale = Vector2(s, s)
	_sprite.modulate = Color(1.04, 1.02, 0.96, 1.0)
	_has_texture = true


func _create_badge() -> void:
	if _badge_panel == null:
		_badge_panel = PanelContainer.new()
		_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFF5CF", 0.98), StorybookUI.COL_GOLD_DARK, 2, 13, 10.0, 4.0, 3)
		)

		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 1)
		_badge_panel.add_child(vbox)

		_badge_title = Label.new()
		_badge_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_badge_title.text = "⭐ VIP 探店!"
		_badge_title.add_theme_color_override("font_color", Color("#7A4D0B"))
		_badge_title.add_theme_font_size_override("font_size", 16)
		vbox.add_child(_badge_title)

		_badge_sub = Label.new()
		_badge_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_badge_sub.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		_badge_sub.add_theme_font_size_override("font_size", 12)
		vbox.add_child(_badge_sub)

		_badge_panel.custom_minimum_size = Vector2(148.0, 32.0)
		add_child(_badge_panel)

	if _badge_sub != null:
		_badge_sub.text = vip_name
		_badge_sub.visible = not vip_name.is_empty()
	if _badge_panel != null:
		var base_y: float = -132.0 if not vip_name.is_empty() else -116.0
		_badge_panel.position = Vector2(-74.0, base_y)
