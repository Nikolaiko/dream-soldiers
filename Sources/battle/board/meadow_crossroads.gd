extends Control

const MovementRange := preload("res://battle/board/movement_range.gd")
const MovementOverlay := preload("res://battle/board/movement_overlay.gd")
const STEPS := 6
const STEP_SECONDS := 0.18
const WALK := {
	Vector2i.RIGHT: &"move_right",
	Vector2i.LEFT: &"move_left",
	Vector2i.UP: &"move_up",
	Vector2i.DOWN: &"move_down",
}

@export var opening_dialog: PackedScene

var _dialog: DialogScene
var _day := 1
var _allies: Dictionary[Vector2i, AnimatedSprite2D] = {}
var _blocked: Array[Vector2i] = []
var _spent: Array[AnimatedSprite2D] = []
var _selected: AnimatedSprite2D
var _moves: MovementRange
var _moving := false
var _hover := Vector2i(-1, -1)

@onready var _board: Node2D = %Board
@onready var _ground: TileMapLayer = %Ground
@onready var _roads: TileMapLayer = %Roads
@onready var _scenery: TileMapLayer = %Scenery
@onready var _outer_grass: TileMapLayer = %OuterGrass
@onready var _outer_roads: TileMapLayer = %OuterRoads
@onready var _overlay: MovementOverlay = %MovementOverlay
@onready var _bar: ColorRect = %TurnBar
@onready var _day_label: Label = %Day
@onready var _turn: Label = %Turn
@onready var _hint: Label = %Hint
@onready var _end_turn: Button = %EndTurn


func _ready() -> void:
	for child in %Red.get_children():
		var unit := child as AnimatedSprite2D
		_allies[_ground.local_to_map(unit.position)] = unit
	for child in %Blue.get_children():
		var enemy := child as AnimatedSprite2D
		_blocked.append(_ground.local_to_map(enemy.position))
	for cell in _scenery.get_used_cells():
		if _scenery.get_cell_tile_data(cell).get_custom_data("terrain") == "rock":
			_blocked.append(cell)
	_end_turn.pressed.connect(_on_end_turn_pressed)
	_bar.mouse_entered.connect(_on_turn_bar_mouse_entered)
	resized.connect(_refresh_margins)
	_refresh_margins()
	_update_turn()
	if opening_dialog:
		show_dialog(opening_dialog)


func _unhandled_input(event: InputEvent) -> void:
	if _moving or _dialog:
		return
	if event.is_action_pressed(&"ui_cancel") and _selected:
		_clear_selection()
	elif event is InputEventMouseMotion and _selected:
		_preview(_cell_at(event.position))
		return
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_click(_cell_at(event.position))
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_clear_selection()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func show_dialog(scene: PackedScene) -> void:
	if _dialog:
		return
	_dialog = scene.instantiate() as DialogScene
	_dialog.dialog_finished.connect(_on_dialog_finished)
	_bar.hide()
	add_child(_dialog)


func _on_dialog_finished() -> void:
	_dialog.queue_free()
	_dialog = null
	_bar.show()


func _cell_at(point: Vector2) -> Vector2i:
	return _ground.local_to_map(_ground.make_canvas_position_local(point))


func _click(cell: Vector2i) -> void:
	if cell in _allies:
		var unit := _allies[cell]
		if unit == _selected:
			_clear_selection()
		elif unit not in _spent:
			_selected = unit
			_moves = MovementRange.new(
				cell, STEPS, _ground.get_used_rect(), _blocked, _allies.keys()
			)
			_overlay.show_range(unit.position, Vector2(_ground.tile_set.tile_size), _moves)
			_hover = cell
			_show_move_hint()
	elif _selected:
		var path := _moves.path_to(cell)
		if not path.is_empty():
			_move(_selected, path)


func _preview(cell: Vector2i) -> void:
	if cell == _hover:
		return
	_hover = cell
	var path := _moves.path_to(cell)
	_overlay.show_path(path)
	_show_move_hint(path.size() - 1)


func _on_turn_bar_mouse_entered() -> void:
	if _selected:
		_preview(Vector2i(-1, -1))


func _show_move_hint(steps: int = 0) -> void:
	var action := "Выберите клетку  ·  До %d шагов" % STEPS
	if steps > 0:
		action = "Перейти  ·  Шагов %d из %d" % [steps, STEPS]
	_hint.text = action + "     ПКМ — отмена"


func _clear_selection() -> void:
	_selected = null
	_moves = null
	_overlay.clear()
	_update_turn()


func _move(unit: AnimatedSprite2D, path: Array[Vector2i]) -> void:
	_moving = true
	_end_turn.disabled = true
	_clear_selection()
	_hint.text = "Боец перемещается"
	unit.z_index = 1
	unit.flip_h = false
	for i in range(1, path.size()):
		var direction := path[i] - path[i - 1]
		var clip: StringName = WALK[direction]
		unit.play(clip)
		var tween := create_tween()
		tween.tween_property(unit, "position", _ground.map_to_local(path[i]), STEP_SECONDS)
		await tween.finished
	unit.play(&"idle")
	unit.z_index = 0
	unit.modulate = Color(0.52, 0.52, 0.52)
	_allies.erase(path[0])
	_allies[path[-1]] = unit
	_spent.append(unit)
	_moving = false
	_end_turn.disabled = false
	_update_turn()


func _on_end_turn_pressed() -> void:
	if _moving:
		return
	# Синие пока пропускают свою фазу целиком.
	_day += 1
	for unit in _spent:
		unit.modulate = Color.WHITE
	_spent.clear()
	_clear_selection()
	_hint.text = "Синие пропустили ход  ·  Выберите бойца"


func _update_turn() -> void:
	var ready_count := _allies.size() - _spent.size()
	_day_label.text = "День %d" % _day
	_turn.text = "Ваш ход   ·   Готовы %d из %d" % [ready_count, _allies.size()]
	_hint.text = "Выберите красного бойца" if ready_count else "Все бойцы сходили"


func _refresh_margins() -> void:
	_outer_grass.clear()
	_outer_roads.clear()
	var field := _ground.get_used_rect()
	var area := size - Vector2(0, _bar.size.y)
	var board_size := Vector2(field.size * _ground.tile_set.tile_size)
	var fit := area / board_size
	_board.scale = Vector2.ONE * minf(fit.x, fit.y)
	_board.position = (area - board_size * _board.scale) / 2
	var cell := Vector2(_ground.tile_set.tile_size) * _board.scale
	var margin := Vector2i((_board.position / cell).ceil())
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
