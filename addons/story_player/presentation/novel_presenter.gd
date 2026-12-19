class_name NovelPresenter
extends Control

signal continued
signal selected(index: int)

const AMBER := Color("#edc996")
const BONE := Color("#f5f0e7")
const MINT := Color("#91e1dc")
const METRO := Color("#122c38")

var body: PanelContainer
var box: VBoxContainer
var bar: HBoxContainer
var speaker: Label
var words: RichTextLabel
var actions: GridContainer
var proceed: Button
var shade: TextureRect
var style := "日式"
var light_face: SystemFont
var display_name := ""
var options: Array = []
var _choice_epoch := 0
var _reflow_queued := false
@export_range(0.85,1.35,0.05) var reading_scale := 1.0
@export_range(0.80,1.25,0.05) var spacing_scale := 1.0
var name_face: SystemFont
var cinema_shade: ShaderMaterial
var reveal: Tween
var last_copy := ""

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	name_face = SystemFont.new()
	name_face.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "PingFang SC", "Yu Gothic UI", "Malgun Gothic"])
	name_face.font_weight = 600
	light_face = SystemFont.new()
	light_face.font_names = PackedStringArray(["Microsoft YaHei UI Light", "Noto Sans CJK SC", "Microsoft YaHei UI"])
	light_face.font_weight = 300
	cinema_shade = ShaderMaterial.new()
	cinema_shade.shader = preload("res://addons/story_player/presentation/novel_cinema_shade.gdshader")
	shade = TextureRect.new()
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	body = PanelContainer.new()
	body.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(body)
	box = VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_child(box)
	bar = HBoxContainer.new()
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(bar)
	speaker = Label.new()
	speaker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speaker.mouse_filter = MOUSE_FILTER_IGNORE
	bar.add_child(speaker)
	words = RichTextLabel.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.fit_content = false
	words.scroll_active = true
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_color_override("default_color", BONE)
	words.add_theme_color_override("font_shadow_color", Color("#000000d0"))
	words.add_theme_constant_override("shadow_offset_y", 2)
	words.add_theme_constant_override("shadow_offset_x", 0)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(words)
	actions = GridContainer.new()
	actions.mouse_filter = MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("v_separation", 7)
	actions.add_theme_constant_override("h_separation", 8)
	add_child(actions)
	proceed = Button.new()
	proceed.custom_minimum_size = Vector2.ONE * NovelUIStyle.PLAYBACK_TARGET
	proceed.tooltip_text = "继续"
	proceed.accessibility_name = "继续"
	proceed.pressed.connect(func() -> void: continued.emit())
	add_child(proceed)
	resized.connect(_schedule_layout)
	set_style("日式")

func show_line(name_text: String, value: String) -> void:
	clear_choices()
	var changed := last_copy != value
	last_copy = value
	display_name = name_text
	speaker.text = name_text
	words.bbcode_enabled = false
	words.text = value
	words.scroll_to_line(0)
	proceed.show()
	if style == "极简" and changed:
		_soften(body, 0.70, 0.16)
	_schedule_layout()

func show_tagged_line(name_text: String, markup: Dictionary) -> void:
	show_line(name_text,markup.plain)
	words.bbcode_enabled = true
	words.text = markup.bbcode

func show_options(next_options: Array) -> void:
	clear_choices()
	options = next_options
	var epoch := _choice_epoch
	proceed.hide()
	if style == "极简":
		_soften(actions, 0.54, 0.18)
	for i in options.size():
		var button := Button.new()
		button.custom_minimum_size.y = 42
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.accessibility_name = options[i][0]
		button.tooltip_text = options[i][0]
		button.pressed.connect(func() -> void:
			if epoch == _choice_epoch:
				selected.emit(i)
		)
		actions.add_child(button)
		_skin_option(button)
	if actions.get_child_count() > 0:
		actions.get_child(0).grab_focus()
	_schedule_layout()

func clear_choices() -> void:
	_choice_epoch += 1
	options = []
	for item in actions.get_children():
		actions.remove_child(item)
		item.queue_free()
	_schedule_layout()

func _skin_option(button: Button) -> void:
	var accent := AMBER if style in ["日式", "二游剧情"] else (MINT if style == "Metro" else Color("#f6ecde"))
	var fill := Color("#0e1721ab")
	var radius := 2
	if style == "二游剧情":
		fill = Color("#101d28b3")
		radius = 3
	elif style == "Metro":
		fill = Color("#244652")
		radius = 0
	elif style == "极简":
		fill = Color("#10161ab0")
		radius = 14
	NovelUIStyle.button(button, accent, false, radius)
	var normal := NovelUIStyle.panel(fill, Color.TRANSPARENT, radius, 14, 8)
	normal.set_border_width_all(0)
	button.add_theme_stylebox_override("normal", normal)
	var hover := NovelUIStyle.panel(Color("#203745df") if style != "Metro" else Color("#34707a"), Color(accent,0.28) if style == "日式" else accent, radius, 14, 8)
	button.add_theme_stylebox_override("hover", hover)
	var focus := NovelUIStyle.panel(Color.TRANSPARENT, accent, radius, 14, 8)
	focus.set_border_width_all(2 if style == "Metro" else 1)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_font_size_override("font_size", 17)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER if style == "极简" else HORIZONTAL_ALIGNMENT_LEFT
	# The full localized label wraps. Button owns navigation and pointer input.
	if button.get_child_count() == 0:
		var content := MarginContainer.new()
		content.mouse_filter = MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("margin_left", 14)
		content.add_theme_constant_override("margin_right", 14)
		content.add_theme_constant_override("margin_top", 7)
		content.add_theme_constant_override("margin_bottom", 7)
		content.name = "Copy"
		button.add_child(content)
		content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var label := Label.new()
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		content.add_child(label)
	var copy: Label = button.get_node("Copy").get_child(0)
	copy.text = ("›   " if style == "日式" else "") + button.accessibility_name
	copy.horizontal_alignment = button.alignment
	copy.add_theme_color_override("font_color", BONE)

func set_style(next_style: String) -> void:
	style = next_style
	if reveal and reveal.is_valid():
		reveal.kill()
	body.modulate.a = 1.0
	actions.modulate.a = 1.0
	var has_metro := style == "Metro"
	var cinematic := style in ["二游剧情", "纯播放"]
	var center := style in ["极简", "二游剧情", "纯播放"]
	var frame := StyleBoxEmpty.new()
	if has_metro:
		body.add_theme_stylebox_override("panel", NovelUIStyle.panel(METRO, Color.TRANSPARENT, 0, 0, 0))
	else:
		body.add_theme_stylebox_override("panel", frame)
	speaker.add_theme_color_override("font_color", Color("#e7f6f6") if has_metro else (Color("#edcc99") if cinematic else (Color("#ead6b6") if center else Color("#dfc8a0"))))
	speaker.add_theme_font_size_override("font_size", 20 if has_metro else (14 if center else 16))
	if has_metro:
		speaker.add_theme_font_override("font", light_face)
	else:
		speaker.add_theme_font_override("font", name_face)
	words.add_theme_font_size_override("normal_font_size", 22 if has_metro else (20 if center else 22))
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	proceed.text = ""
	proceed.icon = NovelActionIcons.symbol("next_down" if center else "next")
	proceed.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	proceed.add_theme_constant_override("icon_max_width", 18 if has_metro else 16)
	proceed.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var accent := MINT if has_metro else BONE
	var radius := 0 if has_metro else 22
	for state: String in ["normal","hover","pressed","focus","disabled"]:
		var fill := Color("#4d9ea550") if has_metro else Color("#aabeb825")
		var ink := accent if state == "focus" else Color.TRANSPARENT
		var skin := NovelUIStyle.panel(fill if state in ["hover","pressed"] else Color.TRANSPARENT, ink, radius, 0, 0)
		if state == "focus":
			skin.set_border_width_all(2)
			skin.draw_center = false
		proceed.add_theme_stylebox_override(state, skin)
	proceed.add_theme_color_override("icon_normal_color", Color(accent, 0.77))
	proceed.add_theme_color_override("icon_hover_color", accent)
	proceed.add_theme_color_override("icon_focus_color", accent)
	for button: Button in actions.get_children():
		_skin_option(button)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.38, 0.82, 1.0])
	ramp.colors = PackedColorArray([
		Color.TRANSPARENT, Color("#080c1327"), Color("#090e15aa"), Color("#080c13ef")
	] if not center else [
		Color.TRANSPARENT, Color("#0a0c141d"), Color("#080d15ce"), Color("#070c13f6")
	])
	var fog := GradientTexture2D.new()
	fog.width = 2
	fog.height = 128
	fog.fill_to = Vector2(0,1)
	fog.gradient = ramp
	shade.texture = fog
	shade.material = cinema_shade if center else null
	shade.visible = not has_metro
	_schedule_layout()

func _schedule_layout() -> void:
	if not _reflow_queued:
		_reflow_queued = true
		_layout.call_deferred()

func _layout() -> void:
	_reflow_queued = false
	if not is_node_ready() or size.x < 10:
		return
	var narrow := size.x < 780.0 or size.y < 470.0
	var metro := style == "Metro"
	var cinematic := style in ["二游剧情", "纯播放"]
	var center := style in ["极简", "二游剧情", "纯播放"]
	var baseline_name := (18 if narrow else 20) if metro else ((20 if narrow else 24) if cinematic else (19 if narrow else 22))
	var speaker_size := roundi(baseline_name * reading_scale)
	speaker.add_theme_font_size_override("font_size", speaker_size)
	var font_size := roundi((20 if narrow else (22 if center or metro else 23)) * reading_scale)
	words.add_theme_font_size_override("normal_font_size",font_size)
	var side := not narrow and (cinematic or (not center and not metro))
	var hit := NovelUIStyle.PLAYBACK_TARGET
	var has_choice := actions.get_child_count() > 0
	var center_hint := center and not has_choice and style != "纯播放"
	var safe_bottom := 14.0 if narrow else 18.0
	var bottom := NovelUIStyle.METRO_BAR_HEIGHT + 14.0 if metro else (35.0 if narrow and cinematic else (22.0 if narrow else (64.0 if cinematic else (44.0 if center else 66.0))))
	if center_hint:
		bottom = maxf(bottom, safe_bottom + hit + 10.0)
	var inset := 24.0 if narrow else (64.0 if center else clampf(size.x * 0.12, 80.0, 192.0))
	var dock_x := 16.0 if size.x < 720.0 else 24.0
	var dock_width := minf(size.x - dock_x * 2.0, 900.0)
	var panel_pad := 22 if narrow else 30
	var trailing := hit + 10.0 if not has_choice and not center and not metro else 0.0
	var text_width := minf(size.x - inset * 2.0 - trailing, 780.0 if center else 840.0)
	if metro:
		text_width = dock_width - panel_pad * 2.0 - (hit + 12.0 if not has_choice else 0.0)
	var name_font := speaker.get_theme_font("font")
	var natural_name := name_font.get_string_size(display_name,HORIZONTAL_ALIGNMENT_LEFT,-1,speaker_size).x
	var inline := style == "日式" and not narrow and natural_name < minf(220.0, text_width * 0.27)
	var name_lane := maxf(42.0,ceilf(natural_name)) if inline and not display_name.is_empty() else 0.0
	var name_gap := roundi((28 if inline else (13 if cinematic else 11)) * spacing_scale)
	var speaker_target: Container = bar if inline else box
	if speaker.get_parent() != speaker_target:
		speaker.reparent(speaker_target, false)
	speaker_target.move_child(speaker,0)
	speaker.visible = not display_name.is_empty()
	speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	speaker.custom_minimum_size.x = name_lane
	speaker.custom_minimum_size.y = name_font.get_height(speaker_size) * _line_count(name_font,display_name,name_lane if inline else text_width,speaker_size) if speaker.visible else 0.0
	speaker.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if inline:
		var name_pad := StyleBoxEmpty.new()
		name_pad.content_margin_top = 1
		speaker.add_theme_stylebox_override("normal", name_pad)
	else:
		speaker.remove_theme_stylebox_override("normal")
	bar.add_theme_constant_override("separation", name_gap if inline else 0)
	box.add_theme_constant_override("separation", name_gap if not inline else 0)
	var copy_width := text_width - (name_lane+name_gap if inline and speaker.visible else 0.0)
	var font := words.get_theme_font("normal_font")
	var leading := roundi(7.0 * spacing_scale)
	words.add_theme_constant_override("line_separation", leading)
	var line := ceilf(font.get_height(font_size))+leading
	var copy_rows := _line_count(font, last_copy, copy_width, font_size)
	var copy_height := line * minf(copy_rows, 3.0 if narrow and not has_choice else (2.0 if narrow else 4.0))
	if copy_rows * line > copy_height + 3:
		copy_height -= leading
	words.custom_minimum_size.y = copy_height
	words.mouse_filter = MOUSE_FILTER_PASS if copy_rows * line > copy_height + 3 else MOUSE_FILTER_IGNORE
	var text_h := maxf(copy_height,speaker.custom_minimum_size.y) if inline else copy_height + (speaker.custom_minimum_size.y + name_gap if speaker.visible else 0.0)
	actions.columns = 2 if metro and not narrow else 1
	var width := minf((378.0 if cinematic else 340.0) if side else (490.0 if center else 640.0),size.x - 2.0*inset)
	if metro:
		width = text_width
	var width_per_cell := (width - (actions.columns - 1) * 8.0) / actions.columns
	var all_h := 0.0
	var row_h := 0.0
	var cell := 0
	for row: Button in actions.get_children():
		var copy: Label = row.get_node("Copy").get_child(0)
		var choice_size := roundi(18.0 * reading_scale)
		copy.add_theme_font_size_override("font_size",choice_size)
		var choice_font := copy.get_theme_font("font")
		var count := _line_count(choice_font, copy.text, width_per_cell - 32.0, choice_size)
		row.custom_minimum_size.y = maxf(46.0,ceilf(choice_font.get_height(choice_size))*count + 18.0)
		row_h = maxf(row_h, row.custom_minimum_size.y)
		cell += 1
		if cell == actions.columns:
			all_h += row_h + 7.0
			cell = 0
			row_h = 0.0
	if cell != 0:
		all_h += row_h + 7.0
	if all_h > 0.0:
		all_h -= 7.0
	var choice_height := (all_h + 14.0) if has_choice and not side else 0.0
	var tray_y := size.y - bottom - choice_height - text_h - (12.0 if metro else 0.0)
	var text_x := (size.x - text_width) * 0.5 if center else inset
	if metro:
		var top_pad := 14
		var frame := NovelUIStyle.panel(METRO, Color.TRANSPARENT, 0, panel_pad, top_pad)
		frame.set_border_width_all(0)
		frame.content_margin_right = dock_width - text_width - panel_pad
		frame.content_margin_bottom = choice_height + 12.0
		body.add_theme_stylebox_override("panel", frame)
		body.position = Vector2(dock_x, tray_y - top_pad)
		body.size = Vector2(dock_width, size.y - bottom - body.position.y)
	else:
		body.position = Vector2(text_x, tray_y)
		body.size = Vector2(text_width, text_h)
	var slot_x := (size.x - width) * 0.5 if center else (dock_x + panel_pad if metro else inset)
	var slot_y := size.y - bottom - all_h - (12.0 if metro else 0.0)
	if side:
		slot_x = size.x - width - maxf(64.0, size.x * 0.07)
		slot_y = minf(size.y * (0.51 if cinematic else 0.52), tray_y - all_h - 16.0)
	actions.position = Vector2(slot_x, slot_y)
	actions.size = Vector2(width, maxf(0.0, all_h))
	proceed.size = Vector2.ONE * hit
	if metro:
		# Separate trailing lane; its center is defined by the dock, not a text baseline.
		proceed.position = Vector2(dock_x + dock_width - panel_pad - hit, body.position.y + (body.size.y-hit)*0.5)
	elif center:
		proceed.position = Vector2((size.x-hit)*0.5, size.y - safe_bottom - hit)
	else:
		proceed.position = Vector2(text_x + text_width + 10.0, size.y-bottom-(text_h+hit)*0.5)
	shade.position = Vector2(0,maxf(0.0,minf(tray_y - 90.0,size.y*0.61)))
	shade.size = Vector2(size.x,size.y - shade.position.y)

func _line_count(font: Font, value: String, width: float, points: int) -> int:
	var measurement := font.get_multiline_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,maxf(60.0,width),points,-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	return maxi(1, int(round(measurement.y / maxf(1.0,font.get_height(points)))))
func cancel_reveal() -> void:
	if reveal and reveal.is_valid():
		reveal.kill()
	reveal = null
	body.modulate.a = 1.0
	actions.modulate.a = 1.0

func _soften(target: CanvasItem, start_alpha: float, duration: float) -> void:
	cancel_reveal()
	target.modulate.a = start_alpha
	reveal = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	reveal.tween_property(target, "modulate:a", 1.0, duration)
