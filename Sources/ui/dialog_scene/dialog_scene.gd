class_name DialogScene
extends Control

signal dialog_finished

@export var dialogue_resource: DialogueResource
@export var dialogue_cue := "start"
@export var visuals: DialogVisuals

@onready var _background: TextureRect = %Background
@onready var _dialog_box: DialogBox = %DialogBox


func _ready() -> void:
	_dialog_box.dialog_finished.connect(_on_dialog_box_dialog_finished)
	_dialog_box.background_changed.connect(_on_dialog_box_background_changed)
	if dialogue_resource:
		_dialog_box.start_dialogue(dialogue_resource, visuals, dialogue_cue)
	else:
		hide()


## Dialogue Manager создаёт отдельный экземпляр при предпросмотре сценария.
func start(resource: DialogueResource, cue: String = "", extra_game_states: Array = []) -> void:
	dialog_finished.connect(queue_free, CONNECT_ONE_SHOT)
	show()
	_dialog_box.start_dialogue(resource, visuals, cue, extra_game_states)


func _on_dialog_box_dialog_finished() -> void:
	hide()
	dialog_finished.emit()


func _on_dialog_box_background_changed(key: String) -> void:
	if visuals and key in visuals.backgrounds:
		_background.texture = visuals.backgrounds[key]
