class_name NovelToolbarConfig
extends Resource

const DEFAULT := ["skip", "speed", "history", "auto"]

## Visibility and order of the primary controls. Omit IDs to hide them from the
## reading view, but all commands remain available in More.
@export var main_actions := PackedStringArray(DEFAULT)

func visible_actions() -> Array[String]:
	var result: Array[String] = []
	for key: String in main_actions:
		if key in DEFAULT and not result.has(key):
			result.append(key)
	return result