extends Node

## Новый экран уже в дереве. При плавном переходе он ещё закрыт затемнением.
signal scene_opened(scene: Node)

const FADE_DURATION := 0.35

var _container: Node
var _current_scene: Node
var _pending_scene: Node

@onready var _fade_rect: ColorRect = %FadeRect


func _exit_tree() -> void:
	if is_instance_valid(_pending_scene) and not _pending_scene.get_parent():
		_pending_scene.free()


func setup(container: Node) -> void:
	_container = container


func fast_go_to(scene: Node) -> void:
	if _begin_transition(scene):
		_replace_scene()
		_pending_scene = null


func go_to(scene: Node) -> void:
	if not _begin_transition(scene):
		return

	var tree := get_tree()
	var was_paused := tree.paused
	tree.paused = true
	_fade_rect.show()
	await _fade_to(1.0)
	_replace_scene()
	await _fade_to(0.0)
	_fade_rect.hide()
	tree.paused = was_paused
	_pending_scene = null


func _begin_transition(scene: Node) -> bool:
	if not is_instance_valid(scene) or scene.get_parent() or scene.is_queued_for_deletion():
		push_error("SceneRouter ожидает новый экземпляр сцены без родителя.")
		return false

	# Роутер принимает владение экземпляром, даже если запрос пришёл во время перехода.
	if _pending_scene != null:
		if scene != _pending_scene:
			scene.queue_free()
		return false

	if not is_instance_valid(_container):
		push_error("Перед открытием экрана вызовите SceneRouter.setup().")
		scene.queue_free()
		return false

	_pending_scene = scene
	return true


func _replace_scene() -> void:
	# За время затемнения главная сцена могла закрыться.
	if not is_instance_valid(_container) or not _container.is_inside_tree():
		_pending_scene.queue_free()
		return

	if is_instance_valid(_current_scene):
		_container.remove_child(_current_scene)
		_current_scene.queue_free()

	_current_scene = _pending_scene
	_container.add_child(_current_scene)
	scene_opened.emit(_current_scene)


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade_rect, "color:a", alpha, FADE_DURATION)
	await tween.finished
