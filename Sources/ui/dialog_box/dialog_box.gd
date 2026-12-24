class_name DialogBox
extends Control

signal dialog_finished
signal background_changed(key: String)

var _resource: DialogueResource
var _states: Array = []
var _visuals: DialogVisuals
var _line: DialogueLine

@onready var _figure: TextureRect = %Figure
@onready var _dialogue_text: VBoxContainer = %DialogueText
@onready var _speaker: Label = %Speaker
@onready var _message: DialogueLabel = %Message
@onready var _responses: DialogueResponsesMenu = %Responses
@onready var _skip: Button = %Skip


func _ready() -> void:
	_message.finished_typing.connect(_on_message_finished_typing)
	_responses.response_selected.connect(_on_responses_response_selected)
	resized.connect(_layout_line)
	hide()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_advance()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_advance()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_skip_dialogue()


func start_dialogue(
	resource: DialogueResource,
	visuals: DialogVisuals = null,
	cue: String = "start",
	extra_game_states: Array = []
) -> void:
	if _resource:
		return
	_resource = resource
	_visuals = visuals
	_states = extra_game_states
	_show_line(cue)


func _show_line(cue: String) -> void:
	_line = null
	_responses.hide()
	_skip.disabled = true
	_line = await _resource.get_next_dialogue_line(cue, _states)
	if not _line:
		_resource = null
		_states = []
		hide()
		dialog_finished.emit()
		return

	if _line.has_tag("bg"):
		background_changed.emit(_line.get_tag_value("bg"))
	_skip.disabled = false
	_speaker.text = tr(_line.character, "dialogue")
	_figure.texture = null
	if _visuals:
		_figure.texture = _visuals.get_figure(_line.character, _line.get_tag_value("figure"))
	_figure.visible = _figure.texture != null
	_layout_line()
	show()
	_message.dialogue_line = _line
	_message.scroll_to_line(0)
	_message.type_out()


func _layout_line() -> void:
	if not _line:
		return
	var on_right := _line.has_tag("right")
	var width := minf(size.x * 0.39, size.y * 0.64)
	_figure.size = Vector2(width, width * 1.5)
	_figure.position = Vector2(size.x - width if on_right else 0.0, size.y - _figure.size.y)
	var inset := width + 24 if _figure.texture else 72.0
	var text_width := minf(1040, size.x - inset - 80)
	_dialogue_text.size.x = text_width
	_dialogue_text.position.x = size.x - inset - text_width if on_right else inset
	_speaker.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_RIGHT if on_right else HORIZONTAL_ALIGNMENT_LEFT
	)


func _advance() -> void:
	if not _line or _responses.visible:
		return
	if _message.is_typing:
		_message.skip_typing()
	else:
		_show_line(_line.next_id)


func _on_message_finished_typing() -> void:
	if not _line:
		return
	if not _line.responses.is_empty():
		_responses.responses = _line.responses
		_responses.show()
		_responses.focus_first_item()


func _on_responses_response_selected(response: DialogueResponse) -> void:
	_show_line(response.next_id)


func _skip_dialogue() -> void:
	if _line:
		_show_line(DMConstants.ID_END_CONVERSATION)
