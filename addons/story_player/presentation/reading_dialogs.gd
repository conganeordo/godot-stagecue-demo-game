class_name NovelReadingDialogs
extends Node
## Presentation only: owns dialog trees, layout, transcript and focus recovery.
## The player owns session epochs, confirmation policy and lifecycle.

var confirm: ConfirmationDialog
var history_box: AcceptDialog
var history_text: RichTextLabel
var _history_focus: WeakRef

func _ready() -> void:
	confirm = ConfirmationDialog.new()
	confirm.title = "本段梗概与跳过"
	confirm.ok_button_text = "跳到下个停点"
	add_child(confirm)
	_configure_reading_dialog(confirm)
	NovelUIStyle.button(confirm.get_cancel_button(), Color("#afe3e3"))
	confirm.get_cancel_button().text = "取消"
	history_box = AcceptDialog.new()
	history_box.title = "剧情回看"
	history_box.ok_button_text = "关闭"
	add_child(history_box)
	_configure_reading_dialog(history_box)
	history_text = RichTextLabel.new()
	history_text.name = "Transcript"
	history_text.focus_mode = Control.FOCUS_ALL
	history_text.accessibility_name = "剧情回看内容"
	history_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	history_text.scroll_active = true
	history_text.scroll_following = true
	history_text.selection_enabled = true
	history_text.add_theme_constant_override("line_separation",7)
	history_text.add_theme_font_size_override("normal_font_size",NovelUIStyle.READING_BODY)
	history_text.add_theme_color_override("default_color",Color("#f5f0e7"))
	history_box.add_child(history_text)
	history_text.hide()
	history_box.visibility_changed.connect(_restore_history_focus)

func _configure_reading_dialog(box: AcceptDialog) -> void:
	var skin := Theme.new()
	var backdrop := NovelUIStyle.panel(Color("#132732"),Color("#547884"),10,18,13)
	skin.set_stylebox("panel","AcceptDialog",backdrop)
	var trim := box.get_theme_stylebox("embedded_border","Window").duplicate() as StyleBoxFlat
	if trim:
		trim.bg_color = Color("#142a35")
		trim.border_color = Color("#547884")
		skin.set_stylebox("embedded_border","Window",trim)
		skin.set_stylebox("embedded_unfocused_border","Window",trim)
	skin.set_color("title_color","Window",Color("#e1eeeb"))
	skin.set_font_size("font_size","Label",NovelUIStyle.READING_BODY)
	skin.set_font_size("font_size","Button",NovelUIStyle.CONTROL_TEXT)
	skin.set_font_size("title_font_size","Window",NovelUIStyle.OVERLAY_HEADING)
	box.theme = skin
	box.dialog_autowrap = true
	box.get_label().add_theme_constant_override("line_spacing",6)
	box.get_ok_button().custom_minimum_size = Vector2(84,NovelUIStyle.CONTROL_ROW)
	NovelUIStyle.button(box.get_ok_button(),Color("#afe3e3"))

func _reading_window_size(width: int, preferred_height: int) -> Vector2i:
	var available := get_viewport().get_visible_rect().size
	return Vector2i(maxi(200,mini(width,int(available.x)-32)),maxi(130,mini(preferred_height,int(available.y)-76)))

func _restore_history_focus() -> void:
	if history_box.visible:
		return
	var previous: Variant = _history_focus.get_ref() if _history_focus else null
	_history_focus = null
	if previous is Control and previous.is_visible_in_tree():
		_focus_if_mounted.call_deferred(weakref(previous))

func _focus_if_mounted(saved: WeakRef) -> void:
	var control: Variant = saved.get_ref()
	if control is Control and control.is_inside_tree() and control.is_visible_in_tree() and not control.is_queued_for_deletion():
		control.grab_focus()

func show_history(history: Array, speaker_names: Dictionary) -> void:
	var items := history.slice(-24)
	var previous := get_viewport().gui_get_focus_owner()
	_history_focus = weakref(previous) if previous else null
	history_box.title = "剧情回看"
	history_box.dialog_text = ""
	history_text.clear()
	var long_read := items.size() > 4
	for i in items.size():
		var entry: Dictionary = items[i]
		var shown: String = NovelStageText.parse(entry.text,true).plain if entry.get("rich",false) else entry.text
		long_read = long_read or shown.length() > 140
		var speaker: String = speaker_names.get(entry.speaker, entry.speaker)
		if i > 0:
			history_text.add_text("\n")
		if not speaker.is_empty():
			history_text.push_color(Color("#eaca9d"))
			history_text.add_text(speaker + "\n")
			history_text.pop()
		history_text.add_text(shown)
	if items.is_empty():
		history_text.add_text("还没有可回看的对白。")
	history_text.scroll_following = long_read
	var frame := _reading_window_size(650,390 if long_read else 325)
	history_text.custom_minimum_size = Vector2(0, minf(180.0,frame.y-114.0))
	history_text.show()
	history_box.popup_centered(frame)
	if not long_read:
		history_text.scroll_to_line.call_deferred(0)

func show_skip(finish_with_defaults: bool, summary: String) -> void:
	confirm.title = "确认跳过本段" if finish_with_defaults else "本段梗概与跳过"
	confirm.ok_button_text = "跳过本段" if finish_with_defaults else "跳到下个停点"
	var details := "将按可用的默认选项跳到结尾。没有可用默认时，会停下来让你选择。" if finish_with_defaults else "将在下一组选项或本段结尾停下，不会替你选。"
	confirm.dialog_text = details if summary.is_empty() else summary + "\n\n" + details
	confirm.popup_centered(_reading_window_size(550,190))

func show_notice(message: String) -> void:
	var previous := get_viewport().gui_get_focus_owner()
	_history_focus = weakref(previous) if previous else null
	history_text.hide()
	history_box.title = "播放提示"
	history_box.dialog_text = message
	history_box.popup_centered(_reading_window_size(430,154))
