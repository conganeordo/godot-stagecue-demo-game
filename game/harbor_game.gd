extends Control
## This scene owns the game: proximity, movement, HUD and earning the badge.

const HarborMap = preload("res://game/harbor_map.gd")
const Ledger = preload("res://game/reward_ledger.gd")
const Movement = preload("res://game/pier_movement.gd")
const Conversation = preload("res://game/keeper_conversation.gd")
var save_path := "user://harbor-demo.cfg"
var position_on_pier := HarborMap.SPAWN
var near_keeper := false
var movement := Movement.new()
var ledger: Ledger
var inventory: Label
var prompt: Label
var toast: Label
var hud: Control
@onready var conversation: Conversation = $Conversation
@onready var map: HarborMap = $Map

func _ready() -> void:
	ledger = Ledger.new(save_path)
	_build_hud()
	conversation.opened.connect(_hide_game_input)
	conversation.returned.connect(_resume_game_input)
	_update()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		movement.clear()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or conversation.active:
		return
	if movement.input(event):
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_E and event.pressed:
		if not event.echo and near_keeper:
			conversation.begin()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if conversation.active:
		return
	var next_position := movement.step(position_on_pier, HarborMap.WALK_AREA, delta)
	if next_position != position_on_pier:
		position_on_pier = next_position
		_update()

func _hide_game_input() -> void:
	movement.clear()
	hud.hide()

func _resume_game_input(reason: String, detail: String) -> void:
	movement.clear()
	hud.show()
	match reason:
		"finished": toast.text = ledger.grant(detail)
		"cancelled": toast.text = "你中途离开了，没有领取奖励。"
		"missing": toast.text = "没有找到剧本，仍然可以走动。"
		_: toast.text = "无法播放，已恢复走动。 " + detail
	_update()

func _update() -> void:
	near_keeper = position_on_pier.distance_to(HarborMap.KEEPER) <= 68.0
	map.repaint(position_on_pier, near_keeper)
	prompt.text = "E  ·  和守灯人交谈" if near_keeper else "WASD / 方向键 · 走到码头中央的守灯人身边"
	inventory.text = "值班纪念  /  0" if ledger.route.is_empty() else "值班纪念  /  1    " + ledger.label()

func _build_hud() -> void:
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "sans-serif"])
	hud.theme = Theme.new()
	hud.theme.default_font = font
	_label("雾港小径", Vector2(44,31), 31, Color("#f8dfb7"))
	_label("夜班渡口", Vector2(46,83), 18, Color("#a7c9c4"))
	inventory = _label("", Vector2(613,41), 20, Color("#f8dfb7"))
	prompt = _label("", Vector2(46,475), 18, Color("#dddec8"))
	toast = _label("", Vector2(46,505), 16, Color("#a7c9c4"))
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.size.x = 860

func _label(value: String, at: Vector2, font_size: int, color: Color) -> Label:
	var node := Label.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.text = value
	node.position = at
	node.add_theme_font_size_override("font_size",font_size)
	node.add_theme_color_override("font_color", color)
	hud.add_child(node)
	return node
