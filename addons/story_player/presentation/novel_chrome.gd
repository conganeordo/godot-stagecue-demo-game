class_name NovelChrome
extends Control

signal action(name: String)

const AMBER := Color("#eac99a")
const MIST := Color("#a9c0c6")
const ICE := Color("#afe3e3")
const ICONS := {"skip":"skip","speed":"fast","history":"log","auto":"auto","more":"more","style":"theme","save":"save","load":"load","cover":"home","close":"close","speed_back":"back"}
const RATE_PICKS := {"speed_1":1.0,"speed_15":1.5,"speed_2":2.0}
const CAPTIONS := {"skip":"跳过","speed":"倍速","history":"回看","auto":"自动","more":"更多","style":"界面","save":"存档","load":"读档","cover":"选篇","close":"关闭","speed_back":"返回"}

var toolbar_config: NovelToolbarConfig
var cover: Control
var host_items: Array[Dictionary] = []
var session_active := false
var toolbar: Control
var cinema_button: Control
var metro_bar: PanelContainer
var metro_row: HBoxContainer
var story_rail: Control
var story_skip: Button
var tray: PanelContainer
var speed_tray: PanelContainer
var auto_btn: Button
var speed_btn: Button
var theme_btn: Button
var mode := "日式"
var rate := 1.0
var menu_before: WeakRef
var speed_origin := false
var speed_before: WeakRef
var registry: Dictionary = {}
var transport_auto := false
var first_menu: Button
var speed_options: Array[Button] = []
var keyboard_tip: PanelContainer
var hint_text: Label
var show_focus_tip := false

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if toolbar_config == null:
		toolbar_config = NovelToolbarConfig.new()
	_build_playback_rails()
	_build_tray()
	_build_speed()
	_build_focus_tip()
	resized.connect(_place_panels)
	show_cover()

func _build_playback_rails() -> void:
	var jp := _rail(false)
	toolbar = jp[0]
	var cinema := _rail(true)
	cinema_button = cinema[0]
	var story := _rail(false)
	story_rail = story[0]
	metro_bar = PanelContainer.new()
	metro_bar.mouse_filter = MOUSE_FILTER_IGNORE
	var rail := NovelUIStyle.panel(Color("#172e39"), Color.TRANSPARENT, 0, 20, 0)
	rail.set_border_width_all(0)
	metro_bar.add_theme_stylebox_override("panel",rail)
	add_child(metro_bar)
	metro_bar.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	metro_bar.offset_top = -NovelUIStyle.METRO_BAR_HEIGHT
	metro_row = HBoxContainer.new()
	metro_row.mouse_filter = MOUSE_FILTER_IGNORE
	metro_row.add_theme_constant_override("separation", 16)
	metro_bar.add_child(metro_row)
	var keys := toolbar_config.visible_actions()
	keys.append("more")
	for key: String in keys:
		_screen_action(jp[1], key, "日式")
		_screen_action(cinema[1], key, "极简")
		_screen_action(metro_row, key, "Metro")
	for key: String in ["auto", "skip"]:
		var button := _screen_action(story[1], key, "二游剧情")
		if key == "skip":
			story_skip = button

func _rail(is_cinema: bool) -> Array:
	var shell := Panel.new()
	shell.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shell)
	var layout := Control.new()
	layout.mouse_filter = MOUSE_FILTER_IGNORE
	shell.add_child(layout)
	var background: StyleBox = NovelUIStyle.panel(Color("#081118b0"), Color("#93b5bd36"), 28, 0, 0) if is_cinema else StyleBoxEmpty.new()
	shell.add_theme_stylebox_override("panel", background)
	return [shell, layout]

func _screen_action(parent: Control, key: String, skin: String) -> Button:
	if skin == "Metro" and key == "more":
		var breathing := Control.new()
		breathing.mouse_filter = MOUSE_FILTER_IGNORE
		breathing.size_flags_horizontal = SIZE_EXPAND_FILL
		parent.add_child(breathing)
	var button := _add_button(parent, key, "")
	button.set_meta("icon_only", true)
	button.set_meta("primary_skin", skin)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2.ONE * NovelUIStyle.PLAYBACK_TARGET
	button.add_theme_constant_override("icon_max_width", 21 if skin == "Metro" else 20)
	_apply_icon_style(button, false)
	button.focus_entered.connect(func() -> void: _show_keyboard_tip(button))
	button.focus_exited.connect(_hide_keyboard_tip)
	return button

func _apply_icon_style(button: Button, selected: bool) -> void:
	var skin: String = button.get_meta("primary_skin", "日式")
	var is_metro := skin == "Metro"
	var radius := roundi(NovelUIStyle.PLAYBACK_TARGET * 0.5) if is_metro else (14 if skin == "极简" else 8)
	var accent := ICE if skin != "日式" else AMBER
	var normal := Color("#12213188") if skin == "日式" else Color.TRANSPARENT
	if selected:
		normal = Color("#267377eb") if is_metro else Color("#285360e8")
	var fills := {"normal":normal,"hover":Color("#263e4b"),"pressed":Color("#1b565f"),"focus":Color.TRANSPARENT,"disabled":Color.TRANSPARENT}
	for key: String in fills:
		var outline := (accent if key in ["focus","pressed"] or (key == "normal" and selected) else Color("#aac4c6a3" if key == "disabled" else "#aac4c6")) if is_metro else (accent if key in ["focus","pressed"] else Color.TRANSPARENT)
		var ring := NovelUIStyle.panel(fills[key], outline, radius,0,0)
		if key == "focus":
			ring.draw_center = false
			ring.set_border_width_all(2)
		button.add_theme_stylebox_override(key, ring)
	button.add_theme_color_override("icon_disabled_color",Color("#ffffff4a"))

func set_story_skip(available: bool, reason: String, caption: String = "跳过", explain_choice: bool = false) -> void:
	for button: Button in registry.get("skip", []):
		# Preserve the classic explanation shortcut when a required choice
		# stopped playback. The story-only design keeps this button disabled.
		button.disabled = not available and not (explain_choice and button != story_skip)
		button.tooltip_text = caption if available else reason
		button.accessibility_name = caption if available else "跳过：" + reason


func _build_focus_tip() -> void:
	keyboard_tip = PanelContainer.new()
	keyboard_tip.mouse_filter = MOUSE_FILTER_IGNORE
	keyboard_tip.add_theme_stylebox_override("panel", NovelUIStyle.panel(Color("#101b25f3"),Color("#8ea7ac9c"),6,8,4))
	add_child(keyboard_tip)
	hint_text = _label(keyboard_tip,"",13,Color("#f4f1e2"))
	keyboard_tip.hide()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_TAB, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		show_focus_tip = true
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		show_focus_tip = false
		_hide_keyboard_tip()

func _show_keyboard_tip(button: Button) -> void:
	if not show_focus_tip or not is_instance_valid(keyboard_tip) or overlay_open():
		return
	hint_text.text = button.accessibility_name
	keyboard_tip.show()
	var tip_size := keyboard_tip.get_combined_minimum_size()
	var anchor := button.get_global_rect().position - global_position
	var edge := anchor.x + button.size.x * 0.5 - tip_size.x * 0.5
	keyboard_tip.position = Vector2(clampf(edge,4.0,maxf(4.0,size.x-tip_size.x-4.0)), anchor.y - tip_size.y - 5.0 if mode == "Metro" else anchor.y + button.size.y + 5.0)
	keyboard_tip.size = tip_size

func _hide_keyboard_tip() -> void:
	if is_instance_valid(keyboard_tip):
		keyboard_tip.hide()

func _build_tray() -> void:
	tray = PanelContainer.new()
	add_child(tray)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	tray.add_child(rows)
	_label(rows, "播放选项", NovelUIStyle.OVERLAY_HEADING, AMBER)
	var grid := _menu_grid(rows)
	for key: String in ["auto","speed","history","skip"]:
		var item := _menu_row(grid,key,CAPTIONS[key])
		if key == "auto":
			auto_btn = item
			first_menu = item
			# The player updates this backing value; user clicks only emit commands.
		elif key == "speed":
			speed_btn = item
	var separator := HSeparator.new()
	separator.custom_minimum_size.y = 1
	rows.add_child(separator)
	var settings := _menu_grid(rows)
	theme_btn = _menu_row(settings,"style",CAPTIONS.style)
	for option: Dictionary in host_items:
		var id: String = str(option.get("id", ""))
		var label: String = str(option.get("label", ""))
		var icon := NovelActionIcons.symbol(str(option.get("icon", "")))
		if not id.is_valid_identifier() or id.length() > 40 or label.is_empty() or icon == null or registry.has("host_" + id):
			continue
		var item := _menu_row(settings,"host_" + id,label.left(28))
		item.icon = icon
	var close := _menu_row(rows,"close",CAPTIONS.close)
	close.size_flags_horizontal = SIZE_SHRINK_END
	tray.hide()

func _menu_grid(parent: VBoxContainer) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	return grid

func _menu_row(parent: Control, action_id: String, title: String) -> Button:
	var item := _add_button(parent,action_id,title)
	item.alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.custom_minimum_size.y = NovelUIStyle.CONTROL_ROW
	item.size_flags_horizontal = SIZE_EXPAND_FILL
	return item

static func _rate_caption(value: float) -> String:
	return str(value).trim_suffix(".0") + "×"

func _build_speed() -> void:
	speed_tray = PanelContainer.new()
	add_child(speed_tray)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	speed_tray.add_child(rows)
	_label(rows, "播放倍速", NovelUIStyle.OVERLAY_HEADING, AMBER)
	for id: String in RATE_PICKS:
		var value: float = RATE_PICKS[id]
		var item := _menu_row(rows,id,_rate_caption(value) + ("  正常" if value == 1.0 else ""))
		item.accessibility_name = "播放倍速 " + _rate_caption(value)
		item.set_meta("playback_rate",value)
		item.icon = NovelActionIcons.symbol("pace")
		speed_options.append(item)
	_menu_row(rows, "speed_back", "返回")
	speed_tray.hide()

func _add_button(parent: Control, key: String, caption: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.name = key.capitalize().replace(" ","")
	button.set_meta("action", key)
	button.text = caption
	button.tooltip_text = CAPTIONS.get(key, caption)
	button.accessibility_name = CAPTIONS.get(key, caption)
	button.icon = NovelActionIcons.symbol(ICONS.get(key, ""))
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if not caption.is_empty() else HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 6)
	button.add_theme_constant_override("icon_max_width", 20 if not caption.is_empty() else 22)
	button.add_theme_font_size_override("font_size", NovelUIStyle.CONTROL_TEXT)
	button.custom_minimum_size.y = 36
	NovelUIStyle.button(button, AMBER, primary)
	parent.add_child(button)
	button.pressed.connect(func() -> void: action.emit(key))
	if not registry.has(key):
		registry[key] = []
	registry[key].append(button)
	return button

func refresh_transport(speed: float, auto: bool, active_theme: String) -> void:
	rate = speed
	transport_auto = auto

	var multiplier := _rate_caption(speed)
	for key: String in ["auto", "speed", "style"]:
		var text_value := "自动 " + ("开" if auto else "关") if key == "auto" else ("倍速 " + multiplier if key == "speed" else "界面 · " + active_theme)
		for button: Button in registry.get(key, []):
			if not button.has_meta("icon_only"):
				button.text = text_value
			button.tooltip_text = text_value
			button.accessibility_name = text_value
			if button.has_meta("primary_skin"):
				_apply_icon_style(button, (key == "auto" and transport_auto) or (key == "speed" and rate > 1.0))
			if key == "auto":
				button.icon = NovelActionIcons.symbol("auto_on" if auto else "auto")
	for item: Button in speed_options:
		var active := is_equal_approx(rate,float(item.get_meta("playback_rate")))
		item.icon = NovelActionIcons.symbol("checked" if active else "pace")
		item.tooltip_text = item.accessibility_name + ("（当前）" if active else "")
	_place_panels()

func _place_panels() -> void:
	if tray == null or speed_tray == null:
		return
	for rail: Control in [toolbar, cinema_button, story_rail]:
		_layout_rail(rail, rail == cinema_button)
	var skinny := size.x < 720.0
	var metro_skin := metro_bar.get_theme_stylebox("panel") as StyleBoxFlat
	metro_skin.content_margin_left = 16.0 if skinny else 24.0
	metro_skin.content_margin_right = metro_skin.content_margin_left
	metro_row.add_theme_constant_override("separation", 8 if skinny else 12)
	for surface: PanelContainer in [tray,speed_tray]:
		var panel_width := minf(342.0 if surface == tray else 248.0, size.x - 22.0)
		var panel_style := NovelUIStyle.panel(Color("#193746"),Color.TRANSPARENT,0,14,12) if mode == "Metro" else NovelUIStyle.panel(Color("#111c26fb"),Color("#84969b66"),12,14,12)
		if mode == "极简":
			panel_style = NovelUIStyle.panel(Color("#0b151afd"),Color("#81a7ad69"),18,17,14)
		surface.add_theme_stylebox_override("panel",panel_style)
		var panel_height := maxf(surface.get_combined_minimum_size().y, 200.0)
		var panel_x := size.x - panel_width - (12.0 if skinny else 24.0)
		var panel_y := toolbar.position.y + toolbar.size.y + 8.0
		if mode == "极简":
			panel_x = (size.x - panel_width) * 0.5
			panel_y = cinema_button.position.y + cinema_button.size.y + 8.0
		elif mode == "Metro":
			panel_y = maxf(8.0, size.y - panel_height - NovelUIStyle.METRO_BAR_HEIGHT - 12.0)
		surface.position = Vector2(panel_x,panel_y)
		surface.size = Vector2(panel_width,panel_height)

func _layout_rail(shell: Control, center: bool) -> void:
	var row: Control = shell.get_child(0)
	var compact := size.x < 470.0
	var edge := 12.0 if size.x < 720.0 else 24.0
	var pad_x := 8.0 if center else 0.0
	var pad_y := 6.0 if center else 0.0
	var gap := 4.0 if compact else 8.0
	var hit := NovelUIStyle.PLAYBACK_TARGET
	var available := maxf(hit, size.x - edge * 2.0 - pad_x * 2.0)
	var columns := maxi(1, floori((available + gap) / (hit + gap)))
	var buttons := row.get_children()
	var line_count := maxi(1, ceili(float(buttons.size()) / columns))
	var content_w := minf(buttons.size(), columns) * (hit + gap) - gap
	var content_h := line_count * (hit + gap) - gap
	var frame := Vector2(content_w + pad_x * 2.0, content_h + pad_y * 2.0)
	shell.position = Vector2((size.x - frame.x) * 0.5 if center else size.x - edge - frame.x, 12.0 if size.y < 470.0 else 16.0)
	shell.size = frame
	row.position = Vector2(pad_x,pad_y)
	row.size = Vector2(content_w,content_h)
	for i in buttons.size():
		var button: Button = buttons[i]
		var group := floori(float(i) / columns)
		var entries := mini(columns, buttons.size() - group * columns)
		var line_w := entries * (hit + gap) - gap
		var line_x := (content_w - line_w) * (0.5 if center else 1.0)
		button.add_theme_constant_override("icon_max_width", 18 if compact else 20)
		button.position = Vector2(line_x + (i % columns) * (hit + gap), group * (hit + gap))
		button.size = Vector2.ONE * hit

func attach_idle_overlay(view: Control) -> void:
	cover = view
	add_child(cover)
	cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cover.visible = not session_active

func show_cover() -> void:
	session_active = false
	if cover:
		cover.show()
	tray.hide()
	speed_tray.hide()
	set_style(mode)

func show_story(_heading_text: String) -> void:
	session_active = true
	if cover:
		cover.hide()
	tray.hide()
	speed_tray.hide()
	set_style(mode)

func _menu_skin() -> void:
	var accent := ICE if mode == "Metro" else AMBER
	var corner := 0 if mode == "Metro" else (10 if mode == "极简" else 7)
	for candidates: Array in registry.values():
		for item: Button in candidates:
			if tray.is_ancestor_of(item) or speed_tray.is_ancestor_of(item):
				NovelUIStyle.button(item, accent, false, corner)

func set_style(next_style: String) -> void:
	mode = next_style
	_hide_keyboard_tip()
	var running := session_active
	toolbar.visible = running and mode == "日式"
	cinema_button.visible = running and mode == "极简"
	metro_bar.visible = running and mode == "Metro"
	story_rail.visible = running and mode == "二游剧情"
	if mode == "二游剧情":
		tray.hide()
		speed_tray.hide()
	_menu_skin()
	_place_panels()

func overlay_open() -> bool:
	return tray.visible or speed_tray.visible

func primary_buttons() -> Array[Button]:
	var result: Array[Button] = []
	for key: String in registry:
		for button: Button in registry[key]:
			if button.is_visible_in_tree() and (toolbar.is_ancestor_of(button) or cinema_button.is_ancestor_of(button) or metro_bar.is_ancestor_of(button) or story_rail.is_ancestor_of(button)):
				result.append(button)
	return result

func set_menu_open(value: bool) -> void:
	_hide_keyboard_tip()
	if value and mode == "二游剧情":
		return
	if value:
		var previous := get_viewport().gui_get_focus_owner()
		menu_before = weakref(previous) if previous else null
		speed_tray.hide()
		tray.show()
		_place_panels()
		first_menu.grab_focus()
	else:
		tray.hide()
		_restore(menu_before)

func open_speed() -> void:
	if mode == "二游剧情":
		return
	speed_origin = tray.visible
	var previous := get_viewport().gui_get_focus_owner()
	speed_before = weakref(previous) if previous else null
	tray.hide()
	speed_tray.show()
	_place_panels()
	for item: Button in speed_options:
		if is_equal_approx(rate,float(item.get_meta("playback_rate"))):
			item.grab_focus()
			return
	speed_options.front().grab_focus()

func close_speed() -> void:
	speed_tray.hide()
	tray.visible = speed_origin
	_restore(speed_before)

func _restore(saved: WeakRef) -> void:
	var previous: Variant = saved.get_ref() if saved else null
	if previous is Control and previous.is_visible_in_tree():
		previous.grab_focus()

func _label(parent: Control, value: String, points: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = value
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label