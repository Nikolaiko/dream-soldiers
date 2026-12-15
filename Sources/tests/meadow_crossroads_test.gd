extends SceneTree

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
	var field := FIELD.instantiate() as Control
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

	var outer := field.get_node("%OuterGrass") as TileMapLayer
	for size in [Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(1920, 1080)]:
		viewport.size = size
		await process_frame
		_check(field.get_global_rect().get_center() == Vector2(size) / 2, "Центр %s" % size)
		_check(
			outer.get_used_cells().is_empty() == (size == Vector2i(1920, 1080)), "Поля %s" % size
		)
		_check(ground.get_used_rect() == bounds, "Сетка %s" % size)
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


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)
