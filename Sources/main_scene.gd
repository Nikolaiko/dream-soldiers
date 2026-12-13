extends Node

const TITLE_SCREEN := preload("res://ui/title_screen/title_screen.tscn")
const CONTROLS_SCREEN := preload("res://ui/controls_screen/controls_screen.tscn")


func _ready() -> void:
	SceneRouter.setup(%SceneContainer)
	SceneRouter.scene_opened.connect(_on_scene_opened)
	SceneRouter.fast_go_to(TITLE_SCREEN.instantiate())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_fullscreen"):
		get_viewport().set_input_as_handled()
		_toggle_fullscreen()


func _on_scene_opened(scene: Node) -> void:
	if scene is TitleScreen:
		scene.controls_requested.connect(_open_controls)
		scene.fullscreen_requested.connect(_toggle_fullscreen)
		scene.quit_requested.connect(get_tree().quit)
	elif scene is ControlsScreen:
		scene.back_requested.connect(_open_title)


func _open_controls() -> void:
	SceneRouter.go_to(CONTROLS_SCREEN.instantiate())


func _open_title() -> void:
	SceneRouter.go_to(TITLE_SCREEN.instantiate())


func _toggle_fullscreen() -> void:
	var window := get_window()
	if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		window.mode = Window.MODE_WINDOWED
	else:
		window.mode = Window.MODE_FULLSCREEN
