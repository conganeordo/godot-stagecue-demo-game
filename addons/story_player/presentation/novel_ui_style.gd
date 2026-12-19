class_name NovelUIStyle
extends RefCounted

const PLAYBACK_TARGET := 44.0
const CONTROL_TEXT := 16
const CONTROL_ROW := 42.0
const OVERLAY_HEADING := 20
const READING_BODY := 18
const METRO_BAR_HEIGHT := 64.0

static func panel(tint: Color, border: Color, radius: int, x: int = 16, y: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = tint
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = x
	box.content_margin_right = x
	box.content_margin_top = y
	box.content_margin_bottom = y
	return box

static func button(control: Button, accent: Color, filled: bool = false, radius: int = 7) -> void:
	var line := Color("#84a6b350")
	var dark := Color("#101b25e8")
	control.add_theme_stylebox_override("normal", panel(accent if filled else dark, line, radius, 15, 8))
	control.add_theme_stylebox_override("hover", panel(accent.lightened(0.17) if filled else dark.lightened(0.105), accent, radius, 15, 8))
	control.add_theme_stylebox_override("pressed", panel(accent.darkened(0.16) if filled else Color("#38515a"), accent, radius, 15, 8))
	var focus := panel(Color.TRANSPARENT, accent.lightened(0.3), radius, 15, 8)
	focus.set_border_width_all(2)
	control.add_theme_stylebox_override("focus", focus)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		control.add_theme_color_override(state, Color("#152228") if filled else Color("#e6eee9"))
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND