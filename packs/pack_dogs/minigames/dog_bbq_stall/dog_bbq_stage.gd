extends Control

## 汪汪大骨头烧烤摊可视化舞台（暖绘本风炭火烤架 + 3 根大骨头 + 柯基/柴犬/串门猫咪顾客演出）

const OUTLINE := Color("#4A3525")
const SWEET_MIN: float = 38.0
const SWEET_MAX: float = 72.0

var heat: float = 48.0 # 0..100
var bone_progress: Array[float] = [0.0, 0.0, 0.0] # 0..100
var bone_done: Array[bool] = [false, false, false]
var bone_glazed_flash: Array[float] = [0.0, 0.0, 0.0]
var active_bone_idx: int = 0
var is_fanning: bool = false

var _anim_t: float = 0.0
var _puff_timer: float = 0.0
var _flip_timer: float = 0.0
var _serve_flash: Array[float] = [0.0, 0.0, 0.0]
var _tex_corgi: Texture2D
var _tex_shiba: Texture2D


func _ready() -> void:
	_tex_corgi = PackLoader.get_texture("dog_corgi")
	if _tex_corgi == null and ResourceLoader.exists("res://packs/pack_dogs/assets/dog_corgi.png"):
		_tex_corgi = load("res://packs/pack_dogs/assets/dog_corgi.png") as Texture2D
	_tex_shiba = PackLoader.get_texture("dog_shiba")
	if _tex_shiba == null and ResourceLoader.exists("res://packs/pack_dogs/assets/dog_shiba.png"):
		_tex_shiba = load("res://packs/pack_dogs/assets/dog_shiba.png") as Texture2D


func trigger_fan_puff() -> void:
	_puff_timer = 0.35


func trigger_flip_anim() -> void:
	_flip_timer = 0.32


func trigger_glaze_flash(idx: int) -> void:
	if idx >= 0 and idx < bone_glazed_flash.size():
		bone_glazed_flash[idx] = 0.85


func trigger_serve_celebration(idx: int) -> void:
	if idx >= 0 and idx < _serve_flash.size():
		_serve_flash[idx] = 1.6


func _process(delta: float) -> void:
	_anim_t += delta
	if _puff_timer > 0.0:
		_puff_timer = maxf(0.0, _puff_timer - delta)
	if _flip_timer > 0.0:
		_flip_timer = maxf(0.0, _flip_timer - delta)
	for i in range(3):
		if bone_glazed_flash[i] > 0.0:
			bone_glazed_flash[i] = maxf(0.0, bone_glazed_flash[i] - delta)
		if _serve_flash[i] > 0.0:
			_serve_flash[i] = maxf(0.0, _serve_flash[i] - delta)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 20.0 or h < 20.0:
		return

	# 1. 暖奶油墙面 + 顶部红白遮阳篷花边
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FFF6E5"), true)
	var awning_h: float = clampf(h * 0.07, 26.0, 56.0)
	var stripe_count: int = 10
	var stripe_w: float = w / float(stripe_count)
	for s in range(stripe_count):
		var col := Color("#DC6B45") if s % 2 == 0 else Color("#FFF4DF")
		draw_rect(Rect2(Vector2(float(s) * stripe_w, 0.0), Vector2(stripe_w + 1.0, awning_h)), col, true)
		draw_circle(Vector2((float(s) + 0.5) * stripe_w, awning_h), stripe_w * 0.42, col)
	draw_line(Vector2(0.0, awning_h), Vector2(w, awning_h), OUTLINE, 3.0)

	# 2. 木质柜台分界线
	var counter_y: float = h * 0.36
	draw_rect(Rect2(Vector2(0.0, counter_y), Vector2(w, h - counter_y)), Color("#EED7B7"), true)
	draw_line(Vector2(0.0, counter_y), Vector2(w, counter_y), OUTLINE, 3.5)

	# 3. 柜台后 3 位跨区顾客（柯基、柴犬、串门大橘猫）
	_draw_customers(w, counter_y)

	# 4. 中央炭火烧烤炉 + 3 根滋滋大骨头
	var grill_rect := Rect2(
		Vector2(w * 0.08, h * 0.41),
		Vector2(w * 0.84, h * 0.39)
	)
	_draw_charcoal_grill(grill_rect)

	# 5. 底部实时炭火温度条（黄金火候区清晰高亮）
	var gauge_rect := Rect2(
		Vector2(w * 0.08, h * 0.85),
		Vector2(w * 0.84, clampf(h * 0.095, 36.0, 64.0))
	)
	_draw_heat_gauge(gauge_rect)


func _draw_customers(w: float, counter_y: float) -> void:
	var xs: Array[float] = [w * 0.22, w * 0.50, w * 0.78]
	var in_sweet: bool = heat >= SWEET_MIN and heat <= SWEET_MAX
	var overheated: bool = heat > SWEET_MAX

	for i in range(3):
		var cx: float = xs[i]
		var bounce: float = 0.0
		if bone_done[i] or _serve_flash[i] > 0.0:
			bounce = -absf(sin(_anim_t * 10.0 + float(i))) * 12.0
		elif in_sweet and i == active_bone_idx:
			bounce = -absf(sin(_anim_t * 6.5)) * 7.0
		else:
			bounce = sin(_anim_t * 2.5 + float(i) * 1.4) * 3.0

		var base := Vector2(cx, counter_y - 6.0 + bounce)
		var sprite_sz: float = clampf(minf(w * 0.22, counter_y * 0.78), 76.0, 152.0)

		if i == 0 and _tex_corgi != null:
			var rect := Rect2(base + Vector2(-sprite_sz * 0.5, -sprite_sz * 0.86), Vector2(sprite_sz, sprite_sz))
			draw_texture_rect(_tex_corgi, rect, false)
		elif i == 1 and _tex_shiba != null:
			var rect := Rect2(base + Vector2(-sprite_sz * 0.5, -sprite_sz * 0.86), Vector2(sprite_sz, sprite_sz))
			draw_texture_rect(_tex_shiba, rect, false)
		else:
			_draw_visiting_orange_cat(base, sprite_sz * 0.34, bone_done[i], overheated)

		# 顾客情绪特效（完成冒爱心 / 过热冒惊叹烟）
		if bone_done[i] or _serve_flash[i] > 0.0:
			for k in range(3):
				var hy: float = -sprite_sz * 0.78 - fmod(_anim_t * 44.0 + float(k) * 18.0, 42.0)
				var hx: float = -24.0 + float(k) * 24.0
				draw_circle(base + Vector2(hx, hy), 6.5, Color("#F47C98", 0.9))
		elif overheated and i == active_bone_idx:
			var puff_y: float = -sprite_sz * 0.82 - fmod(_anim_t * 36.0, 26.0)
			draw_circle(base + Vector2(22.0, puff_y), 8.0, Color("#7A6E65", 0.55))


func _draw_visiting_orange_cat(base: Vector2, r: float, happy: bool, alarmed: bool) -> void:
	var primary := Color("#F2A65A")
	var cream := Color("#FFF4E0")
	# 身体
	draw_circle(base + Vector2(0.0, -r * 0.35), r * 0.95, primary)
	draw_circle(base + Vector2(0.0, -r * 0.25), r * 0.52, cream)
	draw_arc(base + Vector2(0.0, -r * 0.35), r * 0.95, 0.0, TAU, 24, OUTLINE, 3.0, true)
	# 猫头与双耳
	var hp := base + Vector2(0.0, -r * 1.42)
	var ear_l := PackedVector2Array([hp + Vector2(-r * 0.82, -r * 0.2), hp + Vector2(-r * 0.68, -r * 1.25), hp + Vector2(-r * 0.14, -r * 0.6)])
	var ear_r := PackedVector2Array([hp + Vector2(r * 0.82, -r * 0.2), hp + Vector2(r * 0.68, -r * 1.25), hp + Vector2(r * 0.14, -r * 0.6)])
	draw_colored_polygon(ear_l, primary)
	draw_colored_polygon(ear_r, primary)
	draw_polyline(ear_l + PackedVector2Array([ear_l[0]]), OUTLINE, 3.0, true)
	draw_polyline(ear_r + PackedVector2Array([ear_r[0]]), OUTLINE, 3.0, true)

	draw_circle(hp, r * 0.88, primary)
	draw_arc(hp, r * 0.88, 0.0, TAU, 24, OUTLINE, 3.0, true)

	# 表情
	if happy:
		draw_arc(hp + Vector2(-r * 0.3, -r * 0.08), r * 0.18, PI, TAU, 10, OUTLINE, 3.0, true)
		draw_arc(hp + Vector2(r * 0.3, -r * 0.08), r * 0.18, PI, TAU, 10, OUTLINE, 3.0, true)
	elif alarmed:
		draw_circle(hp + Vector2(-r * 0.3, -r * 0.08), r * 0.14, OUTLINE)
		draw_circle(hp + Vector2(r * 0.3, -r * 0.08), r * 0.14, OUTLINE)
		draw_circle(hp + Vector2(0.0, r * 0.28), r * 0.14, Color("#E06D53"))
	else:
		draw_circle(hp + Vector2(-r * 0.3, -r * 0.08), r * 0.11, OUTLINE)
		draw_circle(hp + Vector2(r * 0.3, -r * 0.08), r * 0.11, OUTLINE)
	draw_circle(hp + Vector2(0.0, r * 0.1), r * 0.09, Color("#E88C8C"))


func _draw_charcoal_grill(rect: Rect2) -> void:
	# 砖石烤炉外框
	var outer := rect
	draw_rect(outer, Color("#7A5C4D"), true)
	draw_rect(outer, OUTLINE, false, 4.0)

	# 内部炭火坑
	var inner := rect.grow(-14.0)
	var heat_ratio: float = clampf(heat / 100.0, 0.0, 1.0)
	var ember_col := Color("#54433B").lerp(Color("#E65C2E"), heat_ratio)
	draw_rect(inner, ember_col, true)
	draw_rect(inner, OUTLINE, false, 3.0)

	# 炭块与动态火苗
	var flame_cols: int = 7
	var step_x: float = inner.size.x / float(flame_cols + 1)
	for f in range(flame_cols):
		var fx: float = inner.position.x + step_x * float(f + 1)
		var base_y: float = inner.end.y - 14.0
		# 木炭块
		draw_circle(Vector2(fx, base_y), 14.0, Color("#3E302A"))
		draw_circle(Vector2(fx, base_y), 10.0, Color("#FF7A3D", 0.25 + heat_ratio * 0.7))

		# 动态火舌高度随火力变化
		var sway: float = sin(_anim_t * (7.0 + heat_ratio * 8.0) + float(f) * 1.3) * 8.0
		var flame_h: float = (18.0 + heat_ratio * (inner.size.y * 0.56)) * (0.85 + 0.15 * sin(_anim_t * 11.0 + float(f)))
		var outer_flame := Color("#FF8C3B", 0.85) if heat <= SWEET_MAX else Color("#E83B28", 0.92)
		var core_flame := Color("#FFE270", 0.92)
		var tri_outer := PackedVector2Array([
			Vector2(fx - 18.0, base_y - 4.0),
			Vector2(fx + sway, base_y - flame_h),
			Vector2(fx + 18.0, base_y - 4.0),
		])
		var tri_core := PackedVector2Array([
			Vector2(fx - 9.0, base_y - 4.0),
			Vector2(fx + sway * 0.6, base_y - flame_h * 0.58),
			Vector2(fx + 9.0, base_y - 4.0),
		])
		draw_colored_polygon(tri_outer, outer_flame)
		draw_colored_polygon(tri_core, core_flame)

	# 烤架铁网
	var grate_top: float = inner.position.y + inner.size.y * 0.16
	var grate_bot: float = inner.end.y - inner.size.y * 0.24
	for bar_i in range(5):
		var t: float = float(bar_i) / 4.0
		var gy: float = lerpf(grate_top, grate_bot, t)
		draw_line(Vector2(inner.position.x + 6.0, gy), Vector2(inner.end.x - 6.0, gy), Color("#4A3525", 0.78), 4.0)

	# 鼓风气流特效（扇风时从左下吹入炭火）
	if is_fanning or _puff_timer > 0.0:
		var alpha: float = 0.75 if is_fanning else (_puff_timer / 0.35) * 0.75
		for w_idx in range(3):
			var wy: float = inner.end.y - 24.0 - float(w_idx) * 20.0
			var shift: float = fmod(_anim_t * 220.0 + float(w_idx) * 40.0, 90.0)
			draw_line(
				Vector2(inner.position.x + 10.0 + shift, wy),
				Vector2(inner.position.x + 56.0 + shift, wy - 8.0),
				Color(1.0, 0.98, 0.88, alpha),
				4.5,
				true
			)

	# 3 根香喷喷大骨头
	var bone_y: float = (grate_top + grate_bot) * 0.5
	var bone_xs: Array[float] = [
		inner.position.x + inner.size.x * 0.20,
		inner.position.x + inner.size.x * 0.50,
		inner.position.x + inner.size.x * 0.80,
	]
	var bone_scale: float = clampf(inner.size.x / 680.0, 0.72, 1.25)
	for i in range(3):
		var flip_lift: float = sin((_flip_timer / 0.32) * PI) * 24.0 if _flip_timer > 0.0 and not bone_done[i] else 0.0
		var pos := Vector2(bone_xs[i], bone_y - flip_lift)
		_draw_savory_bone(pos, bone_scale, bone_progress[i] / 100.0, bone_done[i], i == active_bone_idx, bone_glazed_flash[i])


func _draw_savory_bone(center: Vector2, sc: float, prog: float, done: bool, is_active: bool, glaze_flash: float) -> void:
	var p: float = clampf(prog, 0.0, 1.0)
	var raw_col := Color("#F4DFC8")
	var mid_col := Color("#DA8345")
	var done_col := Color("#BA5226")
	var meat_col := raw_col.lerp(mid_col, minf(p * 1.8, 1.0)) if p < 0.55 else mid_col.lerp(done_col, (p - 0.55) / 0.45)
	if glaze_flash > 0.0:
		meat_col = meat_col.lerp(Color("#FFD15C"), glaze_flash * 0.55)

	var rot: float = -0.18 + (sin(_anim_t * 9.0) * 0.04 if is_active and not done else 0.0)
	draw_set_transform(center, rot, Vector2(sc, sc))

	# 选中烤制中的柔光圈
	if is_active and not done:
		var glow_col := Color("#FFE082", 0.36) if (heat >= SWEET_MIN and heat <= SWEET_MAX) else Color("#FFFFFF", 0.20)
		draw_circle(Vector2.ZERO, 66.0, glow_col)

	# 骨头两端球节
	var bone_white := Color("#FFF6E6")
	var ends: Array[Vector2] = [Vector2(-52, -14), Vector2(-52, 12), Vector2(52, -14), Vector2(52, 12)]
	for ep in ends:
		draw_circle(ep, 16.0, bone_white)
		draw_arc(ep, 16.0, 0.0, TAU, 18, OUTLINE, 3.5, true)

	# 骨杆
	draw_rect(Rect2(Vector2(-48, -11), Vector2(96, 22)), bone_white, true)
	draw_rect(Rect2(Vector2(-48, -11), Vector2(96, 22)), OUTLINE, false, 3.0)

	# 大块烤肉包裹在骨头中间
	var meat_rect := Rect2(Vector2(-38, -24), Vector2(76, 48))
	draw_rect(meat_rect, meat_col, true)
	draw_rect(meat_rect, OUTLINE, false, 4.0)
	# 烤痕斜纹
	if p > 0.25:
		var mark_a: float = clampf((p - 0.25) / 0.5, 0.0, 0.85)
		for g in range(-1, 2):
			var gx: float = float(g) * 20.0
			draw_line(Vector2(gx - 8.0, -18.0), Vector2(gx + 8.0, 18.0), Color("#4A3525", mark_a), 4.0, true)
	# 油亮高光
	draw_line(Vector2(-24.0, -13.0), Vector2(18.0, -13.0), Color(1.0, 0.96, 0.82, 0.65), 4.0, true)

	# 完成闪烁星光
	if done:
		for s in range(3):
			var ang: float = _anim_t * 2.5 + float(s) * TAU / 3.0
			var sp := Vector2(cos(ang) * 44.0, sin(ang) * 32.0)
			draw_circle(sp, 6.0, Color("#FFE47A"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 骨头下方独立熟度进度条
	var bar_w: float = 112.0 * sc
	var bar_h: float = 14.0
	var bar_pos := center + Vector2(-bar_w * 0.5, 52.0 * sc)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color("#FFF8EC"), true)
	var fill_col := Color("#5EB870") if done else Color("#F2A640")
	draw_rect(Rect2(bar_pos, Vector2(bar_w * p, bar_h)), fill_col, true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), OUTLINE, false, 2.5)


func _draw_heat_gauge(rect: Rect2) -> void:
	# 底槽
	draw_rect(rect, Color("#D8C7B4"), true)

	# 三色火候区间
	var cold_w: float = rect.size.x * (SWEET_MIN / 100.0)
	var sweet_w: float = rect.size.x * ((SWEET_MAX - SWEET_MIN) / 100.0)
	var hot_w: float = rect.size.x - cold_w - sweet_w

	draw_rect(Rect2(rect.position, Vector2(cold_w, rect.size.y)), Color("#9CB6C9"), true)
	draw_rect(Rect2(rect.position + Vector2(cold_w, 0.0), Vector2(sweet_w, rect.size.y)), Color("#F5C356"), true)
	draw_rect(Rect2(rect.position + Vector2(cold_w + sweet_w, 0.0), Vector2(hot_w, rect.size.y)), Color("#E06247"), true)

	# 黄金区边界高亮框
	draw_rect(Rect2(rect.position + Vector2(cold_w, 0.0), Vector2(sweet_w, rect.size.y)), Color("#FFF8EC"), false, 3.0)
	draw_rect(rect, OUTLINE, false, 3.5)

	# 实时炭火指针
	var pointer_x: float = rect.position.x + rect.size.x * clampf(heat / 100.0, 0.0, 1.0)
	var needle_top := Vector2(pointer_x, rect.position.y - 10.0)
	var needle_bot := Vector2(pointer_x, rect.end.y + 10.0)
	draw_line(needle_top, needle_bot, OUTLINE, 6.0, true)
	draw_circle(Vector2(pointer_x, rect.get_center().y), 11.0, Color("#FFF8EC"))
	draw_arc(Vector2(pointer_x, rect.get_center().y), 11.0, 0.0, TAU, 16, OUTLINE, 3.5, true)
