extends SceneTree

const MovementRange := preload("res://battle/board/movement_range.gd")
const MeadowCrossroads := preload("res://battle/board/meadow_crossroads.gd")
const FIELD := preload("res://battle/board/meadow_crossroads.tscn")
const BLUE := preload("res://battle/units/infantry/infantry_blue.tscn")
const RED := preload("res://battle/units/infantry/infantry_red.tscn")
# Раскладка 01-meadow из generated_images/battlefields/layouts.json.
const LAYOUT := [
	"..R.FF..=..R....",
	"FF...F..=..RRFF.",
	".F....R.=FF...FF",
	"R...========....",
	"...F=...=..=.RR.",
	"=====RR.=F.=====",
	"..FF..===F...F..",
	".....F=...R...RF",
	"F..R..=.RR.FF..F",
]
const SIDES: Array[TileSet.CellNeighbor] = [
	TileSet.CELL_NEIGHBOR_TOP_SIDE,
	TileSet.CELL_NEIGHBOR_RIGHT_SIDE,
	TileSet.CELL_NEIGHBOR_BOTTOM_SIDE,
	TileSet.CELL_NEIGHBOR_LEFT_SIDE,
]

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	root.add_child(viewport)
	var field := FIELD.instantiate() as MeadowCrossroads
	viewport.add_child(field)
	var ground := field.get_node("%Ground") as TileMapLayer
	var roads := field.get_node("%Roads") as TileMapLayer
	var scenery := field.get_node("%Scenery") as TileMapLayer
	var bounds := Rect2i(0, 0, 16, 9)
	_check(ground.get_used_rect() == bounds, "Размер поля")
	_check(ground.tile_set.tile_size == Vector2i(240, 240), "Размер тайла")
	for y in LAYOUT.size():
		for x in LAYOUT[y].length():
			var pos := Vector2i(x, y)
			var key: String = LAYOUT[y][x]
			_check(ground.get_cell_atlas_coords(pos) == pos, "Трава %s" % pos)
			var road := roads.get_cell_tile_data(pos)
			_check((road != null) == (key == "="), "Дорога %s" % pos)
			if road:
				for side in SIDES:
					var other := roads.get_neighbor_cell(pos, side)
					var joined := (
						not bounds.has_point(other) or roads.get_cell_source_id(other) >= 0
					)
					_check((road.get_terrain_peering_bit(side) == 0) == joined, "Стык %s" % pos)
			var prop := scenery.get_cell_tile_data(pos)
			var terrain := str(prop.get_custom_data("terrain")) if prop else ""
			_check(terrain == {"F": "forest", "R": "rock"}.get(key, ""), "Ландшафт %s" % pos)

	_check_paths()
	await _check_layout(viewport, field, ground)
	await _check_dialogue(viewport, field, ground)
	await _check_turns(viewport, field, ground)
	await _check_full_round(viewport, field, ground)
	for team in [BLUE, RED]:
		_check_infantry(team, Vector2(ground.tile_set.tile_size))
	if not _failed:
		print("MeadowCrossroads OK")
	quit(1 if _failed else 0)


func _check_infantry(team: PackedScene, cell_size: Vector2) -> void:
	var unit := team.instantiate() as AnimatedSprite2D
	var frames := unit.sprite_frames
	var idle := frames.get_frame_texture(&"idle", 0) as AtlasTexture
	# В headless-тесте нет доступа к пикселям видеопамяти.
	var atlas := Image.new()
	if atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(idle.atlas.resource_path)) != OK:
		_check(false, "Атлас %s" % unit.name)
		unit.free()
		return
	var cell := Rect2(-cell_size / 2, cell_size)
	var count := 0
	for clip in frames.get_animation_names():
		if clip == &"idle":
			continue
		for i in frames.get_frame_count(clip):
			var frame := frames.get_frame_texture(clip, i) as AtlasTexture
			var rect := Rect2(atlas.get_region(Rect2i(frame.region)).get_used_rect())
			if rect.has_area():
				var start := (rect.position - frame.region.size / 2 + unit.offset) * unit.scale
				_check(
					cell.encloses(Rect2(start, rect.size * unit.scale)),
					"%s %s %d" % [unit.name, clip, i]
				)
			count += 1
	_check(count == 56, "Кадры %s" % unit.name)
	unit.free()


func _check_paths() -> void:
	var start := Vector2i.ZERO
	var ally := Vector2i(1, 0)
	var obstacle := Vector2i(3, 0)
	var moves := MovementRange.new(start, 6, Rect2i(0, 0, 8, 2), [obstacle], [ally])
	_check(moves.path_to(ally).is_empty(), "Нельзя остановиться на союзнике")
	_check(moves.path_to(Vector2i(2, 0)) == [start, ally, Vector2i(2, 0)], "Путь через своего")
	_check(moves.path_to(obstacle).is_empty(), "Препятствие закрыто")
	var path := moves.path_to(Vector2i(4, 0))
	_check(path.size() == 7 and obstacle not in path, "Обход за шесть шагов")
	for i in range(1, path.size()):
		_check(path[i].distance_squared_to(path[i - 1]) == 1, "Без диагоналей")
	_check(moves.path_to(Vector2i(5, 0)).is_empty(), "Семь шагов недоступны")
	_check(moves.path_to(Vector2i.LEFT).is_empty(), "Нельзя выйти за границы")


func _check_layout(viewport: SubViewport, field: Control, ground: TileMapLayer) -> void:
	var outer := field.get_node("%OuterGrass") as TileMapLayer
	var bar := field.get_node("%TurnBar") as Control
	var dialogue := field.get_node("MeadowOpeningDialog/DialogBox") as DialogBox
	var figure := dialogue.get_node("%Figure") as TextureRect
	var message := dialogue.get_node("%Message") as DialogueLabel
	for size: Vector2i in [Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(1920, 1080)]:
		viewport.size = size
		await process_frame
		_check(dialogue.size == Vector2(size), "Диалог занимает экран %s" % size)
		_check(figure.size.y > 0.9 * size.y, "Фигура во весь рост %s" % size)
		_check(figure.get_rect().end.y == size.y, "Фигура у нижнего края %s" % size)
		_check(not figure.get_rect().intersects(message.get_global_rect()), "Отступ %s" % size)
		var area := Rect2(Vector2.ZERO, Vector2(size.x, size.y - bar.size.y))
		var center := ground.to_global(Vector2(1920, 1080))
		_check(center.is_equal_approx(area.get_center()), "Центр %s" % size)
		_check(not outer.get_used_cells().is_empty(), "Поля %s" % size)
		_check(ground.get_used_rect() == Rect2i(0, 0, 16, 9), "Сетка %s" % size)
		for cell: Vector2i in [Vector2i.ZERO, Vector2i(15, 0), Vector2i(0, 8), Vector2i(15, 8)]:
			var point := ground.to_global(ground.map_to_local(cell))
			_check(area.has_point(point), "Видна клетка %s при %s" % [cell, size])


func _check_dialogue(viewport: SubViewport, field: MeadowCrossroads, ground: TileMapLayer) -> void:
	var scene := field.get_node("MeadowOpeningDialog") as DialogScene
	var box := scene.get_node("%DialogBox") as DialogBox
	var speaker := box.get_node("%Speaker") as Label
	var message := box.get_node("%Message") as DialogueLabel
	var figure := box.get_node("%Figure") as TextureRect
	var skip_button := box.get_node("%Skip") as Button
	var bar := field.get_node("%TurnBar") as Control
	var day := field.get_node("%Day") as Label
	var hint := field.get_node("%Hint") as Label
	var before := hint.text
	_check(scene.visible and not bar.visible, "Диалог до первого хода")
	_check(scene.find_children("*", "Button", true, false) == [skip_button], "Только пропуск")
	_check(
		figure.texture == preload("res://assets/figures/nika_vale_red.png"), "Ника в красной форме"
	)
	_check(figure.position.x == 0, "Фигура слева")
	_check(speaker.text == "Ника Вейл" and message.is_typing, "Первая реплика")
	var soldier := ground.to_global(ground.map_to_local(Vector2i(3, 3)))
	_click(viewport, soldier)
	_check(not message.is_typing and skip_button.visible, "Первый клик раскрывает реплику")
	_check(message.get_parsed_text().begins_with("Далия,"), "Ника обращается к Далии")
	_check(
		message.get_global_rect().end.y <= skip_button.get_global_rect().position.y, "Отступ текста"
	)
	_click(viewport, message.get_global_rect().get_center())
	_check(speaker.text == "Далия Райес" and message.is_typing, "Смена говорящего")
	_check(figure.texture == preload("res://assets/figures/dalia_reyes.png"), "Портрет Далии")
	_check(figure.get_rect().end.x == field.size.x, "Фигура справа")
	_press(viewport, &"ui_accept")
	_check(not message.is_typing and scene.visible, "Последняя реплика раскрылась")
	_click(viewport, message.get_global_rect().get_center())
	_check(not scene.visible and bar.visible and hint.text == before, "Клик не выбрал бойца")
	await process_frame
	_check(not is_instance_valid(scene), "Завершённый диалог удалён")

	field.show_dialog(field.opening_dialog)
	field.show_dialog(field.opening_dialog)
	await process_frame
	var skip := field.get_node("MeadowOpeningDialog/DialogBox/Skip") as Button
	_click(viewport, skip.get_global_rect().get_center())
	_check(bar.visible and day.text == "День 1", "Пропуск не завершает ход")
	await process_frame
	field.show_dialog(field.opening_dialog)
	_press(viewport, &"ui_cancel")
	_check(bar.visible and day.text == "День 1", "Esc закрывает диалог")
	await process_frame


func _press(viewport: SubViewport, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	viewport.push_input(event, true)
	event.pressed = false
	viewport.push_input(event, true)


func _check_turns(viewport: SubViewport, field: Control, ground: TileMapLayer) -> void:
	var red := field.get_node("%Red")
	var blue := field.get_node("%Blue")
	var end_turn := field.get_node("%EndTurn") as Button
	var day := field.get_node("%Day") as Label
	var hint := field.get_node("%Hint") as Label
	var soldier := red.get_child(1) as AnimatedSprite2D
	var enemy := blue.get_child(1) as AnimatedSprite2D
	var start := soldier.position
	var target := ground.map_to_local(Vector2i(9, 3))
	_check(red.get_child_count() == 5 and blue.get_child_count() == 5, "Пять на пять")
	_check(day.text == "День 1" and not end_turn.disabled, "Первый ход игрока")
	_click(viewport, ground.to_global(start))
	_click(viewport, ground.to_global(start), MOUSE_BUTTON_RIGHT)
	_click(viewport, ground.to_global(target))
	_check(not end_turn.disabled and soldier.position == start, "Отмена без траты хода")
	_click(viewport, ground.to_global(start))
	_click(viewport, ground.to_global(ground.map_to_local(Vector2i(6, 2))))
	_check(not end_turn.disabled, "Нельзя зайти на камни")
	var hover := InputEventMouseMotion.new()
	hover.position = ground.to_global(target)
	viewport.push_input(hover, true)
	_check("6 из 6" in hint.text, "Предпросмотр маршрута")
	_click(viewport, hover.position)
	_check(end_turn.disabled, "Во время перехода нельзя завершить ход")
	await create_timer(1.3).timeout
	_check(soldier.position == target and soldier.modulate != Color.WHITE, "Переход и затемнение")
	_click(viewport, ground.to_global(target))
	_click(viewport, ground.to_global(start))
	_check(not end_turn.disabled and soldier.position == target, "Нельзя ходить дважды")
	_click(viewport, end_turn.get_global_rect().get_center())
	_check(day.text == "День 2" and soldier.modulate == Color.WHITE, "Досрочная передача хода")
	var enemy_start := ground.map_to_local(Vector2i(12, 3))
	_check(enemy.position == enemy_start, "Синий остался на месте")
	_click(viewport, ground.to_global(target))
	_click(viewport, ground.to_global(enemy_start))
	_check(not end_turn.disabled and enemy.position == enemy_start, "Нельзя атаковать")
	_click(viewport, ground.to_global(start))
	await create_timer(1.3).timeout
	_check(soldier.position == start, "На следующий день можно снова двигаться")


func _check_full_round(viewport: SubViewport, field: Control, ground: TileMapLayer) -> void:
	var button := field.get_node("%EndTurn") as Button
	var turn := field.get_node("%Turn") as Label
	var red := field.get_node("%Red")
	_click(viewport, button.get_global_rect().get_center())
	for child in red.get_children():
		var unit := child as AnimatedSprite2D
		var target := ground.map_to_local(ground.local_to_map(unit.position) + Vector2i.RIGHT)
		_click(viewport, ground.to_global(unit.position))
		_click(viewport, ground.to_global(target))
		await create_timer(0.25).timeout
		_check(unit.position == target, "Ход %s" % unit.name)
	_check("0 из 5" in turn.text and not button.disabled, "Все бойцы сходили")
	_click(viewport, button.get_global_rect().get_center())
	_check("5 из 5" in turn.text, "Весь отряд готов")


func _click(viewport: SubViewport, point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = true
	viewport.push_input(event, true)
	event.pressed = false
	viewport.push_input(event, true)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)
