extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]

var destinations: Array[Vector2i] = []
var _start: Vector2i
var _previous: Dictionary[Vector2i, Vector2i] = {}


func _init(
	start: Vector2i, steps: int, bounds: Rect2i, blocked: Array[Vector2i], allies: Array[Vector2i]
) -> void:
	_start = start
	_previous[start] = start
	# Один слой поиска в ширину соответствует одному шагу пехоты.
	var frontier: Array[Vector2i] = [start]
	for step in steps:
		var next: Array[Vector2i] = []
		for cell in frontier:
			for direction in DIRECTIONS:
				var pos := cell + direction
				if not bounds.has_point(pos) or pos in _previous or pos in blocked:
					continue
				_previous[pos] = cell
				next.append(pos)
				if pos not in allies:
					destinations.append(pos)
		frontier = next


## Возвращает путь вместе со стартовой клеткой или пустой массив для недоступной цели.
func path_to(cell: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if cell in destinations:
		while cell != _start:
			path.push_front(cell)
			cell = _previous[cell]
		path.push_front(_start)
	return path
