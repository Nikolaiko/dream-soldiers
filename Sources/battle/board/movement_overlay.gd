extends Node2D

const MovementRange := preload("res://battle/board/movement_range.gd")
const GOLD := Color("#ffe393")
const OUTLINE := Color("#94323b3a")

var _cell_size: Vector2
var _origin: Vector2
var _moves: MovementRange
var _route := PackedVector2Array()


func show_range(origin: Vector2, cell_size: Vector2, moves: MovementRange) -> void:
	_origin = origin
	_cell_size = cell_size
	_moves = moves
	_route.clear()
	queue_redraw()


func show_path(path: Array[Vector2i]) -> void:
	_route.clear()
	for cell in path:
		_route.append(_center(cell))
	queue_redraw()


func clear() -> void:
	_moves = null
	_route.clear()
	queue_redraw()


func _center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * _cell_size


func _draw() -> void:
	if not _moves:
		return
	for cell in _moves.destinations:
		var rect := Rect2(_center(cell) - _cell_size / 2, _cell_size).grow(-5)
		draw_rect(rect, Color(0.86, 0.98, 1, 0.28))
		draw_rect(rect, Color(1, 1, 1, 0.88), false, 5)
	for corner: Vector2 in [Vector2.ONE, -Vector2.ONE, Vector2(1, -1), Vector2(-1, 1)]:
		var p := _origin + corner * (_cell_size / 2 - Vector2(10, 10))
		var bracket := PackedVector2Array(
			[p - Vector2(corner.x * 58, 0), p, p - Vector2(0, corner.y * 58)]
		)
		draw_polyline(bracket, OUTLINE, 25, true)
		draw_polyline(bracket, GOLD, 15, true)
	if _route.size() < 2:
		return
	var end := _route[-1]
	draw_rect(Rect2(end - _cell_size / 2, _cell_size).grow(-6), GOLD, false, 12)
	var direction := _route[-2].direction_to(end)
	var side := direction.orthogonal() * 45
	var tip := end + direction * 38
	var base := end - direction * 29
	var arrow := PackedVector2Array([base + side, tip, base - side])
	draw_polyline(_route, OUTLINE, 36, true)
	draw_polyline(arrow, OUTLINE, 17, true)
	draw_polyline(_route, Color.WHITE, 20, true)
	draw_colored_polygon(arrow, Color.WHITE)
