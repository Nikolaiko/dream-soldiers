extends Control

const EDGE := 12.0


func _draw() -> void:
	var top := Color("#214c70ed")
	var bottom := Color("#132f50f5")
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([top, top, bottom, bottom])
	)
	var height := (size.y - EDGE) / 3.0
	var width := height * 1.15
	for row in 3:
		for col in range(-1, ceili(size.x / width)):
			var x := (col + 0.5 * (row % 2)) * width
			var a := Vector2(x, EDGE + row * height)
			var b := a + Vector2(width, 0)
			var c := a + Vector2(width * 0.5, height)
			var alpha := 0.035 + 0.025 * posmod(col * 7 + row, 3)
			draw_colored_polygon(PackedVector2Array([a, b, c]), Color(0.6, 0.87, 1, alpha))
	draw_rect(Rect2(0, 0, size.x, EDGE), Color.WHITE)
