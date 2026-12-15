extends Control

@onready var _ground: TileMapLayer = %Ground
@onready var _roads: TileMapLayer = %Roads
@onready var _outer_grass: TileMapLayer = %OuterGrass
@onready var _outer_roads: TileMapLayer = %OuterRoads


func _ready() -> void:
	get_viewport().size_changed.connect(_refresh_margins)
	_refresh_margins()


func _refresh_margins() -> void:
	_outer_grass.clear()
	_outer_roads.clear()
	var field := _ground.get_used_rect()
	var cell := size / Vector2(field.size)
	var margin := Vector2i(((get_viewport_rect().size - size) / (2 * cell)).ceil())
	if margin == Vector2i.ZERO:
		return

	# Декорации за границей карты не входят в игровую сетку.
	var visible_cells := field.grow_individual(margin.x, margin.y, margin.x, margin.y)
	for y in range(visible_cells.position.y, visible_cells.end.y):
		for x in range(visible_cells.position.x, visible_cells.end.x):
			var pos := Vector2i(x, y)
			if not field.has_point(pos):
				_extend_edge(pos, field)


func _extend_edge(pos: Vector2i, field: Rect2i) -> void:
	var local := pos - field.position
	var source := Vector2i(posmod(local.x, field.size.x * 2), posmod(local.y, field.size.y * 2))
	var flip := 0
	if source.x >= field.size.x:
		source.x = field.size.x * 2 - 1 - source.x
		flip |= TileSetAtlasSource.TRANSFORM_FLIP_H
	if source.y >= field.size.y:
		source.y = field.size.y * 2 - 1 - source.y
		flip |= TileSetAtlasSource.TRANSFORM_FLIP_V
	source += field.position
	_outer_grass.set_cell(
		pos, _ground.get_cell_source_id(source), _ground.get_cell_atlas_coords(source), flip
	)

	# Все четыре выезда заканчиваются прямыми участками.
	var edge := pos.clamp(field.position, field.end - Vector2i.ONE)
	if _roads.get_cell_source_id(edge) != -1:
		_outer_roads.set_cell(
			pos, _roads.get_cell_source_id(edge), _roads.get_cell_atlas_coords(edge)
		)
