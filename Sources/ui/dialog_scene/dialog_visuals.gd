class_name DialogVisuals
extends Resource

## Ключ — значение тега [#bg=...]. Без тега сохраняется предыдущий фон.
@export var backgrounds: Dictionary[String, Texture2D] = {}
## Ключ — имя персонажа или «Имя:эмоция» для тега [#figure=эмоция].
@export var figures: Dictionary[String, Texture2D] = {}


func get_figure(character: String, emotion: String) -> Texture2D:
	var key: String = "%s:%s" % [character, emotion]
	if not emotion.is_empty() and key in figures:
		return figures[key]
	return figures.get(character)
