class_name TitleScreen
extends Control

signal start_requested
signal continue_requested
signal controls_requested
signal quit_requested

@export var backgrounds: Array[Texture2D] = []

@onready var _background: TextureRect = %Background
@onready var _start_button: TextureButton = %Start
@onready var _continue_button: TextureButton = %Continue
@onready var _quit_button: TextureButton = %Quit


func _ready() -> void:
	if not backgrounds.is_empty():
		_background.texture = backgrounds.pick_random()
	_start_button.pressed.connect(start_requested.emit)
	_continue_button.pressed.connect(continue_requested.emit)
	_quit_button.pressed.connect(quit_requested.emit)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_controls"):
		get_viewport().set_input_as_handled()
		controls_requested.emit()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		quit_requested.emit()
