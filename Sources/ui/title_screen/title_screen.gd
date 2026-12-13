class_name TitleScreen
extends Control

signal controls_requested
signal fullscreen_requested
signal quit_requested

@onready var _controls_button: Button = %Controls
@onready var _fullscreen_button: Button = %ToggleFullscreen
@onready var _quit_button: Button = %Quit


func _ready() -> void:
	_controls_button.pressed.connect(controls_requested.emit)
	_fullscreen_button.pressed.connect(fullscreen_requested.emit)
	_quit_button.pressed.connect(quit_requested.emit)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_controls"):
		get_viewport().set_input_as_handled()
		controls_requested.emit()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		quit_requested.emit()
