class_name ControlsScreen
extends Control

signal back_requested

@onready var _back_button: Button = %Back


func _ready() -> void:
	_back_button.pressed.connect(back_requested.emit)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"toggle_controls"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
