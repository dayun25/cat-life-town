extends Node2D

# Color and shape both identify the souvenir, even when seen from the reversed side.
const NAMES := {"bell":"金铃铛", "bow":"红领结", "flower":"小花瓣", "crown":"小皇冠"}
const INK := Color("#63371E")
var kind := ""


func wear(value: String) -> void:
	kind = value
	queue_redraw()


func _draw() -> void:
	match kind:
		"bell":
			draw_line(Vector2(-12, -6), Vector2(7, -6), Color("#9D4233"), 6, true)
			draw_circle(Vector2.ZERO, 9, INK)
			draw_circle(Vector2.ZERO, 7, Color("#FFD657"))
			draw_circle(Vector2(-2,-2), 2, Color.WHITE)
			draw_circle(Vector2(0,4), 2, INK)
		"flower":
			for n in range(5):
				var point := Vector2.UP.rotated(n * TAU / 5) * 6
				draw_circle(point, 6, INK)
				draw_circle(point, 4.8, Color("#FF99AC"))
			draw_circle(Vector2.ZERO, 5, Color("#FFD256"))
		"bow":
			for direction in [-1,1]:
				var tri := PackedVector2Array([Vector2(0,0),Vector2(14*direction,-9),Vector2(14*direction,9),Vector2.ZERO])
				draw_colored_polygon(tri, Color("#EE4942"))
				draw_polyline(tri, INK, 2.2, true)
			draw_circle(Vector2.ZERO, 5, INK)
			draw_circle(Vector2.ZERO, 3.5, Color("#FF9484"))
		"crown":
			var crown := PackedVector2Array([Vector2(-10,1),Vector2(-15,-14),Vector2(-6,-7),Vector2(0,-19),Vector2(6,-7),Vector2(15,-14),Vector2(10,1),Vector2(-10,1)])
			draw_colored_polygon(crown, Color("#FFCB50"))
			draw_polyline(crown, INK, 2.2, true)
			draw_circle(Vector2(0,-5), 3, Color("#F26E5D"))
