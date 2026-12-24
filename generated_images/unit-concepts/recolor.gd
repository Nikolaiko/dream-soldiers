extends SceneTree

## Экспортирует копии синих спрайтов с выбранным оттенком формы и брони.
const TEAM_BLUE := 222.0
const FILES := [
	"light_tank_01",
	"light_tank_02",
	"light_tank_03",
	"anti_tank_01",
	"anti_tank_02",
	"parts/noemi",
	"parts/priya",
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_valid_int() or not args[1].is_valid_identifier():
		printerr("Укажите оттенок в градусах и имя новой папки, например 350 red")
		quit(1)
		return

	var base := ProjectSettings.globalize_path(get_script().resource_path.get_base_dir())
	var output := base.path_join(args[1])
	if DirAccess.dir_exists_absolute(output):
		printerr("Папка уже существует, выберите другое имя.")
		quit(1)
		return

	var frames: Dictionary[String, Image] = {}
	for file: String in FILES:
		var frame := Image.load_from_file(base.path_join("blue/%s.png" % file))
		if frame == null or frame.is_empty():
			quit(1)
			return
		_recolor(frame, float(args[0]))
		frames[file] = frame

	var crew := Image.create_from_data(
		512, 512, false, Image.FORMAT_RGBA8, frames["parts/noemi"].get_data()
	)
	crew.blend_rect(frames["parts/priya"], Rect2i(0, 0, 512, 512), Vector2i.ZERO)
	frames["anti_tank_03"] = crew

	if DirAccess.make_dir_recursive_absolute(output.path_join("parts")) != OK:
		quit(1)
		return
	for file: String in frames:
		if frames[file].save_png(output.path_join(file + ".png")) != OK:
			quit(1)
			return
	print(output)
	quit()


func _recolor(frame: Image, hue: float) -> void:
	var area := frame.get_used_rect()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var color := frame.get_pixel(x, y)
			var degrees := color.h * 360.0
			if color.a == 0.0 or degrees < 165.0 or degrees > 258.0 or color.s < 0.12:
				continue
			# Оставляем нейтральные детали и плавный переход на краю ткани.
			var weight := smoothstep(0.12, 0.35, color.s) * smoothstep(0.05, 0.18, color.v)
			var offset := (degrees - TEAM_BLUE) * 0.32
			var target := Color.from_hsv(
				fposmod(hue + offset, 360.0) / 360.0, color.s, color.v, color.a
			)
			frame.set_pixel(x, y, color.lerp(target, weight))
