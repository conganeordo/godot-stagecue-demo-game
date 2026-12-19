class_name NovelPlaybackClock
extends RefCounted
## Owns reveal cadence, rich-text holds, and the automatic advance timer.
## The player decides whether the current session is allowed to tick.
enum { NO_CHANGE, REVEALED, AUTO_ADVANCE }

var timer := 0.0
var typing := 0.0
var pause_cursor := 0
var pause_seconds := 0.0

func step(words: RichTextLabel, pauses: Array, delta: float, automatic: bool) -> int:
	if words.visible_characters >= 0:
		if pause_seconds > 0.0:
			pause_seconds = maxf(0.0,pause_seconds-delta)
			return NO_CHANGE
		typing += delta * 31.0
		if pause_cursor < pauses.size() and typing >= int(pauses[pause_cursor].at):
			typing = float(pauses[pause_cursor].at)
			pause_seconds = float(pauses[pause_cursor].seconds)
			pause_cursor += 1
		words.visible_characters = int(typing)
		if pause_seconds <= 0.0 and int(typing) >= words.get_total_character_count():
			words.visible_characters = -1
			return REVEALED
	elif automatic:
		timer += delta
		if timer >= 0.85 + minf(words.get_total_character_count() * 0.025,2.0):
			return AUTO_ADVANCE
	return NO_CHANGE
