extends Node2D

## 2.5D 街景装饰物节点（鱼形喷泉、东侧断桥、小树花丛、复古路灯、木长椅与纸箱）
## 挂载于 YSortObjects 内，自动与建筑和散步小猫做前后遮挡。

const TEXTURE_DIR := "res://assets/textures/props/"
const PROP_FX_SCRIPT := preload("res://world/scenery_prop_fx.gd")

var prop_id: String = ""
var _sprite: Sprite2D
var _fx_node: Node2D
var _shadow_radius: float = 28.0
var _show_shadow: bool = true


func setup(p_id: String, world_pos: Vector2, sprite_scale: float = 0.42, bottom_offset_y: float = 16.0, shadow_r: float = 34.0, show_shadow: bool = true) -> void:
	prop_id = p_id
	position = world_pos
	_shadow_radius = shadow_r
	_show_shadow = show_shadow

	if _sprite != null and is_instance_valid(_sprite):
		_sprite.queue_free()
		_sprite = null

	var tex_size := Vector2(512.0, 512.0)
	var tex_path := "%s%s.png" % [TEXTURE_DIR, prop_id]
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			tex_size = tex.get_size()
			_sprite = Sprite2D.new()
			_sprite.texture = tex
			_sprite.centered = false
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			_sprite.offset = Vector2(-tex_size.x * 0.5, -(tex_size.y - 16.0))
			_sprite.position = Vector2(0.0, bottom_offset_y)
			_sprite.scale = Vector2(sprite_scale, sprite_scale)
			add_child(_sprite)

	if _fx_node != null and is_instance_valid(_fx_node):
		_fx_node.queue_free()
		_fx_node = null
	if PROP_FX_SCRIPT.supports_prop(prop_id):
		_fx_node = PROP_FX_SCRIPT.new()
		add_child(_fx_node)
		_fx_node.call("setup", prop_id, sprite_scale, bottom_offset_y, tex_size)
	queue_redraw()


func _exit_tree() -> void:
	_sprite = null
	_fx_node = null


func _draw() -> void:
	if not _show_shadow:
		return
	draw_set_transform(Vector2(0.0, 4.0), 0.0, Vector2(1.25, 0.52))
	draw_circle(Vector2.ZERO, _shadow_radius, Color("#4A3525", 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
