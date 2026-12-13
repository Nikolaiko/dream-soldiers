extends SceneTree

const Router := preload("res://autoload/scene_router/scene_router.gd")

var _opened: Array[StringName] = []
var _failed := false
var _fade: ColorRect


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var router := root.get_node("SceneRouter") as Router
	_fade = router.get_node("%FadeRect") as ColorRect
	router.scene_opened.connect(_on_scene_opened)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed

	var container := current_scene.get_node("%SceneContainer")
	var title := container.get_child(0)
	_check(title is TitleScreen and not _fade.visible and not paused, "Мгновенный старт")

	_press(KEY_F1)
	_check(paused and _fade.visible and title.is_inside_tree(), "Начало затемнения")
	var duplicate := Node.new()
	router.go_to(duplicate)
	_press(KEY_F1)
	await create_timer(2.0 * Router.FADE_DURATION + 0.1).timeout
	_check(not is_instance_valid(duplicate), "Повторный запрос освобождён")
	_check(not is_instance_valid(title), "Старый экран освобождён")
	_check(container.get_child(0) is ControlsScreen, "Открыто управление")
	_check(not paused and not _fade.visible, "Ввод разблокирован")

	_press(KEY_ESCAPE)
	await create_timer(2.0 * Router.FADE_DURATION + 0.1).timeout
	_check(container.get_child(0) is TitleScreen, "Возврат по Esc")
	_check(_opened == [&"TitleScreen", &"ControlsScreen", &"TitleScreen"], "Порядок экранов")

	paused = true
	await router.go_to(Node.new())
	_check(paused and not _fade.visible, "Исходная пауза сохранена")
	paused = false
	if not _failed:
		print("SceneRouter OK")
	quit(1 if _failed else 0)


func _on_scene_opened(scene: Node) -> void:
	_check(scene.is_node_ready() and scene.get_parent().get_child_count() == 1, "Один экран")
	if not _opened.is_empty():
		_check(paused and _fade.visible and is_equal_approx(_fade.color.a, 1.0), "Смена в темноте")
	_opened.append(scene.name)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true
